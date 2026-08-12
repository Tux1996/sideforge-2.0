import Foundation
import SideforgeCore

/// Persists `GuardReport`s to `SideforgeStorage.Directory.reports` (reserved since Phase 1,
/// unused until now) so a Security Diff can compare an installed app's prior scan against a
/// fresh one for an update — the report itself is the only thing that needs to survive between
/// scans, not the extraction workspace it came from.
public struct GuardReportStore: Sendable {
    private let storage: SideforgeStorage
    private let encoder: JSONEncoder
    private let decoder = JSONDecoder()

    public init(storage: SideforgeStorage) {
        self.storage = storage
        encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        decoder.dateDecodingStrategy = .iso8601
    }

    /// Saves a report keyed by the signed artifact's SHA-256 (not the original's — that's the
    /// stable identity `LibraryEntry.signedSHA256` already tracks for whatever's currently
    /// installed). Returns the path to persist on `LibraryEntry.installedGuardReportPath`.
    public func save(_ report: GuardReport, forSHA256 sha256: String) throws -> String {
        let fileName = "report-\(sha256).json"
        let url = storage.url(for: .reports).appendingPathComponent(fileName)
        let data = try encoder.encode(report)
        try data.write(to: url, options: .atomic)
        return fileName
    }

    /// `relativePath` is whatever `save(_:forSHA256:)` previously returned. Returns `nil` (not a
    /// throw) when the file is missing or unreadable — a report that can no longer be loaded
    /// just means no Security Diff can be shown this time, not a hard failure.
    public func load(relativePath: String) -> GuardReport? {
        let url = storage.url(for: .reports).appendingPathComponent(relativePath)
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? decoder.decode(GuardReport.self, from: data)
    }
}
