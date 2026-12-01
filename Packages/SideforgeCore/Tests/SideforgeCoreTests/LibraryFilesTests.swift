import Foundation
import Testing

@testable import SideforgeCore

struct LibraryFilesTests {
    private static func makeStorage() throws -> (SideforgeStorage, URL) {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        return (try SideforgeStorage(rootURL: root), root)
    }

    private static func write(_ name: String, in directory: SideforgeStorage.Directory, storage: SideforgeStorage, bytes: Int = 10) throws -> URL {
        let url = storage.url(for: directory).appendingPathComponent(name)
        try Data(repeating: 1, count: bytes).write(to: url)
        return url
    }

    private static func entry(signed: String? = nil, original: String? = nil, report: String? = nil) -> LibraryEntry {
        LibraryEntry(
            id: UUID().uuidString,
            name: "App",
            bundleIdentifier: "com.example.app",
            originalIPAPath: original,
            signedIPAPath: signed,
            installedGuardReportPath: report
        )
    }

    @Test func deleteFilesRemovesEverythingTheEntryOwns() throws {
        let (storage, root) = try Self.makeStorage()
        defer { try? FileManager.default.removeItem(at: root) }
        let signed = try Self.write("App-1.ipa", in: .signed, storage: storage)
        let original = try Self.write("App.ipa", in: .originals, storage: storage)
        let report = try Self.write("report-abc.json", in: .reports, storage: storage)
        let other = try Self.write("Other.ipa", in: .signed, storage: storage)

        LibraryFiles.deleteFiles(for: Self.entry(signed: "App-1.ipa", original: "App.ipa", report: "report-abc.json"), in: storage)

        #expect(!FileManager.default.fileExists(atPath: signed.path))
        #expect(!FileManager.default.fileExists(atPath: original.path))
        #expect(!FileManager.default.fileExists(atPath: report.path))
        #expect(FileManager.default.fileExists(atPath: other.path))
    }

    @Test func legacyAbsolutePathsResolveByLastComponent() throws {
        let (storage, root) = try Self.makeStorage()
        defer { try? FileManager.default.removeItem(at: root) }
        let signed = try Self.write("App-1.ipa", in: .signed, storage: storage)

        LibraryFiles.deleteFiles(for: Self.entry(signed: "/old/container/Signed/App-1.ipa"), in: storage)

        #expect(!FileManager.default.fileExists(atPath: signed.path))
    }

    @Test func orphansAreExactlyTheUnreferencedFiles() throws {
        let (storage, root) = try Self.makeStorage()
        defer { try? FileManager.default.removeItem(at: root) }
        let kept = try Self.write("Kept.ipa", in: .signed, storage: storage)
        let orphanSigned = try Self.write("Old.ipa", in: .signed, storage: storage)
        let orphanOriginal = try Self.write("Stray.ipa", in: .originals, storage: storage)

        let orphans = LibraryFiles.orphanedFiles(
            referencedBy: [Self.entry(signed: "Kept.ipa")],
            in: storage,
            minimumAge: 0
        )

        #expect(Set(orphans.map(\.lastPathComponent)) == [orphanSigned.lastPathComponent, orphanOriginal.lastPathComponent])
        #expect(!orphans.contains { $0.lastPathComponent == kept.lastPathComponent })
    }

    @Test func recentFilesAreNeverTreatedAsOrphans() throws {
        let (storage, root) = try Self.makeStorage()
        defer { try? FileManager.default.removeItem(at: root) }
        // An IPA imported moments ago isn't in the Library yet — cleanup must leave it alone.
        _ = try Self.write("JustImported.ipa", in: .originals, storage: storage)

        let orphans = LibraryFiles.orphanedFiles(referencedBy: [], in: storage)

        #expect(orphans.isEmpty)
    }

    @Test func deleteOrphansReportsBytesFreed() throws {
        let (storage, root) = try Self.makeStorage()
        defer { try? FileManager.default.removeItem(at: root) }
        let orphan = try Self.write("Old.ipa", in: .signed, storage: storage, bytes: 100)

        let freed = LibraryFiles.deleteOrphans(referencedBy: [], in: storage, minimumAge: 0)

        #expect(freed == 100)
        #expect(!FileManager.default.fileExists(atPath: orphan.path))
    }
}

struct ClearDisposableCacheTests {
    @Test func keepsTheSourceListAndPrivacyLogButRemovesEverythingElse() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let storage = try SideforgeStorage(rootURL: root)
        let cache = storage.url(for: .cache)
        try Data("[]".utf8).write(to: cache.appendingPathComponent("sources.json"))
        try Data("[]".utf8).write(to: cache.appendingPathComponent("privacy-activity-log.json"))
        try FileManager.default.createDirectory(at: cache.appendingPathComponent("catalog"), withIntermediateDirectories: true)
        try Data("x".utf8).write(to: cache.appendingPathComponent("catalog/feed.json"))
        try Data("x".utf8).write(to: cache.appendingPathComponent("stray.bin"))

        storage.clearDisposableCache()

        let remaining = Set(try FileManager.default.contentsOfDirectory(atPath: cache.path))
        #expect(remaining == ["sources.json", "privacy-activity-log.json"])
    }
}
