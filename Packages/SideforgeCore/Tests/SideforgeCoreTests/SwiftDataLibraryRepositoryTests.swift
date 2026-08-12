import Foundation
import SwiftData
import Testing

@testable import SideforgeCore

@MainActor
struct SwiftDataLibraryRepositoryTests {
    private static func makeRepository() throws -> SwiftDataLibraryRepository {
        let configuration = ModelConfiguration(isStoredInMemoryOnly: true)
        let container = try ModelContainer(for: LibraryEntry.self, configurations: configuration)
        return SwiftDataLibraryRepository(modelContext: ModelContext(container))
    }

    @Test func insertThenFetchAllReturnsEntry() throws {
        let repository = try Self.makeRepository()
        try repository.insert(LibraryEntry(id: "com.example.apollo", name: "Apollo", bundleIdentifier: "com.example.apollo"))

        let all = try repository.fetchAll()
        #expect(all.map(\.id) == ["com.example.apollo"])
    }

    @Test func fetchByBundleIdentifierFindsMatch() throws {
        let repository = try Self.makeRepository()
        try repository.insert(LibraryEntry(id: "a", name: "A", bundleIdentifier: "com.example.a"))
        try repository.insert(LibraryEntry(id: "b", name: "B", bundleIdentifier: "com.example.b"))

        let found = try repository.fetch(bundleIdentifier: "com.example.b")
        #expect(found?.id == "b")
    }

    @Test func fetchByBundleIdentifierReturnsNilWhenMissing() throws {
        let repository = try Self.makeRepository()
        let found = try repository.fetch(bundleIdentifier: "does.not.exist")
        #expect(found == nil)
    }

    @Test func deleteRemovesEntry() throws {
        let repository = try Self.makeRepository()
        let entry = LibraryEntry(id: "a", name: "A", bundleIdentifier: "com.example.a")
        try repository.insert(entry)
        try repository.delete(entry)

        let all = try repository.fetchAll()
        #expect(all.isEmpty)
    }

    @Test func fetchAllSortsByMostRecentlyAddedFirst() throws {
        let repository = try Self.makeRepository()
        let older = LibraryEntry(
            id: "older", name: "Older", bundleIdentifier: "com.example.older",
            addedAt: Date(timeIntervalSinceNow: -3600)
        )
        let newer = LibraryEntry(id: "newer", name: "Newer", bundleIdentifier: "com.example.newer", addedAt: Date())
        try repository.insert(older)
        try repository.insert(newer)

        let all = try repository.fetchAll()
        #expect(all.map(\.id) == ["newer", "older"])
    }
}
