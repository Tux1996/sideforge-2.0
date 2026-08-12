import Foundation
import Testing

@testable import GuardKit

struct EntitlementDiffTests {
    @Test func detectsAddedRemovedChangedAndUnchanged() {
        let original = [
            "application-identifier": "TEAM1.com.example.apollo",
            "keychain-access-groups": "TEAM1.*",
            "aps-environment": "production",
        ]
        let signed = [
            "application-identifier": "TEAM2.com.example.apollo",
            "keychain-access-groups": "TEAM1.*",
            "com.apple.developer.team-identifier": "TEAM2",
        ]

        let diff = EntitlementDiff.compute(
            original: original,
            signed: signed,
            explanations: ["aps-environment": "Removed — Sideforge doesn't have your push credentials."]
        )

        let byKey = Dictionary(uniqueKeysWithValues: diff.entries.map { ($0.key, $0) })

        #expect(byKey["application-identifier"]?.changeKind == .changed)
        #expect(byKey["keychain-access-groups"]?.changeKind == .unchanged)
        #expect(byKey["aps-environment"]?.changeKind == .removed)
        #expect(byKey["aps-environment"]?.explanation == "Removed — Sideforge doesn't have your push credentials.")
        #expect(byKey["com.apple.developer.team-identifier"]?.changeKind == .added)
    }

    @Test func emptyInputsProduceEmptyDiff() {
        let diff = EntitlementDiff.compute(original: [:], signed: [:])
        #expect(diff.entries.isEmpty)
    }
}
