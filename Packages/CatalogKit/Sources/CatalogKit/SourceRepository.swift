import Foundation
import SideforgeCore

/// Persists the list of `CatalogSource`s the user has added. Separate from `CatalogRegistry`,
/// which only knows how to *fetch* a source once it exists — this is what makes a source
/// survive a relaunch in the first place.
public protocol SourceRepository: Sendable {
    func sources() async throws -> [CatalogSource]
    func addSource(_ source: CatalogSource) async throws
    func removeSource(id: String) async throws
}

public struct SourceRepositoryError: SideforgeError {
    public let userFacingMessage: String
    public let technicalDetail: String?
}

/// The real, on-device `SourceRepository`. Stored as `Cache/sources.json` via
/// `SideforgeStorage` — re-fetchable, non-secret data belongs in `Cache/`, not `Vault/` (that's
/// reserved for signing-credential-adjacent metadata). Same index-read/write shape as
/// `VaultKit/KeychainCertificateVault.swift`: a corrupt index becomes an empty list rather than
/// crashing or throwing.
public actor JSONSourceRepository: SourceRepository {
    private let indexURL: URL

    public init(storage: SideforgeStorage) {
        self.indexURL = storage.url(for: .cache).appendingPathComponent("sources.json")
    }

    public func sources() async throws -> [CatalogSource] {
        readIndex()
    }

    public func addSource(_ source: CatalogSource) async throws {
        var index = readIndex()
        index.removeAll { $0.id == source.id }
        index.append(source)
        try writeIndex(index)
    }

    public func removeSource(id: String) async throws {
        var index = readIndex()
        index.removeAll { $0.id == id }
        try writeIndex(index)
    }

    private func readIndex() -> [CatalogSource] {
        guard let data = try? Data(contentsOf: indexURL) else { return [] }
        guard let decoded = try? JSONDecoder().decode([CatalogSource].self, from: data) else {
            Log.catalog.error("Source index at \(self.indexURL.lastPathComponent, privacy: .public) is corrupt; treating as empty.")
            return []
        }
        return decoded
    }

    private func writeIndex(_ index: [CatalogSource]) throws {
        do {
            let data = try JSONEncoder().encode(index)
            try data.write(to: indexURL, options: .atomic)
        } catch {
            throw SourceRepositoryError(userFacingMessage: "Couldn't save your sources.", technicalDetail: String(describing: error))
        }
    }
}
