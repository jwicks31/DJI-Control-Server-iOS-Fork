//
//  Router.swift
//  DJIControlServer
//
//  Minimal path router supporting `{param}` style segments, matching the
//  routing used by the original Ktor server (e.g. `/moveForward/{dist}`).
//

import Foundation

/// An HTTP response produced by a route handler.
struct HTTPResponse {
    var status: Int
    var reason: String
    var contentType: String
    var body: Data

    static func text(_ string: String, status: Int = 200) -> HTTPResponse {
        HTTPResponse(status: status,
                     reason: reasonPhrase(for: status),
                     contentType: "text/plain; charset=utf-8",
                     body: Data(string.utf8))
    }

    static func json(_ data: Data, status: Int = 200) -> HTTPResponse {
        HTTPResponse(status: status,
                     reason: reasonPhrase(for: status),
                     contentType: "application/json; charset=utf-8",
                     body: data)
    }

    /// Encodes any `Encodable` value to JSON, falling back to a 500 on failure.
    static func encode<T: Encodable>(_ value: T) -> HTTPResponse {
        do {
            let data = try JSONEncoder().encode(value)
            return .json(data)
        } catch {
            return .text("Encoding error: \(error.localizedDescription)", status: 500)
        }
    }

    static func notFound() -> HTTPResponse {
        .text("Not Found", status: 404)
    }

    static func reasonPhrase(for status: Int) -> String {
        switch status {
        case 200: return "OK"
        case 404: return "Not Found"
        case 500: return "Internal Server Error"
        default:  return "OK"
        }
    }
}

/// Registers routes and dispatches incoming requests to the first match.
final class Router {

    /// A handler receives the captured path parameters and must invoke `done`
    /// exactly once with a response. Handlers may complete asynchronously.
    typealias Handler = (_ params: [String: String], _ done: @escaping (HTTPResponse) -> Void) -> Void

    private struct Route {
        let method: String
        let segments: [String]
        let handler: Handler
    }

    private var routes: [Route] = []

    /// Registers a `GET` route. Pattern segments wrapped in `{}` are captured.
    func get(_ pattern: String, _ handler: @escaping Handler) {
        routes.append(Route(method: "GET", segments: Self.split(pattern), handler: handler))
    }

    /// Resolves `path` against the registered routes, invoking `done` with the
    /// handler's response or a 404 if nothing matched.
    func route(method: String, path: String, done: @escaping (HTTPResponse) -> Void) {
        let pathSegments = Self.split(path)
        for route in routes where route.method == method {
            if let params = Self.match(pattern: route.segments, path: pathSegments) {
                route.handler(params, done)
                return
            }
        }
        done(.notFound())
    }

    // MARK: - Matching

    private static func split(_ path: String) -> [String] {
        path.split(separator: "/").map(String.init)
    }

    /// Returns captured parameters if `pattern` matches `path`, else nil.
    private static func match(pattern: [String], path: [String]) -> [String: String]? {
        guard pattern.count == path.count else { return nil }
        var params: [String: String] = [:]
        for (patternSegment, pathSegment) in zip(pattern, path) {
            if patternSegment.hasPrefix("{") && patternSegment.hasSuffix("}") {
                let name = String(patternSegment.dropFirst().dropLast())
                params[name] = pathSegment
            } else if patternSegment != pathSegment {
                return nil
            }
        }
        return params
    }
}
