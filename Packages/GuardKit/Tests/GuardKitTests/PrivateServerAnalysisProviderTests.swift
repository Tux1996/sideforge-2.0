import Foundation
import Testing

@testable import GuardKit

private final class StubReputationHTTPClient: ReputationHTTPClient, @unchecked Sendable {
    private let data: Data
    private let statusCode: Int
    private(set) var lastURL: URL?

    init(data: Data, statusCode: Int = 200) {
        self.data = data
        self.statusCode = statusCode
    }

    func data(for request: URLRequest) async throws -> (Data, URLResponse) {
        lastURL = request.url
        let response = HTTPURLResponse(url: request.url!, statusCode: statusCode, httpVersion: "HTTP/1.1", headerFields: nil)!
        return (data, response)
    }
}

struct PrivateServerAnalysisProviderTests {
    @Test func decodesOwnMinimalContract() async throws {
        let json = Data(#"{"detectionCount": 2, "totalEngines": 5, "permalink": "https://server.example/r/abc"}"#.utf8)
        let client = StubReputationHTTPClient(data: json, statusCode: 200)
        let provider = PrivateServerAnalysisProvider(baseURL: URL(string: "https://server.example")!, httpClient: client)

        let result = try await provider.lookupReputation(sha256: "abc123")

        #expect(result?.detectionCount == 2)
        #expect(result?.totalEngines == 5)
        #expect(result?.permalink?.absoluteString == "https://server.example/r/abc")
        #expect(client.lastURL?.absoluteString == "https://server.example/reputation/abc123")
    }

    @Test func notFoundReturnsNil() async throws {
        let client = StubReputationHTTPClient(data: Data(), statusCode: 404)
        let provider = PrivateServerAnalysisProvider(baseURL: URL(string: "https://server.example")!, httpClient: client)

        #expect(try await provider.lookupReputation(sha256: "abc123") == nil)
    }

    @Test func serverErrorThrows() async {
        let client = StubReputationHTTPClient(data: Data(), statusCode: 500)
        let provider = PrivateServerAnalysisProvider(baseURL: URL(string: "https://server.example")!, httpClient: client)

        await #expect(throws: (any Error).self) {
            try await provider.lookupReputation(sha256: "abc123")
        }
    }
}
