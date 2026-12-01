import Foundation
import Testing

@testable import CatalogKit
@testable import SideforgeCore

struct CatalogCacheTests {
    private static func makeCache() throws -> (CatalogCache, SideforgeStorage, URL) {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let storage = try SideforgeStorage(rootURL: root)
        return (CatalogCache(storage: storage), storage, root)
    }

    private static func app(_ name: String) -> CatalogApp {
        let source = CatalogSource(id: "s", name: "S", kind: .altSource, feedURL: URL(string: "https://example.com"), trust: .community)
        return CatalogApp(id: name, name: name, version: "1.0", downloadURL: URL(string: "https://example.com/\(name).ipa")!, source: source)
    }

    @Test func storedAppsRoundTrip() throws {
        let (cache, _, root) = try Self.makeCache()
        defer { try? FileManager.default.removeItem(at: root) }

        cache.store([Self.app("Apollo"), Self.app("Delta")], forSourceID: "source-1")

        #expect(cache.apps(forSourceID: "source-1")?.map(\.name) == ["Apollo", "Delta"])
    }

    @Test func missingSourceIsNilNotAnError() throws {
        let (cache, _, root) = try Self.makeCache()
        defer { try? FileManager.default.removeItem(at: root) }

        #expect(cache.apps(forSourceID: "never-stored") == nil)
    }

    @Test func corruptFileIsTreatedAsNothingCached() throws {
        let (cache, storage, root) = try Self.makeCache()
        defer { try? FileManager.default.removeItem(at: root) }
        cache.store([Self.app("Apollo")], forSourceID: "s")
        let file = try #require(FileManager.default.enumerator(at: storage.url(for: .cache), includingPropertiesForKeys: nil)?
            .compactMap { $0 as? URL }.first { $0.pathExtension == "json" })
        try Data("not json".utf8).write(to: file)

        #expect(cache.apps(forSourceID: "s") == nil)
    }

    @Test func idsWithUnsafeCharactersStayInsideTheCacheDirectory() throws {
        let (cache, storage, root) = try Self.makeCache()
        defer { try? FileManager.default.removeItem(at: root) }

        cache.store([Self.app("Apollo")], forSourceID: "../../etc/passwd")

        #expect(cache.apps(forSourceID: "../../etc/passwd")?.count == 1)
        let escaped = storage.rootURL.deletingLastPathComponent().appendingPathComponent("etc/passwd.json")
        #expect(!FileManager.default.fileExists(atPath: escaped.path))
    }

    @Test func removeDeletesOnlyThatSource() throws {
        let (cache, _, root) = try Self.makeCache()
        defer { try? FileManager.default.removeItem(at: root) }
        cache.store([Self.app("A")], forSourceID: "a")
        cache.store([Self.app("B")], forSourceID: "b")

        cache.remove(sourceID: "a")

        #expect(cache.apps(forSourceID: "a") == nil)
        #expect(cache.apps(forSourceID: "b") != nil)
    }
}
