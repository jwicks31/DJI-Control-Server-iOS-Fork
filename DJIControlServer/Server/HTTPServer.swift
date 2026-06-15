//
//  HTTPServer.swift
//  DJIControlServer
//
//  A tiny embedded HTTP/1.1 server built on Apple's Network framework.
//  It only needs to serve the simple GET endpoints used to control the
//  drone, so it parses the request line + headers, dispatches to the
//  Router, writes a single response and closes the connection.
//
//  This replaces the Ktor/Netty embedded server used in the Android app.
//

import Foundation
import Network

final class HTTPServer {

    private let port: NWEndpoint.Port
    private let router: Router
    private var listener: NWListener?
    private let queue = DispatchQueue(label: "com.rrc.djiControlServer.http", attributes: .concurrent)

    init(port: UInt16, router: Router) {
        self.port = NWEndpoint.Port(rawValue: port) ?? 8080
        self.router = router
    }

    /// Starts listening for connections. Safe to call once.
    func start() throws {
        let parameters = NWParameters.tcp
        parameters.allowLocalEndpointReuse = true

        let listener = try NWListener(using: parameters, on: port)
        listener.newConnectionHandler = { [weak self] connection in
            self?.accept(connection)
        }
        listener.stateUpdateHandler = { state in
            if case let .failed(error) = state {
                NSLog("HTTPServer listener failed: \(error)")
            }
        }
        listener.start(queue: queue)
        self.listener = listener
    }

    func stop() {
        listener?.cancel()
        listener = nil
    }

    // MARK: - Connection handling

    private func accept(_ connection: NWConnection) {
        connection.start(queue: queue)
        receive(on: connection, buffer: Data())
    }

    /// Accumulates bytes until the end of the HTTP headers (`\r\n\r\n`).
    /// Endpoints are all GET requests with no body, so headers are enough.
    private func receive(on connection: NWConnection, buffer: Data) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 64 * 1024) { [weak self] data, _, isComplete, error in
            guard let self = self else { return }

            var buffer = buffer
            if let data = data, !data.isEmpty {
                buffer.append(data)
            }

            if let headerEndIndex = self.indexOfHeaderTerminator(in: buffer) {
                let headerData = buffer.subdata(in: buffer.startIndex..<headerEndIndex)
                self.process(headerData: headerData, on: connection)
                return
            }

            if isComplete || error != nil {
                connection.cancel()
                return
            }

            // Headers not complete yet, keep reading.
            self.receive(on: connection, buffer: buffer)
        }
    }

    private func indexOfHeaderTerminator(in data: Data) -> Data.Index? {
        let terminator = Data("\r\n\r\n".utf8)
        guard let range = data.range(of: terminator) else { return nil }
        return range.upperBound
    }

    private func process(headerData: Data, on connection: NWConnection) {
        guard let requestString = String(data: headerData, encoding: .utf8),
              let requestLine = requestString.split(separator: "\r\n").first else {
            send(.text("Bad Request", status: 400), on: connection)
            return
        }

        let components = requestLine.split(separator: " ")
        guard components.count >= 2 else {
            send(.text("Bad Request", status: 400), on: connection)
            return
        }

        let method = String(components[0])
        let rawTarget = String(components[1])

        // Strip query string and percent-decode the path.
        let pathOnly = rawTarget.split(separator: "?", maxSplits: 1).first.map(String.init) ?? rawTarget
        let path = pathOnly.removingPercentEncoding ?? pathOnly

        router.route(method: method, path: path) { [weak self] response in
            self?.send(response, on: connection)
        }
    }

    // MARK: - Response writing

    private func send(_ response: HTTPResponse, on connection: NWConnection) {
        var header = "HTTP/1.1 \(response.status) \(response.reason)\r\n"
        header += "Content-Type: \(response.contentType)\r\n"
        header += "Content-Length: \(response.body.count)\r\n"
        header += "Connection: close\r\n"
        header += "Access-Control-Allow-Origin: *\r\n"
        header += "\r\n"

        var out = Data(header.utf8)
        out.append(response.body)

        connection.send(content: out, completion: .contentProcessed { _ in
            connection.cancel()
        })
    }
}
