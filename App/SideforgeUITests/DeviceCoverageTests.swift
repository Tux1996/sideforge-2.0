import Foundation
import Testing
import VaultKit

@testable import SideforgeUI

struct DeviceCoverageTests {
    private func profile(_ name: String, udids: [String], expiresInDays days: Double = 30) -> ProvisioningProfileInfo {
        ProvisioningProfileInfo(
            id: name,
            name: name,
            teamIdentifiers: [],
            teamName: nil,
            applicationIdentifier: nil,
            creationDate: nil,
            expirationDate: Date.now.addingTimeInterval(days * 86_400),
            provisionedDeviceUDIDs: udids,
            entitlementKeys: [],
            isXcodeManaged: false,
            provisioningType: .development
        )
    }

    private let phoneA = "00008140-000578A02143401C"
    private let phoneB = "00008150-0009310622E2401C"

    @Test func canonicalUDIDAcceptsBothWrittenFormsAndRejectsGarbage() {
        #expect(DeviceCoverage.canonicalUDID(from: "00008140-000578A02143401C") == phoneA)
        #expect(DeviceCoverage.canonicalUDID(from: " 00008140000578a02143401c\n") == phoneA)
        #expect(DeviceCoverage.canonicalUDID(from: "0000814-000578A02143401C") == nil) // 23 digits
        #expect(DeviceCoverage.canonicalUDID(from: "zz008140-000578A02143401C") == nil)
        #expect(DeviceCoverage.canonicalUDID(from: "") == nil)
        let old = String(repeating: "ab", count: 20)
        #expect(DeviceCoverage.canonicalUDID(from: old) == old.uppercased())
    }

    @Test func devicesAreDeduplicatedAcrossProfilesAndMatchedCaseInsensitively() {
        let devices = DeviceCoverage.devices(in: [
            profile("One", udids: [phoneA, phoneB]),
            profile("Two", udids: [phoneA.lowercased()]),
        ])

        #expect(devices.count == 2)
        #expect(devices.first?.profiles.map(\.name) == ["One", "Two"]) // widest coverage first
        #expect(devices.last?.profiles.map(\.name) == ["One"])
    }

    @Test func expiredProfilesDontCountTowardRanking() {
        let devices = DeviceCoverage.devices(in: [
            profile("Old", udids: [phoneA, phoneB], expiresInDays: -3),
            profile("New", udids: [phoneB]),
        ])
        #expect(devices.first?.udid == phoneB)
    }

    @Test func verdictCoversTheFourCases() {
        let valid = profile("Valid", udids: [phoneA])
        let expired = profile("Expired", udids: [phoneB], expiresInDays: -1)

        #expect(DeviceCoverage.verdict(forUDID: phoneA, in: []) == .noProfiles)
        #expect(DeviceCoverage.verdict(forUDID: phoneA, in: [valid, expired]) == .covered(profiles: [valid]))
        #expect(DeviceCoverage.verdict(forUDID: phoneB, in: [valid, expired]) == .onlyExpired(profiles: [expired]))
        #expect(DeviceCoverage.verdict(forUDID: "00009999-0000000000000000", in: [valid, expired]) == .notCovered)
    }

    @Test func profileWithNoDeviceListIsNotDeviceBound() {
        #expect(DeviceCoverage.profile(profile("Enterprise", udids: []), coversUDID: phoneA) == nil)
        #expect(DeviceCoverage.profile(profile("Dev", udids: [phoneB]), coversUDID: phoneA) == false)
        #expect(DeviceCoverage.profile(profile("Dev", udids: [phoneA]), coversUDID: phoneA.lowercased()) == true)
    }
}
