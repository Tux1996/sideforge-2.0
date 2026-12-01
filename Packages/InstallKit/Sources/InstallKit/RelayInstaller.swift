import Foundation
import SideforgeCore

/// Uploads a signed IPA to a user-configured relay server and installs from the real,
/// publicly-trusted-HTTPS URL it hands back. Replaces the original on-device self-signed-CA
/// design (see ARCHITECTURE.md): real-device testing confirmed `itms-services://` refuses to
/// fetch from a certificate that isn't chained to Apple's factory-trusted root list — a
/// user-installed trust-profile CA doesn't satisfy it, no matter the hostname. The relay server
/// is the user's own infrastructure (this project's `ARCHITECTURE.md` documents the reference
/// deployment); Sideforge only needs it to accept one multipart upload of an already-signed IPA
/// and hand back `{manifestUrl, itmsUrl}` for a real HTTPS origin.
public struct RelayInstaller: AppInstaller {
    public struct Failure: SideforgeError {
        public let userFacingMessage: String
        public let technicalDetail: String?
    }

    public let identifier = "com.sideforge.installer.relay"
    public let displayName = "Relay Server Install"

    private let baseURL: URL
    private let sharedSecretProvider: @Sendable () async throws -> String
    private let httpClient: RelayUploadHTTPClient

    public init(
        baseURL: URL,
        sharedSecretProvider: @escaping @Sendable () async throws -> String,
        httpClient: RelayUploadHTTPClient = URLSession.shared
    ) {
        self.baseURL = baseURL
        self.sharedSecretProvider = sharedSecretProvider
        self.httpClient = httpClient
    }

    public func install(_ package: SignedPackage, progress: (@Sendable (Double) -> Void)? = nil) async throws -> InstallHandoff {
        let secret = try await sharedSecretProvider()

        // Fail fast if the relay can't even be reached (Tailscale off, wrong address) — before
        // reading and encoding what may be a very large IPA just to learn that after the fact.
        // Only a transport failure stops here; any HTTP response, even an error one, means the
        // server is there and the real upload below will report the precise problem.
        var healthRequest = URLRequest(url: baseURL.appendingPathComponent("health"))
        healthRequest.timeoutInterval = 6
        do {
            _ = try await httpClient.data(for: healthRequest)
        } catch {
            throw Failure(
                userFacingMessage: "Couldn't reach the relay server. Check that it's running and that you're connected to its network (e.g. Tailscale).",
                technicalDetail: String(describing: error)
            )
        }

        let fileData: Data
        do {
            fileData = try Data(contentsOf: package.ipaURL)
        } catch {
            throw Failure(userFacingMessage: "Couldn't read the signed app to upload.", technicalDetail: String(describing: error))
        }

        let multipart = MultipartFormDataBuilder.build(
            fieldName: "file",
            fileName: package.ipaURL.lastPathComponent,
            fileData: fileData
        )

        var request = URLRequest(url: baseURL.appendingPathComponent("api/ota/upload-signed"))
        request.httpMethod = "POST"
        request.setValue(multipart.contentType, forHTTPHeaderField: "Content-Type")
        request.setValue(secret, forHTTPHeaderField: "X-Sideforge-Relay-Secret")

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await httpClient.upload(for: request, from: multipart.body, progress: progress)
        } catch {
            throw Failure(userFacingMessage: "Couldn't reach the relay server.", technicalDetail: String(describing: error))
        }

        guard let httpResponse = response as? HTTPURLResponse else {
            throw Failure(userFacingMessage: "The relay server returned an unexpected response.", technicalDetail: nil)
        }
        guard (200..<300).contains(httpResponse.statusCode) else {
            throw Failure(
                userFacingMessage: httpResponse.statusCode == 401
                    ? "The relay server rejected the request — check the shared secret in Settings."
                    : "The relay server couldn't accept the upload.",
                technicalDetail: "HTTP \(httpResponse.statusCode)"
            )
        }

        let decoded: UploadResponse
        do {
            decoded = try JSONDecoder().decode(UploadResponse.self, from: data)
        } catch {
            throw Failure(userFacingMessage: "The relay server's response couldn't be read.", technicalDetail: String(describing: error))
        }

        guard let itmsURL = URL(string: decoded.itmsUrl) else {
            throw Failure(userFacingMessage: "The relay server returned an invalid install link.", technicalDetail: decoded.itmsUrl)
        }

        return .openURL(itmsURL)
    }

    private struct UploadResponse: Decodable {
        let fileName: String
        let manifestUrl: String
        let itmsUrl: String
    }
}

/// Networking seam so tests can substitute a stub instead of hitting real network. Mirrors
/// `GuardKit.ReputationHTTPClient`, plus an upload with progress reporting.
public protocol RelayUploadHTTPClient: Sendable {
    func data(for request: URLRequest) async throws -> (Data, URLResponse)
    func upload(for request: URLRequest, from bodyData: Data, progress: (@Sendable (Double) -> Void)?) async throws -> (Data, URLResponse)
}

extension URLSession: RelayUploadHTTPClient {
    public func upload(
        for request: URLRequest,
        from bodyData: Data,
        progress: (@Sendable (Double) -> Void)?
    ) async throws -> (Data, URLResponse) {
        let delegate = progress.map { UploadProgressDelegate(onProgress: $0) }
        return try await upload(for: request, from: bodyData, delegate: delegate)
    }
}

/// Reports `didSendBodyData` as a fraction. Per-task delegates (iOS 15+) are called on the
/// session's delegate queue, not the main actor — hence the `@Sendable` closure.
private final class UploadProgressDelegate: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
    private let onProgress: @Sendable (Double) -> Void

    init(onProgress: @escaping @Sendable (Double) -> Void) {
        self.onProgress = onProgress
    }

    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        didSendBodyData bytesSent: Int64,
        totalBytesSent: Int64,
        totalBytesExpectedToSend: Int64
    ) {
        guard totalBytesExpectedToSend > 0 else { return }
        onProgress(min(1, Double(totalBytesSent) / Double(totalBytesExpectedToSend)))
    }
}
