import Foundation
import Testing

@testable import SigningKit

struct EntitlementManagerTests {
    private let manager = DefaultEntitlementManager()

    @Test func prepareEntitlementsStripsApsEnvironment() {
        let original = [
            "application-identifier": "TEAM1.com.example.apollo",
            "aps-environment": "production",
            "keychain-access-groups": "TEAM1.*",
        ]
        let prepared = manager.prepareEntitlements(original: original, configuration: SigningConfiguration())

        #expect(prepared["aps-environment"] == nil)
        #expect(prepared["application-identifier"] == "TEAM1.com.example.apollo")
        #expect(prepared["keychain-access-groups"] == "TEAM1.*")
    }

    @Test func diffExplainsStrippedEntitlement() throws {
        let original = ["aps-environment": "production"]
        let signed: [String: String] = [:]
        let diff = manager.diff(original: original, signed: signed)

        let entry = try #require(diff.entries.first { $0.key == "aps-environment" })
        #expect(entry.changeKind == .removed)
        #expect(entry.explanation != nil)
    }
}
