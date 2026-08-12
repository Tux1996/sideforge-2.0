import Foundation
import Testing

@testable import CatalogKit
@testable import SideforgeCore

struct SideforgeSourceProviderTests {
    private static let fixture = Data("""
    {
      "schemaVersion": 1,
      "signature": null,
      "apps": [
        {
          "name": "Apollo",
          "bundleIdentifier": "com.example.apollo",
          "developerName": "Example Dev",
          "version": "2.0",
          "downloadURL": "https://example.com/Apollo.ipa",
          "size": 4096
        }
      ]
    }
    """.utf8)

    @Test func decodesApps() async throws {
        let source = CatalogSource(
            id: "sf.test",
            name: "Test Sideforge Source",
            kind: .sideforgeSource,
            feedURL: URL(string: "https://example.com/sideforge-source.json"),
            trust: .unverified
        )
        let provider = SideforgeSourceProvider(httpClient: StubHTTPClient(data: Self.fixture))

        let apps = try await provider.fetchApps(from: source)

        #expect(apps.count == 1)
        #expect(apps[0].bundleIdentifier == "com.example.apollo")
        #expect(apps[0].downloadURL.absoluteString == "https://example.com/Apollo.ipa")
    }

    @Test func throwsOnInvalidJSON() async {
        let source = CatalogSource(
            id: "sf.broken",
            name: "Broken",
            kind: .sideforgeSource,
            feedURL: URL(string: "https://example.com/broken.json"),
            trust: .unverified
        )
        let provider = SideforgeSourceProvider(httpClient: StubHTTPClient(data: Data("not json".utf8)))

        await #expect(throws: SourceProviderError.self) {
            try await provider.fetchApps(from: source)
        }
    }
}
