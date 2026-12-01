import Foundation

/// Everything on disk that belongs to a `LibraryEntry`, and the cleanup that goes with it.
///
/// `LibraryEntry` only stores *filenames* (`originalIPAPath`, `signedIPAPath`,
/// `installedGuardReportPath`) — each lives under a fixed `SideforgeStorage.Directory`, so they
/// survive app reinstalls/container moves. Nothing used to delete those files: removing an entry
/// (there was no way to) or re-signing an app left the old signed IPA behind forever, and
/// `Originals/`, `Signed/`, `Reports/` aren't clearable from Settings → Storage, so disk use only
/// ever grew. This is the one place that knows how an entry maps to files.
public enum LibraryFiles {
    /// The files an entry owns, resolved against `storage`. Tolerates a stored absolute path from
    /// an older build by reducing it to its last component (the same tolerance `LibraryView`'s
    /// install path already applies).
    public static func fileURLs(for entry: LibraryEntry, in storage: SideforgeStorage) -> [URL] {
        var urls: [URL] = []
        if let path = entry.signedIPAPath { urls.append(storage.url(for: .signed).appendingPathComponent(lastComponent(path))) }
        if let path = entry.originalIPAPath { urls.append(storage.url(for: .originals).appendingPathComponent(lastComponent(path))) }
        if let path = entry.installedGuardReportPath { urls.append(storage.url(for: .reports).appendingPathComponent(lastComponent(path))) }
        return urls
    }

    /// Deletes every file `entry` owns. Missing files are fine (already gone is the goal).
    public static func deleteFiles(for entry: LibraryEntry, in storage: SideforgeStorage) {
        for url in fileURLs(for: entry, in: storage) {
            try? FileManager.default.removeItem(at: url)
        }
    }

    /// Files in `Originals/`, `Signed/`, and `Reports/` that no entry in `entries` references.
    ///
    /// `minimumAge` skips anything modified more recently than that: an IPA just imported into
    /// `Originals/` isn't in the Library until it's signed, and someone looking at its Guard report
    /// must not have the file pulled out from under them by a cleanup run in another tab.
    public static func orphanedFiles(
        referencedBy entries: [LibraryEntry],
        in storage: SideforgeStorage,
        minimumAge: TimeInterval = 24 * 60 * 60,
        now: Date = .now
    ) -> [URL] {
        let referenced = Set(entries.flatMap { fileURLs(for: $0, in: storage) }.map(\.standardizedFileURL))
        var orphans: [URL] = []
        for directory in [SideforgeStorage.Directory.originals, .signed, .reports] {
            let contents = (try? FileManager.default.contentsOfDirectory(
                at: storage.url(for: directory),
                includingPropertiesForKeys: [.contentModificationDateKey],
                options: [.skipsHiddenFiles]
            )) ?? []
            for url in contents where !referenced.contains(url.standardizedFileURL) {
                let modified = (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? .distantPast
                if now.timeIntervalSince(modified) >= minimumAge {
                    orphans.append(url)
                }
            }
        }
        return orphans
    }

    /// Deletes `orphanedFiles(...)` and returns how many bytes that freed.
    @discardableResult
    public static func deleteOrphans(
        referencedBy entries: [LibraryEntry],
        in storage: SideforgeStorage,
        minimumAge: TimeInterval = 24 * 60 * 60,
        now: Date = .now
    ) -> Int64 {
        var freed: Int64 = 0
        for url in orphanedFiles(referencedBy: entries, in: storage, minimumAge: minimumAge, now: now) {
            let size = (try? url.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0
            if (try? FileManager.default.removeItem(at: url)) != nil {
                freed += Int64(size)
            }
        }
        return freed
    }

    private static func lastComponent(_ path: String) -> String {
        (path as NSString).lastPathComponent
    }
}
