import Foundation
import Testing
import VaultKit

@testable import SigningKit

struct CertificateManagerTests {
    @Test func prefersNewestNonExpiredCertificate() async throws {
        let older = SigningCertificate.fixture(id: "older", expirationDate: Date(timeIntervalSinceNow: 3600))
        let newer = SigningCertificate.fixture(id: "newer", expirationDate: Date(timeIntervalSinceNow: 7200))
        let expired = SigningCertificate.fixture(id: "expired", expirationDate: Date(timeIntervalSinceNow: -3600))
        let vault = FakeCertificateVault(certificates: [older, newer, expired])
        let manager = DefaultCertificateManager(vault: vault)

        let result = try await manager.defaultCertificate()
        #expect(result?.id == "newer")
    }

    @Test func fallsBackToExpiredCertificateWhenNoneValid() async throws {
        let expired = SigningCertificate.fixture(id: "expired", expirationDate: Date(timeIntervalSinceNow: -3600))
        let vault = FakeCertificateVault(certificates: [expired])
        let manager = DefaultCertificateManager(vault: vault)

        let result = try await manager.defaultCertificate()
        #expect(result?.id == "expired")
    }

    @Test func noCertificatesReturnsNil() async throws {
        let manager = DefaultCertificateManager(vault: FakeCertificateVault())
        let result = try await manager.defaultCertificate()
        #expect(result == nil)
    }
}

struct ProvisioningManagerTests {
    @Test func prefersExactApplicationIdentifierMatch() async throws {
        let exact = ProvisioningProfileInfo.fixture(id: "exact", applicationIdentifier: "ABCDE12345.com.example.apollo")
        let wildcard = ProvisioningProfileInfo.fixture(id: "wildcard", applicationIdentifier: "ABCDE12345.*")
        let vault = FakeCertificateVault(profiles: [wildcard, exact])
        let manager = DefaultProvisioningManager(vault: vault)

        let result = try await manager.defaultProfile(forBundleIdentifier: "com.example.apollo", teamIdentifier: "ABCDE12345")
        #expect(result?.id == "exact")
    }

    @Test func fallsBackToWildcardMatch() async throws {
        let wildcard = ProvisioningProfileInfo.fixture(id: "wildcard", applicationIdentifier: "ABCDE12345.*")
        let unrelated = ProvisioningProfileInfo.fixture(id: "unrelated", applicationIdentifier: "ABCDE12345.com.other.app")
        let vault = FakeCertificateVault(profiles: [unrelated, wildcard])
        let manager = DefaultProvisioningManager(vault: vault)

        let result = try await manager.defaultProfile(forBundleIdentifier: "com.example.apollo", teamIdentifier: "ABCDE12345")
        #expect(result?.id == "wildcard")
    }

    @Test func excludesExpiredAndOtherTeamProfiles() async throws {
        let expired = ProvisioningProfileInfo.fixture(id: "expired", applicationIdentifier: "ABCDE12345.*", expirationDate: Date(timeIntervalSinceNow: -1))
        let otherTeam = ProvisioningProfileInfo.fixture(id: "other-team", applicationIdentifier: "ZZZZZ99999.*", teamIdentifiers: ["ZZZZZ99999"])
        let valid = ProvisioningProfileInfo.fixture(id: "valid", applicationIdentifier: "ABCDE12345.*")
        let vault = FakeCertificateVault(profiles: [expired, otherTeam, valid])
        let manager = DefaultProvisioningManager(vault: vault)

        let result = try await manager.defaultProfile(forBundleIdentifier: "com.example.apollo", teamIdentifier: "ABCDE12345")
        #expect(result?.id == "valid")
    }
}
