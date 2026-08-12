import Foundation
import VaultKit

/// A `CertificateVault` fake so `CertificateManager`/`ProvisioningManager` policy logic can be
/// tested without touching the Keychain or a real `.p12`/`.mobileprovision` file.
final class FakeCertificateVault: CertificateVault, @unchecked Sendable {
    var storedCertificates: [SigningCertificate]
    var storedProfiles: [ProvisioningProfileInfo]

    init(certificates: [SigningCertificate] = [], profiles: [ProvisioningProfileInfo] = []) {
        self.storedCertificates = certificates
        self.storedProfiles = profiles
    }

    func importCertificate(p12Data: Data, password: String, displayName: String) async throws -> SigningCertificate {
        fatalError("not used in these tests")
    }

    func importProvisioningProfile(data: Data) async throws -> ProvisioningProfileInfo {
        fatalError("not used in these tests")
    }

    func certificates() async throws -> [SigningCertificate] {
        storedCertificates
    }

    func provisioningProfiles() async throws -> [ProvisioningProfileInfo] {
        storedProfiles
    }

    func removeCertificate(id: String) async throws {
        storedCertificates.removeAll { $0.id == id }
    }

    func removeProvisioningProfile(id: String) async throws {
        storedProfiles.removeAll { $0.id == id }
    }
}

extension SigningCertificate {
    static func fixture(
        id: String = UUID().uuidString,
        displayName: String = "Sideforge Distribution",
        expirationDate: Date? = .distantFuture
    ) -> SigningCertificate {
        SigningCertificate(
            id: id,
            displayName: displayName,
            subjectSummary: "Apple Distribution: Acme Inc (ABCDE12345)",
            teamIdentifier: "ABCDE12345",
            serialNumber: "01",
            expirationDate: expirationDate,
            passwordCredentialKey: "cert.\(id).password",
            p12RelativePath: "Signed/\(id).p12"
        )
    }
}

extension ProvisioningProfileInfo {
    static func fixture(
        id: String = UUID().uuidString,
        applicationIdentifier: String?,
        teamIdentifiers: [String] = ["ABCDE12345"],
        expirationDate: Date? = .distantFuture
    ) -> ProvisioningProfileInfo {
        ProvisioningProfileInfo(
            id: id,
            name: "Sideforge Distribution Profile",
            teamIdentifiers: teamIdentifiers,
            teamName: "Acme Inc",
            applicationIdentifier: applicationIdentifier,
            creationDate: .distantPast,
            expirationDate: expirationDate,
            provisionedDeviceUDIDs: [],
            entitlementKeys: ["application-identifier"],
            isXcodeManaged: false,
            provisioningType: .appStore
        )
    }
}
