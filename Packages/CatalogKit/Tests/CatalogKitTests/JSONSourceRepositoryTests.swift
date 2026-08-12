import Foundation
import Testing

@testable import CatalogKit
@testable import SideforgeCore

struct JSONSourceRepositoryTests {
    private static func makeRepository() throws -> (repository: JSONSourceRepository, root: URL) {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let storage = try SideforgeStorage(rootURL: root)
        return (JSONSourceRepository(storage: storage), root)
    }

    private static func makeSource(id: String) -> CatalogSource {
        CatalogSource(id: id, name: "Source \(id)", kind: .altSource, feedURL: URL(string: "https://example.com/\(id).json"), trust: .community)
    }

    @Test func addListAndRemoveRoundTrip() async throws {
        let (repository, root) = try Self.makeRepository()
        defer { try? FileManager.default.removeItem(at: root) }

        try await repository.addSource(Self.makeSource(id: "a"))
        try await repository.addSource(Self.makeSource(id: "b"))

        let listed = try await repository.sources()
        #expect(Set(listed.map(\.id)) == ["a", "b"])

        try await repository.removeSource(id: "a")
        let afterRemove = try await repository.sources()
        #expect(afterRemove.map(\.id) == ["b"])
    }

    @Test func addingSameIDTwiceReplacesRatherThanDuplicates() async throws {
        let (repository, root) = try Self.makeRepository()
        defer { try? FileManager.default.removeItem(at: root) }

        try await repository.addSource(Self.makeSource(id: "a"))
        var updated = Self.makeSource(id: "a")
        updated.name = "Renamed"
        try await repository.addSource(updated)

        let listed = try await repository.sources()
        #expect(listed.count == 1)
        #expect(listed[0].name == "Renamed")
    }

    @Test func corruptIndexFileRecoversToEmptyListRatherThanThrowing() async throws {
        let (repository, root) = try Self.makeRepository()
        defer { try? FileManager.default.removeItem(at: root) }

        let indexURL = root.appendingPathComponent("Cache").appendingPathComponent("sources.json")
        try Data("not valid json".utf8).write(to: indexURL)

        let listed = try await repository.sources()
        #expect(listed.isEmpty)
    }

    @Test func missingIndexFileIsAnEmptyListNotAnError() async throws {
        let (repository, root) = try Self.makeRepository()
        defer { try? FileManager.default.removeItem(at: root) }

        let listed = try await repository.sources()
        #expect(listed.isEmpty)
    }
}
