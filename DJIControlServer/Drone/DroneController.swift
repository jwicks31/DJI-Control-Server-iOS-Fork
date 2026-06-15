//
//  DroneController.swift
//  DJIControlServer
//
//  Owns the DJI Mobile SDK connection and all flight state. This is the
//  iOS counterpart of the monolithic `MainActivity` from the Android app:
//  it registers the SDK, tracks the connected aircraft, and exposes the
//  async command primitives consumed by the route handlers.
//

import Foundation
import Combine
import DJISDK

/// Tuple of the three virtual-stick control modes, captured/restored around
/// each position-mode command (mirrors the Android `Triple`).
struct ControlModes {
    var vertical: DJIVirtualStickVerticalControlMode
    var yaw: DJIVirtualStickYawControlMode
    var rollPitch: DJIVirtualStickRollPitchControlMode
}

final class DroneController: NSObject, ObservableObject {

    /// Shared instance used by both the SwiftUI UI and the HTTP server.
    static let shared = DroneController()

    // MARK: - Published UI state

    @Published var registrationText: String = "Registering…"
    @Published var droneName: String = "None"
    @Published var batteryText: String = ""
    @Published var ipText: String = ""

    static let port: UInt16 = 8080

    // MARK: - Drone references

    // Set from the SDK delegate extension (a different file), so the setter
    // must be internal rather than private.
    var aircraft: DJIAircraft?
    var flightController: DJIFlightController? { aircraft?.flightController }

    /// Latest flight-controller state, pushed via the delegate callback.
    /// On iOS the SDK delivers state asynchronously, unlike Android's
    /// synchronous `flightController.state` accessor. Set from the delegate
    /// extension (a different file), so the setter must be internal.
    var latestState: DJIFlightControllerState?

    // MARK: - Control configuration (defaults match the Android app)

    var controlMode: ControlMode = .position

    // Position control mode constants
    var maxSpeed: Float = 0.2            // 20 cm/s
    var maxAngularSpeed: Float = 30.0    // 30 deg/s
    var maxAcceleration: Float = 0.1     // 10 cm/s^2
    var maxAngularAcceleration: Float = 15.0 // 15 deg/s^2
    var maxJerk: Float = 0.2             // 20 cm/s^3
    var maxAngularJerk: Float = 30.0     // 30 deg/s^3
    var flightCommandInterval: UInt64 = 40 // milliseconds (25 Hz)
    var velocityProfile: VelocityProfile = .constant

    // Velocity control mode state
    var velocityModeXVel: Float = 0
    var velocityModeYVel: Float = 0
    var velocityModeZVel: Float = 0
    var velocityModeYawVel: Float = 0
    var followingVelocityCommands = false
    private var velocityTimer: DispatchSourceTimer?

    // IMU collection state
    private(set) var imuStates: [IMUState?] = []
    private var imuTimer: DispatchSourceTimer?
    private let timerQueue = DispatchQueue(label: "com.rrc.djiControlServer.timers")

    private var server: HTTPServer?

    // MARK: - Lifecycle

    /// Registers the SDK and starts the embedded HTTP server.
    func start() {
        updateIP()
        startServer()
        DJISDKManager.registerApp(with: self)
    }

    private func startServer() {
        let router = Router()
        registerRoutes(on: router)
        let server = HTTPServer(port: Self.port, router: router)
        do {
            try server.start()
            self.server = server
        } catch {
            NSLog("Failed to start HTTP server: \(error)")
        }
    }

    private func updateIP() {
        let ip = NetworkInfo.wifiIPv4Address() ?? "0.0.0.0"
        DispatchQueue.main.async {
            self.ipText = "\(ip):\(Self.port)"
        }
    }

    // MARK: - Async DJI helpers

    /// Bridges a DJI completion-block API into Swift async, returning the error.
    func awaitCompletion(_ body: @escaping (@escaping (Error?) -> Void) -> Void) async -> Error? {
        await withCheckedContinuation { continuation in
            body { error in continuation.resume(returning: error) }
        }
    }

    // MARK: - Flight controller mode utilities

    func setVirtualSticks(_ enable: Bool) async throws {
        guard let fc = flightController else { throw DJIControlException("Flight Controller Unavailable") }
        let error = await awaitCompletion { done in
            fc.setVirtualStickModeEnabled(enable, withCompletion: done)
        }
        if error != nil {
            throw DJIControlException("Cannot \(enable ? "Enable" : "Disable") Virtual Sticks")
        }
    }

    func currentControlModes() -> ControlModes {
        let fc = flightController
        return ControlModes(
            vertical: fc?.verticalControlMode ?? .velocity,
            yaw: fc?.yawControlMode ?? .angularVelocity,
            rollPitch: fc?.rollPitchControlMode ?? .velocity
        )
    }

    func setControlModes(_ modes: ControlModes) {
        flightController?.verticalControlMode = modes.vertical
        flightController?.yawControlMode = modes.yaw
        flightController?.rollPitchControlMode = modes.rollPitch
    }

    /// The control modes used by every motion command.
    func motionControlModes() -> ControlModes {
        ControlModes(vertical: .velocity, yaw: .angularVelocity, rollPitch: .velocity)
    }

    // MARK: - IMU collection

    func currentIMUState() -> IMUState? {
        guard let state = latestState else { return nil }
        return IMUState(
            velX: state.velocityX,
            velY: state.velocityY,
            velZ: state.velocityZ,
            roll: Float(state.attitude.roll),
            pitch: Float(state.attitude.pitch),
            yaw: Float(state.attitude.yaw)
        )
    }

    func startCollectingIMUState(intervalMillis: Int) {
        imuTimer?.cancel()
        let timer = DispatchSource.makeTimerSource(queue: timerQueue)
        timer.schedule(deadline: .now() + .milliseconds(intervalMillis),
                       repeating: .milliseconds(intervalMillis))
        timer.setEventHandler { [weak self] in
            guard let self = self else { return }
            self.imuStates.append(self.currentIMUState())
        }
        imuTimer = timer
        timer.resume()
    }

    func stopCollectingIMUState() {
        imuTimer?.cancel()
        imuTimer = nil
    }

    func clearCollectedIMUStates() {
        imuStates.removeAll()
    }

    // MARK: - Velocity control loop

    func startVelocityControlLoop() {
        velocityTimer?.cancel()
        followingVelocityCommands = true
        let timer = DispatchSource.makeTimerSource(queue: timerQueue)
        timer.schedule(deadline: .now(), repeating: .milliseconds(Int(flightCommandInterval)))
        timer.setEventHandler { [weak self] in
            guard let self = self, self.followingVelocityCommands else { return }
            // Mirrors the Android argument order:
            // FlightControlData(pitch: yVel, roll: xVel, yaw: yawVel, verticalThrottle: zVel)
            let data = DJIVirtualStickFlightControlData(
                pitch: self.velocityModeYVel,
                roll: self.velocityModeXVel,
                yaw: self.velocityModeYawVel,
                verticalThrottle: self.velocityModeZVel
            )
            self.flightController?.send(data, withCompletion: nil)
        }
        velocityTimer = timer
        timer.resume()
    }

    func stopVelocityControlLoop() {
        followingVelocityCommands = false
        velocityTimer?.cancel()
        velocityTimer = nil
        velocityModeXVel = 0
        velocityModeYVel = 0
        velocityModeZVel = 0
        velocityModeYawVel = 0
    }

    // MARK: - UI helpers

    func refreshDroneDetails() {
        guard let aircraft = aircraft, aircraft.isConnected else {
            DispatchQueue.main.async {
                self.droneName = "None"
                self.batteryText = ""
            }
            return
        }

        aircraft.getNameWithCompletion { [weak self] name, _ in
            DispatchQueue.main.async {
                self?.droneName = name ?? "Unknown Drone"
            }
        }
    }
}
