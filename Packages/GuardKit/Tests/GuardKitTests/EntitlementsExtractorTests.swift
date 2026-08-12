import Foundation
import Testing

@testable import GuardKit

struct EntitlementsExtractorTests {
    @Test func extractsRealEntitlementsFromCodesignedBinary() throws {
        let entitlements: [String: Any] = [
            "com.apple.security.get-task-allow": true,
            "application-identifier": "ABCDE12345.com.example.test",
        ]
        let url = try CodesignFixture.makeExecutable(entitlements: entitlements)
        defer { try? FileManager.default.removeItem(at: url) }

        let extracted = try #require(EntitlementsExtractor.extractEntitlements(fromExecutableAt: url))
        #expect(extracted["com.apple.security.get-task-allow"] == "true")
        #expect(extracted["application-identifier"] == "ABCDE12345.com.example.test")
    }

    @Test func returnsNilWhenNoEntitlementsEmbedded() throws {
        // Ad-hoc `codesign -s -` without `--entitlements` embeds a code signature but no
        // entitlements blob — a common, unremarkable case, not an error.
        let url = try CodesignFixture.makeExecutable(entitlements: nil)
        defer { try? FileManager.default.removeItem(at: url) }

        #expect(EntitlementsExtractor.extractEntitlements(fromExecutableAt: url) == nil)
    }

    @Test func returnsNilForNonMachOFile() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try Data([0x00, 0x01, 0x02, 0x03]).write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }

        #expect(EntitlementsExtractor.extractEntitlements(fromExecutableAt: url) == nil)
    }
}
