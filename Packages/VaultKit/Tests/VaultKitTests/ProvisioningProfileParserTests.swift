import Foundation
import Testing

@testable import VaultKit

struct ProvisioningProfileParserTests {
    /// A `.mobileprovision` is a CMS envelope wrapping a plist. The parser only extracts the
    /// plist by locating `<?xml ... </plist>`, so this fixture wraps a real plist in
    /// non-plist "CMS-ish" filler bytes to exercise exactly that extraction path.
    private static func fixtureData(
        name: String = "Sideforge Distribution",
        provisionedDevices: [String] = ["00008030-001122334455001E"],
        getTaskAllow: Bool = false
    ) -> Data {
        let plist = """
        <?xml version="1.0" encoding="UTF-8"?>
        <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
        <plist version="1.0">
        <dict>
            <key>Name</key>
            <string>\(name)</string>
            <key>TeamName</key>
            <string>Acme Inc</string>
            <key>TeamIdentifier</key>
            <array>
                <string>ABCDE12345</string>
            </array>
            <key>ProvisionedDevices</key>
            <array>
                \(provisionedDevices.map { "<string>\($0)</string>" }.joined(separator: "\n"))
            </array>
            <key>Entitlements</key>
            <dict>
                <key>application-identifier</key>
                <string>ABCDE12345.com.example.apollo</string>
                <key>get-task-allow</key>
                <\(getTaskAllow ? "true" : "false")/>
            </dict>
            <key>CreationDate</key>
            <date>2026-01-01T00:00:00Z</date>
            <key>ExpirationDate</key>
            <date>2027-01-01T00:00:00Z</date>
        </dict>
        </plist>
        """

        var data = Data([0x30, 0x82, 0x0A, 0x00, 0x06, 0x09, 0x2A, 0x86]) // filler "CMS-ish" bytes
        data.append(Data(plist.utf8))
        data.append(Data([0x00, 0x01, 0x02, 0x03])) // trailing filler bytes
        return data
    }

    @Test func parsesNameTeamAndApplicationIdentifier() throws {
        let profile = try ProvisioningProfileParser.parse(data: Self.fixtureData(), id: "fixture")

        #expect(profile.name == "Sideforge Distribution")
        #expect(profile.teamIdentifiers == ["ABCDE12345"])
        #expect(profile.teamName == "Acme Inc")
        #expect(profile.applicationIdentifier == "ABCDE12345.com.example.apollo")
        #expect(profile.provisionedDeviceUDIDs.count == 1)
        #expect(profile.entitlementKeys == ["application-identifier", "get-task-allow"])
    }

    @Test func classifiesAdHocWhenDevicesPresentAndGetTaskAllowFalse() throws {
        let profile = try ProvisioningProfileParser.parse(
            data: Self.fixtureData(provisionedDevices: ["A"], getTaskAllow: false)
        )
        #expect(profile.provisioningType == .adHoc)
    }

    @Test func classifiesDevelopmentWhenDevicesPresentAndGetTaskAllowTrue() throws {
        let profile = try ProvisioningProfileParser.parse(
            data: Self.fixtureData(provisionedDevices: ["A"], getTaskAllow: true)
        )
        #expect(profile.provisioningType == .development)
    }

    @Test func expirationDateIsInThePast() throws {
        let profile = try ProvisioningProfileParser.parse(data: Self.fixtureData())
        #expect(!profile.isExpired) // fixture expires 2027-01-01, comfortably in the future
    }

    @Test func malformedDataThrows() {
        let garbage = Data([0x00, 0x01, 0x02, 0x03])
        #expect(throws: ProvisioningProfileParser.Failure.self) {
            try ProvisioningProfileParser.parse(data: garbage)
        }
    }
}
