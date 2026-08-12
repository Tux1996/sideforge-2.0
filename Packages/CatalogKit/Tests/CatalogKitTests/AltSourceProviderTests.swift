import Foundation
import Testing

@testable import CatalogKit
@testable import SideforgeCore

struct AltSourceProviderTests {
    private func makeSource(feedURL: String) -> CatalogSource {
        CatalogSource(id: "alt.test", name: "Test AltSource", kind: .altSource, feedURL: URL(string: feedURL), trust: .community)
    }

    /// Real (fetched, trimmed) `versions[]`-array feed content from `apps.sidestore.io` — the
    /// current, documented AltSource format. Note the per-entry release-notes key here is
    /// `localizedDescription`, not the `versionDescription` AltStore's own docs describe —
    /// confirmed live, not assumed, which is exactly why `AltSourceFeed` accepts both.
    private static let versionsArrayFixture = Data("""
    {
      "name": "SideStore Official",
      "identifier": "com.SideStore.SideStore",
      "apps": [
        {
          "name": "SideStore",
          "bundleIdentifier": "com.SideStore.SideStore",
          "developerName": "SideStore Team",
          "version": "0.6.2",
          "versionDescription": "Old flat description, should be ignored in favor of versions[0].",
          "size": 1,
          "localizedDescription": "SideStore is an alternative app store for non-jailbroken devices.",
          "iconURL": "https://apps.sidestore.io/apps/sidestore/v0.1.1/icon.png",
          "downloadURL": "https://example.invalid/old-flat-download.ipa",
          "screenshotURLs": ["https://apps.sidestore.io/apps/sidestore/v0.1.1/browse-dark.png"],
          "versions": [
            {
              "version": "0.6.2",
              "date": "2025-07-01T01:20:17Z",
              "localizedDescription": "Hey there side community. This is a patch to improve stability.",
              "downloadURL": "https://github.com/SideStore/SideStore/releases/download/0.6.2/SideStore.ipa",
              "size": 28873303
            }
          ]
        }
      ]
    }
    """.utf8)

    /// Real (fetched, trimmed) legacy flat-fields feed content from `AltSourceio/AltSource`.
    private static let flatFieldsFixture = Data("""
    {
      "name": "AltSource",
      "identifier": "com.romanrocks3.altsource.demo",
      "apps": [
        {
          "name": "unc0ver",
          "bundleIdentifier": "science.xnu.undecimus",
          "developerName": "Pwn20wnd & Sam Bingner",
          "subtitle": "The most advanced jailbreak tool.",
          "version": "4.3.1",
          "downloadURL": "https://github.com/pwn20wndstuff/Undecimus/releases/download/v4.3.1/Undecimus-v4.3.1.ipa",
          "localizedDescription": "unc0ver is a jailbreak.",
          "iconURL": "https://raw.githubusercontent.com/pwn20wndstuff/Undecimus/master/icon.png",
          "size": 35483648,
          "screenshotURLs": ["https://quarksources.imfast.io/files/unc0ver/assets/image0.png"]
        },
        {
          "note": "malformed entry on purpose — missing required 'name' and 'bundleIdentifier'"
        },
        {
          "name": "Chimera",
          "bundleIdentifier": "com.electrateam.chimera",
          "developerName": "Electra Team",
          "subtitle": "Chimera is a jailbreak tool for iOS 12.",
          "version": "1.4.0",
          "downloadURL": "https://chimera.sh/downloads/ios/1.4.0-12.0-12.4.ipa",
          "localizedDescription": "Full-fledged jailbreak.",
          "size": 12345
        }
      ]
    }
    """.utf8)

    @Test func decodesLatestFromVersionsArrayPreferringItOverFlatFields() async throws {
        let source = makeSource(feedURL: "https://example.com/apps.json")
        let provider = AltSourceProvider(httpClient: StubHTTPClient(data: Self.versionsArrayFixture))

        let apps = try await provider.fetchApps(from: source)

        #expect(apps.count == 1)
        let app = try #require(apps.first)
        #expect(app.bundleIdentifier == "com.SideStore.SideStore")
        #expect(app.version == "0.6.2")
        #expect(app.downloadURL.absoluteString == "https://github.com/SideStore/SideStore/releases/download/0.6.2/SideStore.ipa")
        #expect(app.declaredSizeInBytes == 28873303)
        #expect(app.releaseNotes == "Hey there side community. This is a patch to improve stability.")
        #expect(app.source.id == source.id)
    }

    @Test func decodesFlatFieldsAndSkipsMalformedEntryWithoutFailingWholeFeed() async throws {
        let source = makeSource(feedURL: "https://example.com/apps.json")
        let provider = AltSourceProvider(httpClient: StubHTTPClient(data: Self.flatFieldsFixture))

        let apps = try await provider.fetchApps(from: source)

        #expect(apps.count == 2)
        #expect(apps.map(\.bundleIdentifier) == ["science.xnu.undecimus", "com.electrateam.chimera"])
        #expect(apps[0].downloadURL.absoluteString.hasSuffix("Undecimus-v4.3.1.ipa"))
    }

    @Test func throwsWithUserFacingMessageOnInvalidJSON() async {
        let source = makeSource(feedURL: "https://example.com/apps.json")
        let provider = AltSourceProvider(httpClient: StubHTTPClient(data: Data("not json".utf8)))

        await #expect(throws: SourceProviderError.self) {
            try await provider.fetchApps(from: source)
        }
    }

    @Test func throwsOnNonSuccessHTTPStatus() async {
        let source = makeSource(feedURL: "https://example.com/apps.json")
        let provider = AltSourceProvider(httpClient: StubHTTPClient(data: Data(), statusCode: 404))

        await #expect(throws: SourceProviderError.self) {
            try await provider.fetchApps(from: source)
        }
    }

    @Test func throwsWhenFeedURLIsMissing() async {
        let source = CatalogSource(id: "alt.broken", name: "Broken", kind: .altSource, trust: .community)
        let provider = AltSourceProvider(httpClient: StubHTTPClient(data: Data()))

        await #expect(throws: SourceProviderError.self) {
            try await provider.fetchApps(from: source)
        }
    }
}
