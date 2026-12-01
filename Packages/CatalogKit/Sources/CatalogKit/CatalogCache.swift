import Foundation
import SideforgeCore

/// The last successfully-fetched app list for each source, kept under `Cache/catalog/` so Discover
/// can show something immediately on launch (and when offline) and refresh behind it, instead of
/// a blank screen with a spinner every time. Disposable by design — Settings → Storage → Clear
/// Cache removes it, and the next refresh rebuilds it.
///
/// A missing or unreadable file is simply "nothing cached" (`nil`), never an error: a cache that
/// can break the screen it exists to speed up is worse than no cache.
public struct CatalogCache: Sendable {
    private let directoryURL: URL

    public init(storage: SideforgeStorage) {
        directoryURL = storage.url(for: .cache).appendingPathComponent("catalog", isDirectory: true)
    }

    public func apps(forSourceID sourceID: String) -> [CatalogApp]? {
        guard let data = try? Data(contentsOf: fileURL(forSourceID: sourceID)) else { return nil }
        return try? JSONDecoder().decode([CatalogApp].self, from: data)
    }

    public func store(_ apps: [CatalogApp], forSourceID sourceID: String) {
        guard let data = try? JSONEncoder().encode(apps) else { return }
        try? FileManager.default.createDirectory(at: directoryURL, withIntermediateDirectories: true)
        try? data.write(to: fileURL(forSourceID: sourceID), options: .atomic)
    }

    public func remove(sourceID: String) {
        try? FileManager.default.removeItem(at: fileURL(forSourceID: sourceID))
    }

    /// Source ids are UUIDs for user-added sources but are free-form strings in general, so the
    /// filename is a percent-encoded form — distinct ids can never collide, and nothing in an id
    /// can escape the directory.
    private func fileURL(forSourceID sourceID: String) -> URL {
        let safe = sourceID.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? "source"
        return directoryURL.appendingPathComponent(safe + ".json")
    }
}
