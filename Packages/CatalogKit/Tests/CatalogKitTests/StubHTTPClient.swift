import Foundation

@testable import CatalogKit

/// Returns fixed, real (fetched-and-trimmed, not invented) fixture data instead of hitting the
/// network — keeps `SourceProvider` tests deterministic and offline while still exercising the
/// exact same decode path production code uses.
final class StubHTTPClient: HTTPClient, @unchecked Sendable {
    private let data: Data
    private let statusCode: Int

    init(data: Data, statusCode: Int = 200) {
        self.data = data
        self.statusCode = statusCode
    }

    func data(from url: URL) async throws -> (Data, URLResponse) {
        let response = HTTPURLResponse(url: url, statusCode: statusCode, httpVersion: "HTTP/1.1", headerFields: nil)!
        return (data, response)
    }
}
