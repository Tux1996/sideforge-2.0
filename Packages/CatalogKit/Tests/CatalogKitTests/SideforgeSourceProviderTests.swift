import CryptoKit
import Foundation
import Testing

@testable import CatalogKit
@testable import SideforgeCore

/// Unlike `StubHTTPClient`, returns different fixed responses per exact URL — `verifySource`
/// needs to fetch both the feed and its sibling `.sig` resource in one call, with independently
/// controllable responses (including a missing `.sig`, i.e. a 404).
private final class RoutedStubHTTPClient: HTTPClient, @unchecked Sendable {
    private let routes: [URL: (data: Data, statusCode: Int)]

    init(routes: [URL: (data: Data, statusCode: Int)]) {
        self.routes = routes
    }

    func data(from url: URL) async throws -> (Data, URLResponse) {
        guard let route = routes[url] else {
            let response = HTTPURLResponse(url: url, statusCode: 404, httpVersion: "HTTP/1.1", headerFields: nil)!
            return (Data(), response)
        }
        let response = HTTPURLResponse(url: url, statusCode: route.statusCode, httpVersion: "HTTP/1.1", headerFields: nil)!
        return (route.data, response)
    }
}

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

    @Test func verifySourceReturnsVerifiedForValidSignature() async throws {
        let feedURL = URL(string: "https://example.com/sideforge-source.json")!
        let sigURL = feedURL.appendingPathExtension("sig")
        let privateKey = Curve25519.Signing.PrivateKey()
        let signatureBase64 = try SideforgeSourceSigner.sign(feedBytes: Self.fixture, privateKey: privateKey)

        let source = CatalogSource(
            id: "sf.signed",
            name: "Signed Source",
            kind: .sideforgeSource,
            feedURL: feedURL,
            trust: .unverified,
            publisherPublicKeyBase64: privateKey.publicKey.rawRepresentation.base64EncodedString()
        )
        let provider = SideforgeSourceProvider(httpClient: RoutedStubHTTPClient(routes: [
            feedURL: (Self.fixture, 200),
            sigURL: (Data(signatureBase64.utf8), 200),
        ]))

        #expect(await provider.verifySource(source) == .verified)
    }

    @Test func verifySourceReturnsMismatchForTamperedFeed() async throws {
        let feedURL = URL(string: "https://example.com/sideforge-source.json")!
        let sigURL = feedURL.appendingPathExtension("sig")
        let privateKey = Curve25519.Signing.PrivateKey()
        // Sign different bytes than what the feed route actually serves.
        let signatureBase64 = try SideforgeSourceSigner.sign(feedBytes: Data("different bytes".utf8), privateKey: privateKey)

        let source = CatalogSource(
            id: "sf.tampered",
            name: "Tampered Source",
            kind: .sideforgeSource,
            feedURL: feedURL,
            trust: .unverified,
            publisherPublicKeyBase64: privateKey.publicKey.rawRepresentation.base64EncodedString()
        )
        let provider = SideforgeSourceProvider(httpClient: RoutedStubHTTPClient(routes: [
            feedURL: (Self.fixture, 200),
            sigURL: (Data(signatureBase64.utf8), 200),
        ]))

        #expect(await provider.verifySource(source) == .signatureMismatch)
    }

    @Test func verifySourceReturnsMissingSignatureWhenNoSigServed() async throws {
        let feedURL = URL(string: "https://example.com/sideforge-source.json")!
        let source = CatalogSource(
            id: "sf.unsigned",
            name: "Unsigned Source",
            kind: .sideforgeSource,
            feedURL: feedURL,
            trust: .unverified,
            publisherPublicKeyBase64: Curve25519.Signing.PrivateKey().publicKey.rawRepresentation.base64EncodedString()
        )
        let provider = SideforgeSourceProvider(httpClient: RoutedStubHTTPClient(routes: [feedURL: (Self.fixture, 200)]))

        #expect(await provider.verifySource(source) == .missingSignature)
    }

    @Test func verifySourceReturnsNotApplicableForNonSideforgeSourceKind() async {
        let source = CatalogSource(id: "alt.1", name: "AltSource", kind: .altSource, feedURL: URL(string: "https://example.com/apps.json"), trust: .community)
        let provider = SideforgeSourceProvider(httpClient: RoutedStubHTTPClient(routes: [:]))

        #expect(await provider.verifySource(source) == .notApplicable)
    }
}
