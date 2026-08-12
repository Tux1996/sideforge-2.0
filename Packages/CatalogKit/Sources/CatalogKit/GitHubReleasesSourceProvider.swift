import Foundation
import SideforgeCore

/// Scans a GitHub repository's Releases for `.ipa` assets — spec item 20. `feedURL` is the
/// repo's own page (`https://github.com/owner/repo`), not an API URL; this derives the real
/// GitHub REST API URL itself.
///
/// No authentication support in this phase — unauthenticated requests are limited to 60/hour by
/// GitHub, a real, documented limitation surfaced as an honest error rather than silently
/// retried or worked around.
public struct GitHubReleasesSourceProvider: SourceProvider {
    public let sourceKind: CatalogSource.Kind = .gitHubReleases

    private let httpClient: HTTPClient

    public init(httpClient: HTTPClient = URLSession.shared) {
        self.httpClient = httpClient
    }

    public func fetchApps(from source: CatalogSource) async throws -> [CatalogApp] {
        guard let feedURL = source.feedURL, let repository = Self.parseRepository(from: feedURL) else {
            throw SourceProviderError(
                userFacingMessage: "\"\(source.name)\" isn't a GitHub repository URL (expected something like https://github.com/owner/repo).",
                technicalDetail: "Couldn't parse owner/repo from \(source.feedURL?.absoluteString ?? "nil")"
            )
        }

        guard let apiURL = URL(string: "https://api.github.com/repos/\(repository.owner)/\(repository.name)/releases") else {
            throw SourceProviderError(userFacingMessage: "Couldn't build a GitHub API URL for \"\(source.name)\".", technicalDetail: nil)
        }

        let data: Data
        do {
            let (fetchedData, response) = try await httpClient.data(from: apiURL)
            if let httpResponse = response as? HTTPURLResponse, !(200..<300).contains(httpResponse.statusCode) {
                if httpResponse.statusCode == 403 {
                    throw SourceProviderError(
                        userFacingMessage: "GitHub rate-limited this request. Unauthenticated requests are limited to 60 per hour — try again later.",
                        technicalDetail: "HTTP 403 fetching \(apiURL.absoluteString)"
                    )
                }
                if httpResponse.statusCode == 404 {
                    throw SourceProviderError(
                        userFacingMessage: "Couldn't find the GitHub repository \"\(repository.owner)/\(repository.name)\".",
                        technicalDetail: "HTTP 404 fetching \(apiURL.absoluteString)"
                    )
                }
                throw SourceProviderError(
                    userFacingMessage: "Couldn't reach \"\(source.name)\" on GitHub.",
                    technicalDetail: "Unexpected HTTP status \(httpResponse.statusCode) fetching \(apiURL.absoluteString)"
                )
            }
            data = fetchedData
        } catch let error as SourceProviderError {
            throw error
        } catch {
            throw SourceProviderError(
                userFacingMessage: "Couldn't reach \"\(source.name)\" on GitHub.",
                technicalDetail: String(describing: error)
            )
        }

        let releases: [GitHubRelease]
        do {
            releases = try JSONDecoder().decode(LenientArray<GitHubRelease>.self, from: data).elements
        } catch {
            throw SourceProviderError(
                userFacingMessage: "GitHub's response for \"\(source.name)\" wasn't in the expected format.",
                technicalDetail: String(describing: error)
            )
        }

        return releases
            .filter { !$0.draft }
            .flatMap { release -> [CatalogApp] in
                let ipaAssets = release.assets.filter(\.isIPA)
                return ipaAssets.map { asset in
                    CatalogApp(
                        id: "\(source.id).\(release.tagName).\(asset.name)",
                        name: ipaAssets.count > 1 ? "\(repository.name) (\(asset.name.dropLast(4)))" : repository.name,
                        developerName: repository.owner,
                        version: release.tagName,
                        releaseNotes: release.body,
                        downloadURL: asset.browserDownloadURL,
                        declaredSizeInBytes: asset.size,
                        source: source
                    )
                }
            }
    }

    struct Repository {
        let owner: String
        let name: String
    }

    /// Accepts `https://github.com/owner/repo`, with or without a trailing slash or `.git`.
    static func parseRepository(from url: URL) -> Repository? {
        guard let host = url.host, host == "github.com" || host == "www.github.com" else { return nil }
        let components = url.pathComponents.filter { $0 != "/" }
        guard components.count >= 2 else { return nil }
        let owner = components[0]
        let name = components[1].hasSuffix(".git") ? String(components[1].dropLast(4)) : components[1]
        guard !owner.isEmpty, !name.isEmpty else { return nil }
        return Repository(owner: owner, name: name)
    }
}
