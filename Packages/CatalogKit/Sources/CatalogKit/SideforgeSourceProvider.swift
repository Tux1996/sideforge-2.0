import Foundation
import SideforgeCore

/// Fetches and parses a Sideforge Source feed — spec item 20's last format. See
/// `SideforgeSourceFeed`'s doc comment: unsigned in this phase, Phase 7 adds real verification.
public struct SideforgeSourceProvider: SourceProvider {
    public let sourceKind: CatalogSource.Kind = .sideforgeSource

    private let httpClient: HTTPClient

    public init(httpClient: HTTPClient = URLSession.shared) {
        self.httpClient = httpClient
    }

    public func fetchApps(from source: CatalogSource) async throws -> [CatalogApp] {
        let data = try await FeedFetcher.fetchData(feedURL: source.feedURL, source: source, httpClient: httpClient)

        let feed: SideforgeSourceFeed
        do {
            feed = try JSONDecoder().decode(SideforgeSourceFeed.self, from: data)
        } catch {
            throw SourceProviderError(
                userFacingMessage: "\"\(source.name)\" doesn't look like a valid Sideforge Source feed.",
                technicalDetail: String(describing: error)
            )
        }

        return feed.apps.compactMap { $0.asCatalogApp(source: source) }
    }
}
