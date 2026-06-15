//
//  DroneController+Motion.swift
//  DJIControlServer
//
//  Open-loop motion planning for POSITION control mode. Generates a sequence
//  of virtual-stick velocity commands following a constant, trapezoidal or
//  S-curve velocity profile and streams them to the flight controller.
//
//  This is a direct port of the motion-planning section of the Android
//  `MainActivity`; the velocity-profile maths are unchanged.
//

import Foundation
import DJISDK

extension DroneController {

    /// Builds and executes a motion plan for `dist` (metres or degrees) in the
    /// given `direction`, streaming commands at `flightCommandInterval`.
    func createMotionPlanAndExecute(dist: Float, direction: Direction) async {
        let commands: [DJIVirtualStickFlightControlData]
        switch velocityProfile {
        case .constant:    commands = generateConstantVelocityProfile(dist, direction)
        case .trapezoidal: commands = generateTrapezoidalVelocityProfile(dist, direction)
        case .sCurve:      commands = generateSCurveVelocityProfile(dist, direction)
        }

        for command in commands {
            flightController?.send(command, withCompletion: nil)
            try? await Task.sleep(nanoseconds: flightCommandInterval * 1_000_000)
        }
    }

    // MARK: - Profile generation

    private func isRotation(_ direction: Direction) -> Bool {
        direction == .clockwise || direction == .counterClockwise
    }

    private func generateVelocitiesFromFunction(_ v: (Float) -> Float,
                                                tTotal: Float,
                                                direction: Direction) -> [DJIVirtualStickFlightControlData] {
        let tSteps = arange(0, tTotal, Float(flightCommandInterval) / 1000.0)
        var velocities: [DJIVirtualStickFlightControlData] = []

        for t in tSteps {
            // The 4-tuple ordering matches the Android FlightControlData calls
            // exactly: (pitch, roll, yaw, verticalThrottle).
            let command: DJIVirtualStickFlightControlData
            switch direction {
            case .forward:          command = data(0, v(t), 0, 0)
            case .backward:         command = data(0, -v(t), 0, 0)
            case .right:            command = data(v(t), 0, 0, 0)
            case .left:             command = data(-v(t), 0, 0, 0)
            case .up:               command = data(0, 0, 0, v(t))
            case .down:             command = data(0, 0, 0, -v(t))
            case .clockwise:        command = data(0, 0, v(t), 0)
            case .counterClockwise: command = data(0, 0, -v(t), 0)
            }
            velocities.append(command)
        }
        velocities.append(data(0, 0, 0, 0))
        return velocities
    }

    private func data(_ pitch: Float, _ roll: Float, _ yaw: Float, _ verticalThrottle: Float) -> DJIVirtualStickFlightControlData {
        DJIVirtualStickFlightControlData(pitch: pitch, roll: roll, yaw: yaw, verticalThrottle: verticalThrottle)
    }

    private func generateConstantVelocityProfile(_ D: Float, _ direction: Direction) -> [DJIVirtualStickFlightControlData] {
        let v = isRotation(direction) ? maxAngularSpeed : maxSpeed
        let tTotal = D / v
        return generateVelocitiesFromFunction({ _ in v }, tTotal: tTotal, direction: direction)
    }

    private func generateTrapezoidalVelocityProfile(_ D: Float, _ direction: Direction) -> [DJIVirtualStickFlightControlData] {
        let a = isRotation(direction) ? maxAngularAcceleration : maxAcceleration
        let vMax = min(D / 2, isRotation(direction) ? maxAngularSpeed : maxSpeed)

        let tp1 = vMax / a
        let tp2 = (a * D - pow(vMax, 2)) / (a * vMax)
        let tp3 = vMax / a
        let tTotal = tp1 + tp2 + tp3

        let vFn: (Float) -> Float = { t in
            if t <= tp1 {
                return a * t
            } else if t <= tp1 + tp2 {
                return vMax
            } else {
                return vMax - a * (t - tp1 - tp2)
            }
        }

        return generateVelocitiesFromFunction(vFn, tTotal: tTotal, direction: direction)
    }

    private func generateSCurveVelocityProfile(_ D: Float, _ direction: Direction) -> [DJIVirtualStickFlightControlData] {
        let j = isRotation(direction) ? maxAngularJerk : maxJerk
        let vMax = min(D / 2, isRotation(direction) ? maxAngularSpeed : maxSpeed)
        let aMax = min(0.75 * vMax, isRotation(direction) ? maxAngularAcceleration : maxAcceleration)

        // Final velocity for each phase
        let vf1 = pow(aMax, 2) / (2 * j)
        let vf2 = vMax - pow(aMax, 2) / (2 * j)
        let vf3 = vMax
        let vf4 = vMax
        let vf5 = vMax - pow(aMax, 2) / (2 * j)
        let vf6 = pow(aMax, 2) / (2 * j)

        // Time taken for each phase
        let tp1 = aMax / j
        let tp2 = (vf2 - vf1) / aMax
        let tp3 = aMax / j
        let tp4 = ((aMax * j * D) - (vMax * pow(aMax, 2)) - (j * pow(vMax, 2))) / (j * aMax * vMax)
        let tp5 = aMax / j
        let tp6 = (vf5 - vf6) / aMax
        let tp7 = aMax / j
        let tTotal = tp1 + tp2 + tp3 + tp4 + tp5 + tp6 + tp7

        let vFn: (Float) -> Float = { t in
            if t <= tp1 {
                return j * pow(t, 2) / 2
            } else if t <= tp1 + tp2 {
                let tCurr = t - tp1
                return vf1 + (aMax * tCurr)
            } else if t <= tp1 + tp2 + tp3 {
                let tCurr = t - tp1 - tp2
                return vf2 + aMax * tCurr - (j * pow(tCurr, 2)) / 2
            } else if t <= tp1 + tp2 + tp3 + tp4 {
                return vf3
            } else if t <= tp1 + tp2 + tp3 + tp4 + tp5 {
                let tCurr = t - tp1 - tp2 - tp3 - tp4
                return vf4 - (j * pow(tCurr, 2)) / 2
            } else if t <= tp1 + tp2 + tp3 + tp4 + tp5 + tp6 {
                let tCurr = t - tp1 - tp2 - tp3 - tp4 - tp5
                return vf5 - aMax * tCurr
            } else {
                let tCurr = t - tp1 - tp2 - tp3 - tp4 - tp5 - tp6
                return vf6 - aMax * tCurr + (j * pow(tCurr, 2)) / 2
            }
        }

        return generateVelocitiesFromFunction(vFn, tTotal: tTotal, direction: direction)
    }

    // MARK: - Numeric utilities

    /// Parses a strictly positive float, throwing on non-positive values.
    func positiveFloat(_ string: String) throws -> Float {
        guard let num = Float(string) else {
            throw DJIControlException("Invalid number")
        }
        if num <= 0 {
            throw DJIControlException("Non-Positive Float not allowed")
        }
        return num
    }

    private func arange(_ start: Float, _ stop: Float, _ step: Float) -> [Float] {
        var result: [Float] = []
        var i = start
        while i < stop {
            result.append(i)
            i += step
        }
        return result
    }
}
