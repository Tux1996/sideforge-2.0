import Foundation

@testable import InstallKit

/// Captures the outgoing request/body for assertions and returns a fixed, canned response
/// instead of hitting real network — same stub-network pattern as `CatalogKitTests.StubHTTPClient`
/// and `DownloadKitTests.StubURLProtocol`.
final class StubRelayHTTPClient: RelayUploadHTTPClient, @unchecked Sendable {
    private(set) var capturedRequest: URLRequest?
    private(set) var capturedBody: Data?
    private(set) var healthCheckCount = 0
    /// Fractions reported through `progress` during the upload, to exercise the callback path.
    var progressFractionsToReport: [Double] = []
    var healthCheckError: Error?

    private let responseData: Data
    private let statusCode: Int
    private let error: Error?

    init(responseData: Data = Data(), statusCode: Int = 200, error: Error? = nil) {
        self.responseData = responseData
        self.statusCode = statusCode
        self.error = error
    }

    func data(for request: URLRequest) async throws -> (Data, URLResponse) {
        healthCheckCount += 1
        if let healthCheckError { throw healthCheckError }
        let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: nil)!
        return (Data(#"{"status":"ok"}"#.utf8), response)
    }

    func upload(
        for request: URLRequest,
        from bodyData: Data,
        progress: (@Sendable (Double) -> Void)?
    ) async throws -> (Data, URLResponse) {
        capturedRequest = request
        capturedBody = bodyData
        for fraction in progressFractionsToReport { progress?(fraction) }
        if let error {
            throw error
        }
        let response = HTTPURLResponse(url: request.url!, statusCode: statusCode, httpVersion: "HTTP/1.1", headerFields: nil)!
        return (responseData, response)
    }
}
