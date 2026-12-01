import Foundation
import Testing
import VaultKit

@testable import SideforgeUI

struct SetupStatusTests {
    private func certificate(expiresInDays days: Double?) -> SigningCertificate {
        SigningCertificate(
            id: UUID().uuidString,
            displayName: "Cert",
            subjectSummary: "Apple Development: Test",
            teamIdentifier: nil,
            serialNumber: nil,
            expirationDate: days.map { Date.now.addingTimeInterval($0 * 86_400) },
            passwordCredentialKey: "k",
            p12RelativePath: "p.p12"
        )
    }

    private func profile(expiresInDays days: Double?) -> ProvisioningProfileInfo {
        ProvisioningProfileInfo(
            id: UUID().uuidString,
            name: "Profile",
            teamIdentifiers: [],
            teamName: nil,
            applicationIdentifier: nil,
            creationDate: nil,
            expirationDate: days.map { Date.now.addingTimeInterval($0 * 86_400) },
            provisionedDeviceUDIDs: [],
            entitlementKeys: [],
            isXcodeManaged: false,
            provisioningType: .development
        )
    }

    @Test func emptyInputsReportNothingReady() {
        let status = SetupStatus.make(certificates: [], profiles: [], relayURL: nil, hasRelaySecret: false)
        #expect(!status.canSign)
        #expect(!status.canInstall)
        #expect(!status.isComplete)
    }

    @Test func expiredCertificatesAndProfilesDoNotCount() {
        let status = SetupStatus.make(
            certificates: [certificate(expiresInDays: -3)],
            profiles: [profile(expiresInDays: -1)],
            relayURL: nil,
            hasRelaySecret: false
        )
        #expect(status.validCertificateCount == 0)
        #expect(status.validProfileCount == 0)
        #expect(!status.canSign)
    }

    @Test func signingNeedsBothACertificateAndAProfile() {
        let onlyCertificate = SetupStatus.make(certificates: [certificate(expiresInDays: 30)], profiles: [], relayURL: nil, hasRelaySecret: false)
        #expect(!onlyCertificate.canSign)
        let both = SetupStatus.make(certificates: [certificate(expiresInDays: 30)], profiles: [profile(expiresInDays: 30)], relayURL: nil, hasRelaySecret: false)
        #expect(both.canSign)
    }

    @Test func installNeedsBothTheRelayURLAndItsSecret() {
        let url = URL(string: "https://relay.example")
        #expect(!SetupStatus.make(certificates: [], profiles: [], relayURL: url, hasRelaySecret: false).canInstall)
        #expect(!SetupStatus.make(certificates: [], profiles: [], relayURL: nil, hasRelaySecret: true).canInstall)
        #expect(SetupStatus.make(certificates: [], profiles: [], relayURL: url, hasRelaySecret: true).canInstall)
    }

    @Test func completeOnlyWhenSigningAndInstallAreBothReady() {
        let status = SetupStatus.make(
            certificates: [certificate(expiresInDays: 30)],
            profiles: [profile(expiresInDays: 30)],
            relayURL: URL(string: "https://relay.example"),
            hasRelaySecret: true
        )
        #expect(status.isComplete)
    }
}
