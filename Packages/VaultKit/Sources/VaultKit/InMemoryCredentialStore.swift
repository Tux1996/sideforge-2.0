import Foundation

/// Actor-isolated in-memory `SecureCredentialStore` for tests and SwiftUI previews. The
/// composition root in `SideforgeApp` never uses this — production code always goes through
/// `KeychainCredentialStore`.
public actor InMemoryCredentialStore: SecureCredentialStore {
    private var storage: [String: Data] = [:]

    public init() {}

    public func store(_ data: Data, forKey key: String) throws {
        storage[key] = data
    }

    public func retrieve(forKey key: String) throws -> Data? {
        storage[key]
    }

    public func delete(forKey key: String) throws {
        storage[key] = nil
    }
}
