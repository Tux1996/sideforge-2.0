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

        return feed.apps.compactMap { $0.asCatalogApp(source: source) }.uniquingIDs()
    }
}

extension Array where Element == CatalogApp {
    /// App ids are built from source + bundle identifier, and large real-world feeds list the same
    /// bundle identifier more than once (different tweaks or versions of one app). Duplicate ids
    /// make SwiftUI lists show and open the wrong row, so repeats get a `#2`, `#3`… suffix; the
    /// first occurrence keeps its plain id.
    func uniquingIDs() -> [CatalogApp] {
        var seen: [String: Int] = [:]
        return map { app in
            let count = (seen[app.id] ?? 0) + 1
            seen[app.id] = count
            guard count > 1 else { return app }
            return CatalogApp(
                id: "\(app.id)#\(count)",
                name: app.name,
                developerName: app.developerName,
                bundleIdentifier: app.bundleIdentifier,
                version: app.version,
                iconURL: app.iconURL,
                screenshotURLs: app.screenshotURLs,
                summary: app.summary,
                releaseNotes: app.releaseNotes,
                downloadURL: app.downloadURL,
                declaredSHA256: app.declaredSHA256,
                declaredSizeInBytes: app.declaredSizeInBytes,
                minimumOSVersion: app.minimumOSVersion,
                source: app.source
            )
        }
    }
}
