import Foundation
import SideforgeCore
import Testing

@testable import GuardKit

/// Builds a minimal, real (ZIPWriter-produced) fixture IPA on disk so `ArchiveInspector` /
/// `PlistInspector` / `StructuralInspector` can be exercised against an actual archive rather
/// than mocked-out internals. The executable's contents are dummy bytes — architecture
/// detection is covered separately in `MachOInspectorTests` with real Mach-O header bytes; these
/// tests are about structure and manifest parsing.
private enum Fixture {
    static func makeIPA(
        bundleIdentifier: String = "com.example.apollo",
        displayName: String = "Apollo",
        version: String = "1.18",
        appBundleNames: [String] = ["Apollo.app"],
        includePayloadDirectory: Bool = true
    ) throws -> URL {
        let fm = FileManager.default
        let workDir = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try fm.createDirectory(at: workDir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: workDir) }

        if includePayloadDirectory {
            for appName in appBundleNames {
                let appDir = workDir.appendingPathComponent("Payload/\(appName)", isDirectory: true)
                try fm.createDirectory(at: appDir, withIntermediateDirectories: true)

                let executableName = (appName as NSString).deletingPathExtension
                let plist: [String: Any] = [
                    "CFBundleIdentifier": bundleIdentifier,
                    "CFBundleDisplayName": displayName,
                    "CFBundleShortVersionString": version,
                    "CFBundleVersion": "42",
                    "CFBundleExecutable": executableName,
                    "MinimumOSVersion": "17.0",
                    "UIDeviceFamily": [1, 2],
                ]
                let plistData = try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
                try plistData.write(to: appDir.appendingPathComponent("Info.plist"))
                try Data("dummy-executable-bytes".utf8).write(to: appDir.appendingPathComponent(executableName))
            }
        }

        let zipURL = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".ipa")
        try ZIPWriter.write(directory: workDir, to: zipURL)
        return zipURL
    }
}

struct ArchiveInspectorTests {
    @Test func extractsSingleAppBundle() throws {
        let ipaURL = try Fixture.makeIPA()
        defer { try? FileManager.default.removeItem(at: ipaURL) }
        let destination = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: destination) }

        let result = try ArchiveInspector.extractApplicationBundle(fromIPAAt: ipaURL, to: destination)
        #expect(result.appBundleURL.lastPathComponent == "Apollo.app")
    }

    @Test func throwsWhenPayloadDirectoryMissing() throws {
        let ipaURL = try Fixture.makeIPA(includePayloadDirectory: false)
        defer { try? FileManager.default.removeItem(at: ipaURL) }
        let destination = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: destination) }

        #expect(throws: ArchiveInspector.Failure.self) {
            try ArchiveInspector.extractApplicationBundle(fromIPAAt: ipaURL, to: destination)
        }
    }

    @Test func throwsWhenMultipleAppBundlesPresent() throws {
        let ipaURL = try Fixture.makeIPA(appBundleNames: ["Apollo.app", "Extra.app"])
        defer { try? FileManager.default.removeItem(at: ipaURL) }
        let destination = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: destination) }

        #expect(throws: ArchiveInspector.Failure.self) {
            try ArchiveInspector.extractApplicationBundle(fromIPAAt: ipaURL, to: destination)
        }
    }
}

struct PlistInspectorTests {
    @Test func parsesManifestFields() throws {
        let ipaURL = try Fixture.makeIPA(bundleIdentifier: "com.example.apollo", displayName: "Apollo", version: "1.18")
        defer { try? FileManager.default.removeItem(at: ipaURL) }
        let destination = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: destination) }

        let extraction = try ArchiveInspector.extractApplicationBundle(fromIPAAt: ipaURL, to: destination)
        let manifest = try PlistInspector.parseManifest(appBundleURL: extraction.appBundleURL)

        #expect(manifest.bundleIdentifier == "com.example.apollo")
        #expect(manifest.displayName == "Apollo")
        #expect(manifest.version == "1.18")
        #expect(manifest.buildNumber == "42")
        #expect(manifest.executableName == "Apollo")
        #expect(manifest.deviceFamilies.contains(.iPhone))
        #expect(manifest.deviceFamilies.contains(.iPad))
    }
}

struct StructuralInspectorTests {
    @Test func producesManifestAndPositiveFindingsWithoutDeclaredHash() async throws {
        let ipaURL = try Fixture.makeIPA()
        defer { try? FileManager.default.removeItem(at: ipaURL) }
        let destination = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: destination) }

        let result = try await StructuralInspector.inspect(ipaAt: ipaURL, extractingTo: destination)

        #expect(result.manifest.bundleIdentifier == "com.example.apollo")
        #expect(!result.originalSHA256.isEmpty)
        #expect(result.findings.contains { $0.id == "structure.valid-ipa" })
        #expect(result.findings.contains { $0.id == "structure.rule-based-scan-no-rules-loaded" })
        #expect(!result.findings.contains { $0.id == "hash.source-verified" }) // no declared hash supplied
    }

    @Test func flagsIntegrityFailureWhenDeclaredHashMismatches() async throws {
        let ipaURL = try Fixture.makeIPA()
        defer { try? FileManager.default.removeItem(at: ipaURL) }
        let destination = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: destination) }

        let result = try await StructuralInspector.inspect(ipaAt: ipaURL, extractingTo: destination, declaredSHA256: "not-the-real-hash")

        let mismatch = try #require(result.findings.first { $0.id == "hash.source-mismatch" })
        #expect(mismatch.polarity == .negative)
        #expect(mismatch.scoreImpact == -100)
    }

    @Test func wiredRuleScannerProducesFindingAndAnnouncesRuleCount() async throws {
        let ipaURL = try Fixture.makeIPA()
        defer { try? FileManager.default.removeItem(at: ipaURL) }
        let destination = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: destination) }

        let rule = MalwareRule(
            id: "test.matches-fixture-executable",
            title: "Matches fixture executable bytes",
            severity: .medium,
            scoreImpact: -10,
            explanation: "test rule",
            patterns: [RulePattern(kind: .asciiString, value: "dummy-executable-bytes")],
            matchRequirement: .all
        )
        let scanner = RuleBasedMalwareRuleScanner(rules: [rule])

        let result = try await StructuralInspector.inspect(
            ipaAt: ipaURL,
            extractingTo: destination,
            ruleScanner: scanner,
            loadedRuleCount: 1
        )

        #expect(result.findings.contains { $0.id == "test.matches-fixture-executable" })
        #expect(result.findings.contains { $0.id == "structure.rule-based-scan-ran" })
        #expect(!result.findings.contains { $0.id == "structure.rule-based-scan-no-rules-loaded" })
    }
}

/// Exercises the Phase 3 deep-analysis path with a *real* `codesign`-signed executable inside a
/// real fixture IPA — proof this reads real Mach-O/entitlement data end to end, not just the
/// dummy bytes `Fixture.makeIPA` uses for its structural-only tests above.
struct StructuralInspectorDeepAnalysisTests {
    @Test func realCodesignedExecutableProducesMachOAndEntitlementFindings() async throws {
        let fm = FileManager.default
        let workDir = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try fm.createDirectory(at: workDir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: workDir) }

        let appDir = workDir.appendingPathComponent("Payload/RealApp.app", isDirectory: true)
        try fm.createDirectory(at: appDir, withIntermediateDirectories: true)

        let plist: [String: Any] = [
            "CFBundleIdentifier": "com.example.realapp",
            "CFBundleExecutable": "RealApp",
            "CFBundleShortVersionString": "1.0",
            "CFBundleVersion": "1",
        ]
        let plistData = try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
        try plistData.write(to: appDir.appendingPathComponent("Info.plist"))

        let signedExecutable = try CodesignFixture.makeExecutable(entitlements: [
            "get-task-allow": true,
            "application-identifier": "ABCDE12345.com.example.realapp",
        ])
        defer { try? fm.removeItem(at: signedExecutable) }
        try fm.copyItem(at: signedExecutable, to: appDir.appendingPathComponent("RealApp"))

        let ipaURL = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".ipa")
        try SideforgeCore.ZIPWriter.write(directory: workDir, to: ipaURL)
        defer { try? fm.removeItem(at: ipaURL) }

        let destination = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? fm.removeItem(at: destination) }

        let result = try await StructuralInspector.inspect(ipaAt: ipaURL, extractingTo: destination)

        #expect(!result.isIncomplete)
        #expect(result.entitlements?["get-task-allow"] == "true")
        #expect(result.entitlements?["application-identifier"] == "ABCDE12345.com.example.realapp")
        #expect(result.findings.contains { $0.id == "macho.code-signature-present" })
        #expect(result.findings.contains { $0.id == "entitlements.get-task-allow" })
        #expect(result.findings.contains { $0.id == "entitlements.notable" })
    }
}
