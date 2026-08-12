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
    @Test func producesManifestAndPositiveFindingsWithoutDeclaredHash() throws {
        let ipaURL = try Fixture.makeIPA()
        defer { try? FileManager.default.removeItem(at: ipaURL) }
        let destination = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: destination) }

        let result = try StructuralInspector.inspect(ipaAt: ipaURL, extractingTo: destination)

        #expect(result.manifest.bundleIdentifier == "com.example.apollo")
        #expect(!result.originalSHA256.isEmpty)
        #expect(result.findings.contains { $0.id == "structure.valid-ipa" })
        #expect(result.findings.contains { $0.id == "structure.partial-scan" })
        #expect(!result.findings.contains { $0.id == "hash.source-verified" }) // no declared hash supplied
    }

    @Test func flagsIntegrityFailureWhenDeclaredHashMismatches() throws {
        let ipaURL = try Fixture.makeIPA()
        defer { try? FileManager.default.removeItem(at: ipaURL) }
        let destination = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: destination) }

        let result = try StructuralInspector.inspect(ipaAt: ipaURL, extractingTo: destination, declaredSHA256: "not-the-real-hash")

        let mismatch = try #require(result.findings.first { $0.id == "hash.source-mismatch" })
        #expect(mismatch.polarity == .negative)
        #expect(mismatch.scoreImpact == -100)
    }
}
