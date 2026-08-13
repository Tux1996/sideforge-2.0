import Foundation
import SideforgeCore

/// One outbound reputation lookup — SECURITY.md's "visible privacy activity log" made real.
/// Only the first 12 hex characters of the hash are ever recorded, not the full value: this
/// log's entire purpose is proving nothing silent happened, not indexing every scanned app.
public struct PrivacyActivityLogEntry: Codable, Sendable, Identifiable, Hashable {
    public var id: UUID
    public var date: Date
    public var providerName: String
    public var sha256Prefix: String

    public init(id: UUID = UUID(), date: Date = .now, providerName: String, sha256Prefix: String) {
        self.id = id
        self.date = date
        self.providerName = providerName
        self.sha256Prefix = sha256Prefix
    }
}

/// Persisted as `Cache/privacy-activity-log.json` — same read-index/write-index shape
/// `CatalogKit.JSONSourceRepository` already uses, a corrupt file becomes an empty log rather
/// than crashing or throwing. Capped at the most recent 50 entries.
public enum PrivacyActivityLog {
    private static let fileName = "privacy-activity-log.json"
    public static let maximumEntries = 50

    public static func entries(storage: SideforgeStorage) -> [PrivacyActivityLogEntry] {
        readIndex(storage: storage)
    }

    public static func record(providerName: String, sha256: String, dependencies: SideforgeDependencies) {
        var index = readIndex(storage: dependencies.storage)
        index.insert(
            PrivacyActivityLogEntry(providerName: providerName, sha256Prefix: String(sha256.prefix(12))),
            at: 0
        )
        if index.count > maximumEntries {
            index = Array(index.prefix(maximumEntries))
        }
        writeIndex(index, storage: dependencies.storage)
    }

    public static func clear(storage: SideforgeStorage) {
        writeIndex([], storage: storage)
    }

    private static func indexURL(storage: SideforgeStorage) -> URL {
        storage.url(for: .cache).appendingPathComponent(fileName)
    }

    private static func readIndex(storage: SideforgeStorage) -> [PrivacyActivityLogEntry] {
        guard let data = try? Data(contentsOf: indexURL(storage: storage)) else { return [] }
        return (try? JSONDecoder().decode([PrivacyActivityLogEntry].self, from: data)) ?? []
    }

    private static func writeIndex(_ index: [PrivacyActivityLogEntry], storage: SideforgeStorage) {
        guard let data = try? JSONEncoder().encode(index) else { return }
        try? data.write(to: indexURL(storage: storage), options: .atomic)
    }
}
