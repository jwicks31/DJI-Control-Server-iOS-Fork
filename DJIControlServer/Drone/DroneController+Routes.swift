//
//  DroneController+Routes.swift
//  DJIControlServer
//
//  Registers every REST endpoint on the Router and implements the command
//  handlers. The route table and JSON responses mirror the Android server
//  one-to-one so existing clients work unchanged.
//

import Foundation
import DJISDK

extension DroneController {

    func registerRoutes(on router: Router) {

        // MARK: Meta
        router.get("/") { _, done in
            done(.text("Connected"))
        }
        router.get("/reboot") { _, done in
            Task { done(await self.reboot()) }
        }
        router.get("/startCollectingIMUState/{interval}") { params, done in
            done(self.handleStartCollectingIMU(params["interval"]))
        }
        router.get("/stopCollectingIMUState") { _, done in
            done(self.handleStopCollectingIMU())
        }
        router.get("/getCurrentIMUState") { _, done in
            done(self.handleGetCurrentIMUState())
        }
        router.get("/getCollectedIMUStates") { _, done in
            done(.encode(DroneState(self.imuStates)))
        }
        router.get("/clearCollectedIMUStates") { _, done in
            self.clearCollectedIMUStates()
            done(.encode(CommandCompleted(true, nil)))
        }

        // MARK: State getters
        router.get("/isLandingProtectionEnabled") { _, done in
            Task { done(await self.isLandingProtectionEnabled()) }
        }
        router.get("/isVirtualStickControlEnabled") { _, done in
            done(self.handleIsVirtualStickEnabled())
        }
        router.get("/getMaxSpeed") { _, done in
            done(.encode(DroneState(self.maxSpeed)))
        }
        router.get("/getMaxAngularSpeed") { _, done in
            done(.encode(DroneState(self.maxAngularSpeed)))
        }
        router.get("/getVelocityProfile") { _, done in
            done(.encode(DroneState(self.velocityProfile.rawValue)))
        }
        router.get("/getControlMode") { _, done in
            done(.encode(DroneState(self.controlMode.rawValue)))
        }
        router.get("/getHeading") { _, done in
            done(self.handleGetHeading())
        }
        router.get("/getAltitude") { _, done in
            done(self.handleGetAltitude())
        }

        // MARK: State setters
        router.get("/enableLandingProtection") { _, done in
            Task { done(await self.setLandingProtection(true)) }
        }
        router.get("/disableLandingProtection") { _, done in
            Task { done(await self.setLandingProtection(false)) }
        }
        router.get("/setMaxSpeed/{speed}") { params, done in
            done(self.handleSetMaxSpeed(params["speed"]))
        }
        router.get("/setMaxAngularSpeed/{speed}") { params, done in
            done(self.handleSetMaxAngularSpeed(params["speed"]))
        }
        router.get("/setVelocityProfile/{profile}") { params, done in
            done(self.handleSetVelocityProfile(params["profile"]))
        }
        router.get("/setControlMode/{mode}") { params, done in
            done(self.handleSetControlMode(params["mode"]))
        }

        // MARK: Camera & gimbal
        router.get("/captureShot") { _, done in
            Task { done(await self.captureShot()) }
        }
        router.get("/startVideoRecording") { _, done in
            Task { done(await self.startVideoRecording()) }
        }
        router.get("/stopVideoRecording") { _, done in
            Task { done(await self.stopVideoRecording()) }
        }
        router.get("/pitchGimbal/{angle}") { params, done in
            Task { done(await self.pitchGimbal(angleParam: params["angle"])) }
        }
        router.get("/capturePanorama") { _, done in
            Task { done(await self.capturePanorama()) }
        }
        router.get("/fetchPreviewFromIndex/{n}") { params, done in
            Task { done(await self.fetchPreview(indexParam: params["n"])) }
        }

        // MARK: Takeoff & landing
        router.get("/takeoff") { _, done in
            Task { done(await self.takeoff()) }
        }
        router.get("/land") { _, done in
            Task { done(await self.land()) }
        }
        router.get("/confirmLanding") { _, done in
            Task { done(await self.confirmLanding()) }
        }

        // MARK: Velocity control
        router.get("/startVelocityControl") { _, done in
            Task { done(await self.startVelocityControl()) }
        }
        router.get("/setVelocityCommand/{xVel}/{yVel}/{zVel}/{yawVel}") { params, done in
            done(self.handleSetVelocityCommand(params))
        }
        router.get("/getCurrentVelocityCommand") { _, done in
            done(self.handleGetCurrentVelocityCommand())
        }
        router.get("/stopVelocityControl") { _, done in
            done(self.handleStopVelocityControl())
        }

        // MARK: Position movement & rotation
        router.get("/moveUp/{dist}") { params, done in
            Task { done(await self.positionMove(params["dist"], direction: .up)) }
        }
        router.get("/moveDown/{dist}") { params, done in
            Task { done(await self.positionMove(params["dist"], direction: .down)) }
        }
        router.get("/moveForward/{dist}") { params, done in
            Task { done(await self.positionMove(params["dist"], direction: .forward)) }
        }
        router.get("/moveBackward/{dist}") { params, done in
            Task { done(await self.positionMove(params["dist"], direction: .backward)) }
        }
        router.get("/moveLeft/{dist}") { params, done in
            Task { done(await self.positionMove(params["dist"], direction: .left)) }
        }
        router.get("/moveRight/{dist}") { params, done in
            Task { done(await self.positionMove(params["dist"], direction: .right)) }
        }
        router.get("/rotateClockwise/{angle}") { params, done in
            Task { done(await self.positionMove(params["angle"], direction: .clockwise)) }
        }
        router.get("/rotateCounterClockwise/{angle}") { params, done in
            Task { done(await self.positionMove(params["angle"], direction: .counterClockwise)) }
        }
    }

    // MARK: - Meta handlers

    private func reboot() async -> HTTPResponse {
        // The iOS Mobile SDK does not expose a public flight-controller reboot,
        // unlike the Android SDK. Reported honestly rather than silently no-op.
        .encode(CommandCompleted(false, "Reboot is not supported by the iOS DJI Mobile SDK"))
    }

    private func handleStartCollectingIMU(_ intervalParam: String?) -> HTTPResponse {
        guard aircraft != nil else { return .encode(CommandCompleted(false, "Drone Not Available")) }
        let interval = Int(intervalParam ?? "") ?? 1000 // default once a second
        guard interval > 0 else {
            return .encode(CommandCompleted(false, "Invalid value for interval. Must be a positive integer."))
        }
        startCollectingIMUState(intervalMillis: interval)
        return .encode(CommandCompleted(true, nil))
    }

    private func handleStopCollectingIMU() -> HTTPResponse {
        guard aircraft != nil else { return .encode(CommandCompleted(false, "Drone Not Available")) }
        stopCollectingIMUState()
        return .encode(CommandCompleted(true, nil))
    }

    private func handleGetCurrentIMUState() -> HTTPResponse {
        guard aircraft != nil else { return .encode(CommandCompleted(false, "Drone Not Available")) }
        guard let state = currentIMUState() else {
            return .encode(CommandCompleted(false, "Unable to fetch IMU data."))
        }
        return .encode(DroneState(state))
    }

    // MARK: - State getter handlers

    private func isLandingProtectionEnabled() async -> HTTPResponse {
        guard let assistant = aircraft?.flightController?.flightAssistant else {
            return .encode(CommandCompleted(false, "Drone Not Available"))
        }
        let enabled: Bool? = await withCheckedContinuation { continuation in
            assistant.getLandingProtectionEnabled { value, error in
                continuation.resume(returning: error == nil ? value : nil)
            }
        }
        guard let enabled = enabled else {
            return .encode(CommandCompleted(false, "Unable to fetch state"))
        }
        return .encode(DroneState(enabled))
    }

    private func handleIsVirtualStickEnabled() -> HTTPResponse {
        guard let fc = aircraft?.flightController else {
            return .encode(CommandCompleted(false, "Drone Not Available"))
        }
        return .encode(DroneState(fc.isVirtualStickControlModeAvailable()))
    }

    private func handleGetHeading() -> HTTPResponse {
        guard aircraft != nil else { return .encode(CommandCompleted(false, "Drone Not Available")) }
        guard let heading = aircraft?.flightController?.compass?.heading else {
            return .encode(CommandCompleted(false, "Cannot find compass component. Unable to fetch heading"))
        }
        return .encode(DroneState(heading))
    }

    private func handleGetAltitude() -> HTTPResponse {
        guard aircraft != nil else { return .encode(CommandCompleted(false, "Drone Not Available")) }
        guard aircraft?.flightController != nil else {
            return .encode(CommandCompleted(false, "Flight Controller Unavailable"))
        }
        guard let state = latestState else {
            return .encode(CommandCompleted(false, "Flight state unavailable"))
        }
        if state.isUltrasonicBeingUsed {
            return .encode(DroneState(state.ultrasonicHeightInMeters))
        } else {
            return .encode(CommandCompleted(false, "Ultrasonic Sensor Not Being Used Currently"))
        }
    }

    // MARK: - State setter handlers

    private func setLandingProtection(_ enable: Bool) async -> HTTPResponse {
        guard let assistant = aircraft?.flightController?.flightAssistant else {
            return .encode(CommandCompleted(false, "Drone Not Available"))
        }
        let error = await awaitCompletion { done in
            assistant.setLandingProtectionEnabled(enable, withCompletion: done)
        }
        return .encode(CommandCompleted(error == nil, error?.localizedDescription))
    }

    private func handleSetMaxSpeed(_ speedParam: String?) -> HTTPResponse {
        guard let speedParam = speedParam else {
            return .encode(CommandCompleted(false, "No speed provided"))
        }
        guard let speed = Float(speedParam), speed > 0 else {
            return .encode(CommandCompleted(false, "Speed must be a positive float"))
        }
        maxSpeed = speed
        return .encode(CommandCompleted(true, nil))
    }

    private func handleSetMaxAngularSpeed(_ speedParam: String?) -> HTTPResponse {
        guard let speedParam = speedParam else {
            return .encode(CommandCompleted(false, "No speed provided"))
        }
        guard let speed = Float(speedParam), speed > 0 else {
            return .encode(CommandCompleted(false, "Speed must be a positive float"))
        }
        maxAngularSpeed = speed
        return .encode(CommandCompleted(true, nil))
    }

    private func handleSetVelocityProfile(_ profileParam: String?) -> HTTPResponse {
        guard let profileParam = profileParam else {
            return .encode(CommandCompleted(false, "No profile provided"))
        }
        guard let profile = VelocityProfile(rawValue: profileParam.uppercased()) else {
            return .encode(CommandCompleted(false, "Profile must be either 'CONSTANT', 'TRAPEZOIDAL' or 'S_CURVE'"))
        }
        velocityProfile = profile
        return .encode(CommandCompleted(true, nil))
    }

    private func handleSetControlMode(_ modeParam: String?) -> HTTPResponse {
        guard let modeParam = modeParam else {
            return .encode(CommandCompleted(false, "No control mode provided"))
        }
        if followingVelocityCommands {
            return .encode(CommandCompleted(false, "Cannot change control mode while velocity commands are being followed. First stop velocity control and then try again."))
        }
        guard let mode = ControlMode(rawValue: modeParam.uppercased()) else {
            return .encode(CommandCompleted(false, "Profile must either be 'POSITION' or 'VELOCITY'"))
        }
        controlMode = mode
        return .encode(CommandCompleted(true, nil))
    }

    // MARK: - Takeoff & landing handlers

    private func takeoff() async -> HTTPResponse {
        guard let fc = aircraft?.flightController else {
            return .encode(CommandCompleted(false, "Drone Not Available"))
        }
        let error = await awaitCompletion { fc.startTakeoff(completion: $0) }
        return .encode(CommandCompleted(error == nil, error?.localizedDescription))
    }

    private func land() async -> HTTPResponse {
        guard let fc = aircraft?.flightController else {
            return .encode(CommandCompleted(false, "Drone Not Available"))
        }
        let error = await awaitCompletion { fc.startLanding(completion: $0) }
        return .encode(CommandCompleted(error == nil, error?.localizedDescription))
    }

    private func confirmLanding() async -> HTTPResponse {
        guard let fc = aircraft?.flightController else {
            return .encode(CommandCompleted(false, "Drone not Available"))
        }
        let error = await awaitCompletion { fc.confirmLanding(completion: $0) }
        return .encode(CommandCompleted(error == nil, error?.localizedDescription))
    }

    // MARK: - Velocity control handlers

    private func startVelocityControl() async -> HTTPResponse {
        guard aircraft != nil else { return .encode(CommandCompleted(false, "Drone Not Available")) }
        if controlMode == .position {
            return .encode(CommandCompleted(false, "Cannot use VELOCITY command in POSITION control mode"))
        }
        do {
            try await setVirtualSticks(true)
            setControlModes(motionControlModes())
            startVelocityControlLoop()
            return .encode(CommandCompleted(true, nil))
        } catch let e as DJIControlException {
            return .encode(CommandCompleted(false, e.message))
        } catch {
            return .encode(CommandCompleted(false, error.localizedDescription))
        }
    }

    private func handleSetVelocityCommand(_ params: [String: String]) -> HTTPResponse {
        guard aircraft != nil else { return .encode(CommandCompleted(false, "Drone Not Available")) }
        if controlMode == .position {
            return .encode(CommandCompleted(false, "Cannot use VELOCITY command in POSITION control mode"))
        }
        if !followingVelocityCommands {
            return .encode(CommandCompleted(false, "Cannot set velocity commands before starting Velocity Control"))
        }
        guard let x = Float(params["xVel"] ?? ""),
              let y = Float(params["yVel"] ?? ""),
              let z = Float(params["zVel"] ?? ""),
              let yaw = Float(params["yawVel"] ?? "") else {
            return .encode(CommandCompleted(false, "Velocities must be valid floats."))
        }
        velocityModeXVel = x
        velocityModeYVel = y
        velocityModeZVel = z
        velocityModeYawVel = yaw
        return .encode(CommandCompleted(true, nil))
    }

    private func handleGetCurrentVelocityCommand() -> HTTPResponse {
        guard aircraft != nil else { return .encode(CommandCompleted(false, "Drone Not Available")) }
        if controlMode == .position {
            return .encode(CommandCompleted(false, "Cannot use VELOCITY command in POSITION control mode"))
        }
        return .encode(VelocityCommand(velX: velocityModeXVel, velY: velocityModeYVel,
                                       velZ: velocityModeZVel, yawRate: velocityModeYawVel))
    }

    private func handleStopVelocityControl() -> HTTPResponse {
        guard aircraft != nil else { return .encode(CommandCompleted(false, "Drone Not Available")) }
        if controlMode == .position {
            return .encode(CommandCompleted(false, "Cannot use VELOCITY command in POSITION control mode"))
        }
        Task { try? await self.setVirtualSticks(false) }
        stopVelocityControlLoop()
        return .encode(CommandCompleted(true, nil))
    }

    // MARK: - Position movement handler

    /// Shared implementation for all position-mode moves and rotations.
    /// Saves and restores the previous control modes around the command,
    /// exactly like the Android `finally` block.
    private func positionMove(_ param: String?, direction: Direction) async -> HTTPResponse {
        guard aircraft != nil else { return .encode(CommandCompleted(false, "Drone not Available")) }
        guard let param = param else {
            return .encode(CommandCompleted(false, "Missing distance value"))
        }

        let previousModes = currentControlModes()
        defer { setControlModes(previousModes) }

        do {
            if controlMode == .velocity {
                throw DJIControlException("Cannot use POSITION command in VELOCITY control mode")
            }
            let dist = try positiveFloat(param)
            try await setVirtualSticks(true)
            setControlModes(motionControlModes())

            await createMotionPlanAndExecute(dist: dist, direction: direction)

            try await setVirtualSticks(false)
            return .encode(CommandCompleted(true, nil))
        } catch let e as DJIControlException {
            return .encode(CommandCompleted(false, e.message))
        } catch {
            return .encode(CommandCompleted(false, error.localizedDescription))
        }
    }
}
