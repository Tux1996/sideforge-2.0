import Foundation

@testable import InstallKit

/// Captures the outgoing request/body for assertions and returns a fixed, canned response
/// instead of hitting real network — same stub-network pattern as `CatalogKitTests.StubHTTPClient`
/// and `DownloadKitTests.StubURLProtocol`.
final class StubRelayHTTPClient: RelayUploadHTTPClient, @unchecked Sendable {
    private(set) var capturedRequest: URLRequest?
    private(set) var capturedBody: Data?

    private let responseData: Data
    private let statusCode: Int
    private let error: Error?

    init(responseData: Data = Data(), statusCode: Int = 200, error: Error? = nil) {
        self.responseData = responseData
        self.statusCode = statusCode
        self.error = error
    }

    func upload(for request: URLRequest, from bodyData: Data) async throws -> (Data, URLResponse) {
        capturedRequest = request
        capturedBody = bodyData
        if let error {
            throw error
        }
        let response = HTTPURLResponse(url: request.url!, statusCode: statusCode, httpVersion: "HTTP/1.1", headerFields: nil)!
        return (responseData, response)
    }
}
