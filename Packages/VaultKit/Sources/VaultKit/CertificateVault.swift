import Foundation

/// Sideforge Vault's public surface: import, list, and remove signing certificates and
/// provisioning profiles. `SigningKit.CertificateManager`/`ProvisioningManager` consume this
/// rather than touching `SecureCredentialStore`, `P12Importer`, or `ProvisioningProfileParser`
/// directly.
///
/// A concrete `KeychainCertificateVault` (wiring these together with real on-disk storage under
/// the `Sideforge/` directory described in ARCHITECTURE.md) lands in Phase 2, once there's a
/// real import flow to wire it into — the parsing logic it will call
/// (`ProvisioningProfileParser`, `P12Importer`) already exists and is tested.
public protocol CertificateVault: Sendable {
    func importCertificate(p12Data: Data, password: String, displayName: String) async throws -> SigningCertificate
    func importProvisioningProfile(data: Data) async throws -> ProvisioningProfileInfo
    func certificates() async throws -> [SigningCertificate]
    func provisioningProfiles() async throws -> [ProvisioningProfileInfo]
    func removeCertificate(id: String) async throws
    func removeProvisioningProfile(id: String) async throws
}
