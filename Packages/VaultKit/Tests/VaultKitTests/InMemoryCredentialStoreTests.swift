import Foundation
import Testing

@testable import VaultKit

struct InMemoryCredentialStoreTests {
    @Test func storeThenRetrieveRoundTrips() async throws {
        let store = InMemoryCredentialStore()
        try await store.store("hunter2", forKey: "cert.password")

        let retrieved = try await store.retrieveString(forKey: "cert.password")
        #expect(retrieved == "hunter2")
    }

    @Test func retrieveMissingKeyReturnsNil() async throws {
        let store = InMemoryCredentialStore()
        let retrieved = try await store.retrieve(forKey: "does-not-exist")
        #expect(retrieved == nil)
    }

    @Test func deleteRemovesValue() async throws {
        let store = InMemoryCredentialStore()
        try await store.store("secret", forKey: "key")
        try await store.delete(forKey: "key")

        let retrieved = try await store.retrieve(forKey: "key")
        #expect(retrieved == nil)
    }
}
