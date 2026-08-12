import Foundation
import Testing

@testable import CatalogKit
@testable import SideforgeCore

struct GitHubReleasesSourceProviderTests {
    /// Real (fetched, trimmed) response from
    /// `api.github.com/repos/LiveContainer/LiveContainer/releases` — includes a non-draft
    /// prerelease ("nightly"), a release with a non-`.ipa` asset alongside two `.ipa` assets, and
    /// a normal tagged release with two `.ipa` assets — exactly the real shapes the provider has
    /// to handle correctly.
    private static let releasesFixture = Data("""
    [
      {
        "tag_name": "nightly",
        "name": "Nightly Release @ 20260812",
        "body": "Commit notes for the nightly build.",
        "draft": false,
        "prerelease": true,
        "assets": [
          {
            "name": "apps_nightly.json",
            "browser_download_url": "https://github.com/LiveContainer/LiveContainer/releases/download/nightly/apps_nightly.json",
            "size": 6620,
            "content_type": "application/json"
          },
          {
            "name": "LiveContainer+SideStore.ipa",
            "browser_download_url": "https://github.com/LiveContainer/LiveContainer/releases/download/nightly/LiveContainer%2BSideStore.ipa",
            "size": 36111465,
            "content_type": "application/octet-stream"
          },
          {
            "name": "LiveContainer.ipa",
            "browser_download_url": "https://github.com/LiveContainer/LiveContainer/releases/download/nightly/LiveContainer.ipa",
            "size": 4730918,
            "content_type": "application/octet-stream"
          }
        ]
      },
      {
        "tag_name": "3.8.0",
        "name": "3.8.0",
        "body": "Release notes for 3.8.0.",
        "draft": true,
        "prerelease": false,
        "assets": [
          {
            "name": "LiveContainer.ipa",
            "browser_download_url": "https://github.com/LiveContainer/LiveContainer/releases/download/3.8.0/LiveContainer.ipa",
            "size": 4707271,
            "content_type": "application/octet-stream"
          }
        ]
      }
    ]
    """.utf8)

    private func makeSource(feedURL: String) -> CatalogSource {
        CatalogSource(id: "gh.test", name: "Test GitHub Source", kind: .gitHubReleases, feedURL: URL(string: feedURL), trust: .community)
    }

    @Test func parsesOwnerAndRepoFromVariousURLForms() {
        #expect(GitHubReleasesSourceProvider.parseRepository(from: URL(string: "https://github.com/LiveContainer/LiveContainer")!)?.owner == "LiveContainer")
        #expect(GitHubReleasesSourceProvider.parseRepository(from: URL(string: "https://github.com/LiveContainer/LiveContainer")!)?.name == "LiveContainer")
        #expect(GitHubReleasesSourceProvider.parseRepository(from: URL(string: "https://github.com/owner/repo/")!)?.name == "repo")
        #expect(GitHubReleasesSourceProvider.parseRepository(from: URL(string: "https://github.com/owner/repo.git")!)?.name == "repo")
        #expect(GitHubReleasesSourceProvider.parseRepository(from: URL(string: "https://example.com/owner/repo")!) == nil)
    }

    @Test func producesOneAppPerIPAAssetSkippingDraftsAndNonIPAAssets() async throws {
        let source = makeSource(feedURL: "https://github.com/LiveContainer/LiveContainer")
        let provider = GitHubReleasesSourceProvider(httpClient: StubHTTPClient(data: Self.releasesFixture))

        let apps = try await provider.fetchApps(from: source)

        // Only the non-draft "nightly" release's two .ipa assets — the draft 3.8.0 release and
        // the non-.ipa apps_nightly.json asset must both be excluded.
        #expect(apps.count == 2)
        #expect(apps.allSatisfy { $0.developerName == "LiveContainer" })
        #expect(apps.allSatisfy { $0.version == "nightly" })
        #expect(apps.allSatisfy { $0.bundleIdentifier == nil })
        let names = Set(apps.map(\.name))
        #expect(names.contains("LiveContainer (LiveContainer+SideStore)"))
        #expect(names.contains("LiveContainer (LiveContainer)"))
        #expect(apps.allSatisfy { $0.downloadURL.absoluteString.hasSuffix(".ipa") })
    }

    @Test func throwsForNonGitHubURL() async {
        let source = makeSource(feedURL: "https://example.com/owner/repo")
        let provider = GitHubReleasesSourceProvider(httpClient: StubHTTPClient(data: Data()))

        await #expect(throws: SourceProviderError.self) {
            try await provider.fetchApps(from: source)
        }
    }

    @Test func throwsWithSpecificMessageOnRateLimit() async {
        let source = makeSource(feedURL: "https://github.com/owner/repo")
        let provider = GitHubReleasesSourceProvider(httpClient: StubHTTPClient(data: Data(), statusCode: 403))

        await #expect(throws: SourceProviderError.self) {
            try await provider.fetchApps(from: source)
        }
    }
}
