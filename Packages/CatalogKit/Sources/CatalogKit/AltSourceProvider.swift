import Foundation
import SideforgeCore

/// Fetches and parses a real AltStore-compatible source feed — spec item 20. AltSource is a
/// third-party format Sideforge doesn't control, so a network/decode failure here is reported
/// plainly rather than silently returning an empty list, matching `DirectIPASourceProvider`'s
/// existing error-honesty posture.
public struct AltSourceProvider: SourceProvider {
    public let sourceKind: CatalogSource.Kind = .altSource

    private let httpClient: HTTPClient

    public init(httpClient: HTTPClient = URLSession.shared) {
        self.httpClient = httpClient
    }

    public func fetchApps(from source: CatalogSource) async throws -> [CatalogApp] {
        let data = try await FeedFetcher.fetchData(feedURL: source.feedURL, source: source, httpClient: httpClient)

        let feed: AltSourceFeed
        do {
            feed = try JSONDecoder().decode(AltSourceFeed.self, from: data)
        } catch {
            throw SourceProviderError(
                userFacingMessage: "\"\(source.name)\" doesn't look like a valid AltSource feed.",
                technicalDetail: String(describing: error)
            )
        }

        return feed.apps.compactMap { $0.asCatalogApp(source: source) }
    }
}
