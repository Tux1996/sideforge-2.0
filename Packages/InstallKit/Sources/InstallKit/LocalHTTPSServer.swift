import Foundation
import Network
import os
import Security
import SideforgeCore

/// A minimal, loopback-only HTTPS server — Apple ships no server-side HTTP framework, so this
/// hand-builds just enough HTTP/1.1 on top of `Network.framework`'s TLS support to serve
/// whatever small set of GET routes a given local install/trust flow needs (the OTA manifest and
/// signed IPA for `itms-services://`; the `.mobileconfig` trust profile for Safari's profile
/// installer — see `ManifestInstaller`). Not a general-purpose server: GET-only, no Range
/// support, no keep-alive (every response closes the connection), and only one listener/route
/// table at a time (a fresh `start` tears down whatever was running before).
///
/// `requiredLocalEndpoint` binds the listener to `127.0.0.1` specifically, so nothing on the
/// local network can ever reach it — only the OS-level installer process (or Safari) running on
/// this same device.
public actor LocalHTTPSServer {
    public struct Failure: SideforgeError {
        public let userFacingMessage: String
        public let technicalDetail: String?
    }

    private struct DataRoute {
        let contentType: String
        let data: Data
    }

    private struct FileRoute {
        let contentType: String
        let fileURL: URL
    }

    private var listener: NWListener?
    private var dataRoutes: [String: DataRoute] = [:]
    private var fileRoutes: [String: FileRoute] = [:]

    public init() {}

    /// Starts listening with `identity` presented for TLS and returns the server's base
    /// `https://127.0.0.1:<port>` URL. No routes are servable yet — a request to any path 404s
    /// until `setRoute`/`setFileRoute` publishes something there.
    public func start(identity: SecIdentity) async throws -> URL {
        stop()

        guard let secIdentity = sec_identity_create(identity) else {
            throw Failure(userFacingMessage: "Couldn't prepare the local server's certificate.", technicalDetail: nil)
        }

        let tlsOptions = NWProtocolTLS.Options()
        sec_protocol_options_set_local_identity(tlsOptions.securityProtocolOptions, secIdentity)

        let parameters = NWParameters(tls: tlsOptions, tcp: NWProtocolTCP.Options())
        parameters.requiredLocalEndpoint = NWEndpoint.hostPort(host: "127.0.0.1", port: .any)
        parameters.allowLocalEndpointReuse = true

        let newListener: NWListener
        do {
            newListener = try NWListener(using: parameters)
        } catch {
            throw Failure(userFacingMessage: "Couldn't start the local installer server.", technicalDetail: String(describing: error))
        }
        listener = newListener

        newListener.newConnectionHandler = { [weak self] connection in
            Task { await self?.handle(connection) }
        }

        // `stateUpdateHandler` fires on Network.framework's own queue, not this actor's
        // executor — a plain captured `var` flag isn't safe for Swift 6 strict concurrency
        // there, so an `OSAllocatedUnfairLock` guards "have we already resumed the
        // continuation" instead.
        let didResume = OSAllocatedUnfairLock(initialState: false)
        let port = try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<UInt16, Error>) in
            newListener.stateUpdateHandler = { state in
                switch state {
                case .ready:
                    let shouldResume = didResume.withLock { resumed -> Bool in
                        guard !resumed else { return false }
                        resumed = true
                        return true
                    }
                    guard shouldResume else { return }
                    continuation.resume(returning: newListener.port?.rawValue ?? 0)
                case .failed(let error):
                    let shouldResume = didResume.withLock { resumed -> Bool in
                        guard !resumed else { return false }
                        resumed = true
                        return true
                    }
                    guard shouldResume else { return }
                    continuation.resume(
                        throwing: Failure(
                            userFacingMessage: "Couldn't start the local installer server.",
                            technicalDetail: String(describing: error)
                        )
                    )
                default:
                    break
                }
            }
            newListener.start(queue: .main)
        }

        guard port != 0 else {
            throw Failure(userFacingMessage: "Couldn't start the local installer server.", technicalDetail: "Listener has no bound port")
        }

        return URL(string: "https://127.0.0.1:\(port)")!
    }

    public func stop() {
        listener?.cancel()
        listener = nil
        dataRoutes = [:]
        fileRoutes = [:]
    }

    /// Publishes `data` at `path` (leading slash), overwriting whatever was there before. Used
    /// for content that's already fully in memory — the OTA manifest, the `.mobileconfig` trust
    /// profile.
    public func setRoute(_ path: String, contentType: String, data: Data) {
        dataRoutes[path] = DataRoute(contentType: contentType, data: data)
    }

    /// Publishes `fileURL`'s contents at `path`, read fresh from disk on each request rather
    /// than held in memory — used for the signed IPA, which can be tens of megabytes.
    public func setFileRoute(_ path: String, contentType: String, fileURL: URL) {
        fileRoutes[path] = FileRoute(contentType: contentType, fileURL: fileURL)
    }

    // MARK: - Per-connection handling

    private func handle(_ connection: NWConnection) async {
        connection.start(queue: .main)
        defer { connection.cancel() }

        do {
            try await waitUntilReady(connection)
            let requestLine = try await receiveRequestLine(connection)
            let response = buildResponse(forRequestLine: requestLine)
            try await send(response, over: connection)
        } catch {
            // A per-connection failure (client cancelled, TLS handshake aborted, etc.) — nothing
            // to recover here; the connection is torn down via the `defer` above.
        }
    }

    private func waitUntilReady(_ connection: NWConnection) async throws {
        if case .ready = connection.state { return }
        let didResume = OSAllocatedUnfairLock(initialState: false)
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            connection.stateUpdateHandler = { state in
                switch state {
                case .ready:
                    let shouldResume = didResume.withLock { resumed -> Bool in
                        guard !resumed else { return false }
                        resumed = true
                        return true
                    }
                    guard shouldResume else { return }
                    continuation.resume(returning: ())
                case .failed(let error):
                    let shouldResume = didResume.withLock { resumed -> Bool in
                        guard !resumed else { return false }
                        resumed = true
                        return true
                    }
                    guard shouldResume else { return }
                    continuation.resume(throwing: error)
                default:
                    break
                }
            }
        }
    }

    private func receiveRequestLine(_ connection: NWConnection) async throws -> String {
        var buffer = Data()
        let terminator = Data("\r\n".utf8)
        // Sanity bound — a request line this large can only be a malformed/hostile request;
        // there's nothing legitimate to read that much for.
        while buffer.range(of: terminator) == nil, buffer.count < 16_384 {
            let chunk = try await receive(connection, maxLength: 4096)
            guard !chunk.isEmpty else { break }
            buffer.append(chunk)
        }
        guard let lineEnd = buffer.range(of: terminator) else {
            throw Failure(userFacingMessage: "Malformed request.", technicalDetail: nil)
        }
        return String(decoding: buffer[..<lineEnd.lowerBound], as: UTF8.self)
    }

    private func receive(_ connection: NWConnection, maxLength: Int) async throws -> Data {
        try await withCheckedThrowingContinuation { continuation in
            connection.receive(minimumIncompleteLength: 1, maximumLength: maxLength) { data, _, _, error in
                if let error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume(returning: data ?? Data())
                }
            }
        }
    }

    /// Marked as the connection's final message (rather than a plain `send(content:completion:)`)
    /// so Network.framework performs a proper graceful shutdown — including the TLS
    /// `close_notify` alert — instead of the connection being torn down mid-stream once
    /// `handle(_:)` cancels it right after this returns. Skipping that distinction was
    /// confirmed, empirically, to make `URLSession` clients see every response as a cancelled
    /// transfer (`NSURLErrorCancelled`) even though the bytes themselves were correct.
    private func send(_ data: Data, over connection: NWConnection) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            connection.send(
                content: data,
                contentContext: .finalMessage,
                isComplete: true,
                completion: .contentProcessed { error in
                    if let error {
                        continuation.resume(throwing: error)
                    } else {
                        continuation.resume(returning: ())
                    }
                }
            )
        }
    }

    // MARK: - Request routing

    private func buildResponse(forRequestLine requestLine: String) -> Data {
        let components = requestLine.split(separator: " ")
        guard components.count >= 2, components[0] == "GET" else {
            return httpResponse(status: "400 Bad Request", body: Data())
        }
        let path = String(components[1])

        if let route = dataRoutes[path] {
            return httpResponse(status: "200 OK", contentType: route.contentType, body: route.data)
        }
        if let route = fileRoutes[path] {
            // Read fresh from disk per request rather than cached — a real simplification,
            // acceptable for a local, one-shot, same-device transfer; documented, not hidden.
            guard let fileData = try? Data(contentsOf: route.fileURL) else {
                return httpResponse(status: "404 Not Found", body: Data())
            }
            return httpResponse(status: "200 OK", contentType: route.contentType, body: fileData)
        }
        return httpResponse(status: "404 Not Found", body: Data())
    }

    private func httpResponse(status: String, contentType: String = "text/plain", body: Data) -> Data {
        var response = Data("HTTP/1.1 \(status)\r\n".utf8)
        response += Data("Content-Type: \(contentType)\r\n".utf8)
        response += Data("Content-Length: \(body.count)\r\n".utf8)
        response += Data("Connection: close\r\n\r\n".utf8)
        response += body
        return response
    }
}
