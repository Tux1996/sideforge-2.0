import Foundation

/// Boundary between business logic and SwiftData. Code that needs Library data depends on
/// this protocol, not on `ModelContext` directly, so it can be unit-tested against a fake.
/// `SideforgeApp`'s composition root supplies the real SwiftData-backed implementation.
@MainActor
public protocol LibraryRepository {
    func fetchAll() throws -> [LibraryEntry]
    func fetch(bundleIdentifier: String) throws -> LibraryEntry?
    func insert(_ entry: LibraryEntry) throws
    func delete(_ entry: LibraryEntry) throws
}
