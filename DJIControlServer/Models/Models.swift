//
//  Models.swift
//  DJIControlServer
//
//  Data transfer objects and enums shared across the server.
//  These mirror the `data class`es and enums in the original Android
//  implementation so the JSON wire format is byte-for-byte compatible
//  with existing clients (e.g. DJIControlClient).
//

import Foundation

/// Standard response for any command-style endpoint.
///
/// Encodes as `{"completed": Bool, "errorDescription": String|null}`.
/// `errorDescription` is always present (even when `null`) to match the
/// Gson output produced by the Android server.
struct CommandCompleted: Encodable {
    let completed: Bool
    let errorDescription: String?

    init(_ completed: Bool, _ errorDescription: String?) {
        self.completed = completed
        self.errorDescription = errorDescription
    }

    private enum CodingKeys: String, CodingKey {
        case completed
        case errorDescription
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(completed, forKey: .completed)
        // Encode null explicitly rather than omitting the key.
        try container.encode(errorDescription, forKey: .errorDescription)
    }
}

/// Wraps an arbitrary state value as `{"state": <value>}`.
struct DroneState<T: Encodable>: Encodable {
    let state: T

    init(_ state: T) {
        self.state = state
    }
}

/// A single inertial measurement reading.
struct IMUState: Encodable {
    let velX: Float
    let velY: Float
    let velZ: Float
    let roll: Float
    let pitch: Float
    let yaw: Float
}

/// The currently commanded velocity vector in VELOCITY control mode.
struct VelocityCommand: Encodable {
    let velX: Float
    let velY: Float
    let velZ: Float
    let yawRate: Float
}

/// Thrown by command handlers when a request is invalid for the current state.
struct DJIControlException: Error {
    let message: String
    init(_ message: String) { self.message = message }
}

/// Velocity profile used to generate open-loop position moves.
enum VelocityProfile: String {
    case constant = "CONSTANT"
    case trapezoidal = "TRAPEZOIDAL"
    case sCurve = "S_CURVE"
}

/// Direction of a position-mode motion command.
enum Direction {
    case forward, backward, left, right, up, down, clockwise, counterClockwise
}

/// High level control mode. Mirrors the Android `ControlMode` enum.
enum ControlMode: String {
    case position = "POSITION"
    case velocity = "VELOCITY"
}
