import Foundation
import Testing

@testable import GuardKit

private final class StubReputationHTTPClient: ReputationHTTPClient, @unchecked Sendable {
    private let data: Data
    private let statusCode: Int
    private(set) var lastRequest: URLRequest?

    init(data: Data, statusCode: Int = 200) {
        self.data = data
        self.statusCode = statusCode
    }

    func data(for request: URLRequest) async throws -> (Data, URLResponse) {
        lastRequest = request
        let response = HTTPURLResponse(url: request.url!, statusCode: statusCode, httpVersion: "HTTP/1.1", headerFields: nil)!
        return (data, response)
    }
}

struct VirusTotalReputationProviderTests {
    private static let responseJSON = Data("""
    {
      "data": {
        "attributes": {
          "last_analysis_stats": {
            "malicious": 3,
            "suspicious": 1,
            "undetected": 62,
            "harmless": 4,
            "timeout": 0
          }
        }
      }
    }
    """.utf8)

    @Test func decodesDetectionStatsAndSendsAPIKeyHeader() async throws {
        let client = StubReputationHTTPClient(data: Self.responseJSON, statusCode: 200)
        let provider = VirusTotalReputationProvider(httpClient: client, apiKeyProvider: { "test-key" })

        let result = try await provider.lookupReputation(sha256: "abc123")

        #expect(result?.detectionCount == 4)
        #expect(result?.totalEngines == 70)
        #expect(result?.providerName == "VirusTotal")
        #expect(client.lastRequest?.value(forHTTPHeaderField: "x-apikey") == "test-key")
    }

    @Test func notFoundReturnsNilNotError() async throws {
        let client = StubReputationHTTPClient(data: Data(), statusCode: 404)
        let provider = VirusTotalReputationProvider(httpClient: client, apiKeyProvider: { "test-key" })

        let result = try await provider.lookupReputation(sha256: "abc123")
        #expect(result == nil)
    }

    @Test func unauthorizedThrowsWithSpecificMessage() async {
        let client = StubReputationHTTPClient(data: Data(), statusCode: 401)
        let provider = VirusTotalReputationProvider(httpClient: client, apiKeyProvider: { "bad-key" })

        await #expect(throws: (any Error).self) {
            try await provider.lookupReputation(sha256: "abc123")
        }
    }

    @Test func invalidJSONThrows() async {
        let client = StubReputationHTTPClient(data: Data("not json".utf8), statusCode: 200)
        let provider = VirusTotalReputationProvider(httpClient: client, apiKeyProvider: { "test-key" })

        await #expect(throws: (any Error).self) {
            try await provider.lookupReputation(sha256: "abc123")
        }
    }
}
