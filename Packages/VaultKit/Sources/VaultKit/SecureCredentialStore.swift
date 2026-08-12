import Foundation
import SideforgeCore

/// Where P12 passwords and other signing secrets live. Never `UserDefaults`, never SwiftData,
/// never a plain JSON file, never a log line — see SECURITY.md. Requirements are `async` so
/// both a synchronous Keychain-backed implementation and an actor-isolated in-memory fake can
/// conform.
public protocol SecureCredentialStore: Sendable {
    func store(_ data: Data, forKey key: String) async throws
    func retrieve(forKey key: String) async throws -> Data?
    func delete(forKey key: String) async throws
}

extension SecureCredentialStore {
    public func store(_ string: String, forKey key: String) async throws {
        try await store(Data(string.utf8), forKey: key)
    }

    public func retrieveString(forKey key: String) async throws -> String? {
        guard let data = try await retrieve(forKey: key) else { return nil }
        return String(data: data, encoding: .utf8)
    }
}
