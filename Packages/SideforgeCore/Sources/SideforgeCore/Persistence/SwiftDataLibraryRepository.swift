import Foundation
import SwiftData

/// The real, on-device `LibraryRepository` — a thin wrapper around a SwiftData `ModelContext`.
/// `SideforgeApp`'s composition root constructs the `ModelContainer`/`ModelContext`; nothing
/// else in Sideforge touches SwiftData directly (see `LibraryRepository`'s doc comment).
@MainActor
public final class SwiftDataLibraryRepository: LibraryRepository {
    private let modelContext: ModelContext

    public init(modelContext: ModelContext) {
        self.modelContext = modelContext
    }

    public func fetchAll() throws -> [LibraryEntry] {
        try modelContext.fetch(FetchDescriptor<LibraryEntry>(sortBy: [SortDescriptor(\.addedAt, order: .reverse)]))
    }

    public func fetch(bundleIdentifier: String) throws -> LibraryEntry? {
        var descriptor = FetchDescriptor<LibraryEntry>(
            predicate: #Predicate { $0.bundleIdentifier == bundleIdentifier }
        )
        descriptor.fetchLimit = 1
        return try modelContext.fetch(descriptor).first
    }

    public func insert(_ entry: LibraryEntry) throws {
        modelContext.insert(entry)
        try modelContext.save()
    }

    public func delete(_ entry: LibraryEntry) throws {
        modelContext.delete(entry)
        try modelContext.save()
    }
}
