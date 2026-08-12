import Foundation
import SideforgeCore

/// The real, on-device `CertificateVault`. Imported `.p12`/`.mobileprovision` files live under
/// `SideforgeStorage`'s `Vault/` directory; their non-secret metadata lives in two small JSON
/// index files there; p12 passwords live in `SecureCredentialStore` — never on disk in any form.
/// See `SigningCertificate`'s doc comment for why this doesn't persist a `SecIdentity`.
public actor KeychainCertificateVault: CertificateVault {
    public struct Failure: SideforgeError {
        public let userFacingMessage: String
        public let technicalDetail: String?
    }

    private let storage: SideforgeStorage
    private let credentialStore: SecureCredentialStore
    private let certificatesIndexURL: URL
    private let profilesIndexURL: URL

    public init(storage: SideforgeStorage, credentialStore: SecureCredentialStore) {
        self.storage = storage
        self.credentialStore = credentialStore
        self.certificatesIndexURL = storage.url(for: .vault).appendingPathComponent("certificates.json")
        self.profilesIndexURL = storage.url(for: .vault).appendingPathComponent("profiles.json")
    }

    public func importCertificate(p12Data: Data, password: String, displayName: String) async throws -> SigningCertificate {
        let metadata = try P12Importer.readCertificateMetadata(p12Data: p12Data, password: password)

        let id = UUID().uuidString
        let relativePath = "\(id).p12"
        try write(p12Data, to: storage.url(for: .vault).appendingPathComponent(relativePath), context: "certificate file")

        let passwordKey = "cert.\(id).password"
        try await credentialStore.store(password, forKey: passwordKey)

        let certificate = SigningCertificate(
            id: id,
            displayName: displayName,
            subjectSummary: metadata.subjectSummary,
            teamIdentifier: metadata.teamIdentifier,
            serialNumber: metadata.serialNumber,
            expirationDate: metadata.expirationDate,
            passwordCredentialKey: passwordKey,
            p12RelativePath: relativePath
        )

        var index = try readIndex(SigningCertificate.self, from: certificatesIndexURL)
        index.append(certificate)
        try writeIndex(index, to: certificatesIndexURL)
        return certificate
    }

    public func importProvisioningProfile(data: Data) async throws -> ProvisioningProfileInfo {
        let id = UUID().uuidString
        let profile = try ProvisioningProfileParser.parse(data: data, id: id)
        try write(data, to: storage.url(for: .vault).appendingPathComponent("\(id).mobileprovision"), context: "provisioning profile")

        var index = try readIndex(ProvisioningProfileInfo.self, from: profilesIndexURL)
        index.append(profile)
        try writeIndex(index, to: profilesIndexURL)
        return profile
    }

    public func certificates() async throws -> [SigningCertificate] {
        try readIndex(SigningCertificate.self, from: certificatesIndexURL)
    }

    public func provisioningProfiles() async throws -> [ProvisioningProfileInfo] {
        try readIndex(ProvisioningProfileInfo.self, from: profilesIndexURL)
    }

    public func removeCertificate(id: String) async throws {
        var index = try readIndex(SigningCertificate.self, from: certificatesIndexURL)
        guard let removed = index.first(where: { $0.id == id }) else { return }
        index.removeAll { $0.id == id }
        try writeIndex(index, to: certificatesIndexURL)
        try? FileManager.default.removeItem(at: storage.url(for: .vault).appendingPathComponent(removed.p12RelativePath))
        try? await credentialStore.delete(forKey: removed.passwordCredentialKey)
    }

    public func removeProvisioningProfile(id: String) async throws {
        var index = try readIndex(ProvisioningProfileInfo.self, from: profilesIndexURL)
        guard index.contains(where: { $0.id == id }) else { return }
        index.removeAll { $0.id == id }
        try writeIndex(index, to: profilesIndexURL)
        try? FileManager.default.removeItem(at: storage.url(for: .vault).appendingPathComponent("\(id).mobileprovision"))
    }

    // MARK: - Index persistence

    private func readIndex<T: Decodable>(_ type: T.Type, from url: URL) throws -> [T] {
        guard let data = try? Data(contentsOf: url) else { return [] }
        guard let decoded = try? JSONDecoder().decode([T].self, from: data) else {
            // A corrupt index shouldn't brick the vault — treat it as empty rather than
            // throwing, same posture as a missing file.
            Log.vault.error("Vault index at \(url.lastPathComponent, privacy: .public) is corrupt; treating as empty.")
            return []
        }
        return decoded
    }

    private func writeIndex<T: Encodable>(_ index: [T], to url: URL) throws {
        do {
            let data = try JSONEncoder().encode(index)
            try data.write(to: url, options: .atomic)
        } catch {
            throw Failure(userFacingMessage: "Couldn't save the vault.", technicalDetail: String(describing: error))
        }
    }

    private func write(_ data: Data, to url: URL, context: String) throws {
        do {
            try data.write(to: url, options: .atomic)
        } catch {
            throw Failure(userFacingMessage: "Couldn't save the \(context).", technicalDetail: String(describing: error))
        }
    }
}
