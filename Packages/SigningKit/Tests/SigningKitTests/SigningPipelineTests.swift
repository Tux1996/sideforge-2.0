import Foundation
import SideforgeCore
import Testing

@testable import SigningKit

/// The closest thing to a real proof of the "first working milestone" (spec item 46) achievable
/// without a real Apple Developer certificate: ad-hoc signing needs no certificate at all, so
/// this exercises the *entire* pipeline — extract, sign, verify, repackage, hash — against a
/// real, `clang`-compiled Mach-O executable and the real vendored Zsign engine. Real
/// certificate-based signing can only be manually verified by a user with their own certificate;
/// this is what can be proven by an automated test.
struct SigningPipelineTests {
    /// Compiles a trivial native executable and wraps it in a minimal `.app`/`Payload` structure,
    /// zipped into a fake `.ipa` via the same `ZIPWriter` the pipeline itself repackages with.
    /// `originalEntitlements`, when supplied, is embedded into the *original* executable via
    /// `codesign` (independent of the vendored Zsign engine) so a real before/after entitlement
    /// diff can be exercised.
    private static func makeFixtureIPA(originalEntitlements: [String: Any]? = nil) throws -> URL {
        let fm = FileManager.default
        let workDir = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? fm.removeItem(at: workDir) }
        let appDir = workDir.appendingPathComponent("Payload/TestApp.app", isDirectory: true)
        try fm.createDirectory(at: appDir, withIntermediateDirectories: true)

        let sourceURL = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".c")
        try Data("int main(void) { return 0; }\n".utf8).write(to: sourceURL)
        defer { try? fm.removeItem(at: sourceURL) }

        let executableURL = appDir.appendingPathComponent("TestApp")
        let clang = Process()
        clang.executableURL = URL(filePath: "/usr/bin/clang")
        clang.arguments = ["-arch", "arm64", "-o", executableURL.path, sourceURL.path]
        try clang.run()
        clang.waitUntilExit()
        try #require(clang.terminationStatus == 0)

        if let originalEntitlements {
            let entitlementsData = try PropertyListSerialization.data(fromPropertyList: originalEntitlements, format: .xml, options: 0)
            let entitlementsURL = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".entitlements")
            try entitlementsData.write(to: entitlementsURL)
            defer { try? fm.removeItem(at: entitlementsURL) }

            let codesign = Process()
            codesign.executableURL = URL(filePath: "/usr/bin/codesign")
            codesign.arguments = ["-s", "-", "-f", "--entitlements", entitlementsURL.path, executableURL.path]
            codesign.standardOutput = Pipe()
            codesign.standardError = Pipe()
            try codesign.run()
            codesign.waitUntilExit()
            try #require(codesign.terminationStatus == 0)
        }

        let plist: [String: Any] = [
            "CFBundleIdentifier": "com.sideforge.test.testapp",
            "CFBundleExecutable": "TestApp",
            "CFBundleShortVersionString": "1.0",
            "CFBundleVersion": "1",
        ]
        let plistData = try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
        try plistData.write(to: appDir.appendingPathComponent("Info.plist"))

        let ipaURL = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".ipa")
        try ZIPWriter.write(directory: workDir, to: ipaURL)
        return ipaURL
    }

    @Test func adHocSigningSucceedsEndToEnd() async throws {
        let ipaURL = try Self.makeFixtureIPA()
        defer { try? FileManager.default.removeItem(at: ipaURL) }

        let storageRoot = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: storageRoot) }
        let storage = try SideforgeStorage(rootURL: storageRoot)

        let activityStore = await ActivityStore()
        let pipeline = SigningPipeline(signingEngine: ZsignSigningEngine(), storage: storage, activityStore: activityStore)

        let output = try await pipeline.sign(
            originalIPAAt: ipaURL,
            outputName: "TestApp",
            configuration: SigningConfiguration(isAdHoc: true)
        )

        #expect(output.verification.isValid)
        #expect(!output.signedSHA256.isEmpty)
        #expect(FileManager.default.fileExists(atPath: output.signedIPAURL.path))

        // The repackaged file must itself be a valid, readable ZIP containing the signed app.
        let entries = try ZIPReader.listEntries(at: output.signedIPAURL)
        #expect(entries.contains { $0.path == "Payload/TestApp.app/Info.plist" })
        #expect(entries.contains { $0.path == "Payload/TestApp.app/TestApp" })

        // Signing changes the executable's contents (embedded code signature), so the signed
        // IPA's hash must differ from the original's.
        let originalSHA256 = try Hashing.sha256(ofFileAt: ipaURL)
        #expect(output.signedSHA256 != originalSHA256)

        let finalRecord = await activityStore.records.first { $0.appName == "TestApp" }
        #expect(finalRecord?.state == .signed)
    }

    @Test func computesRealEntitlementDiffAcrossSigning() async throws {
        let ipaURL = try Self.makeFixtureIPA(originalEntitlements: [
            "application-identifier": "ORIGINALTEAM.com.sideforge.test.testapp",
            "get-task-allow": true,
        ])
        defer { try? FileManager.default.removeItem(at: ipaURL) }

        let storageRoot = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: storageRoot) }
        let storage = try SideforgeStorage(rootURL: storageRoot)
        let pipeline = SigningPipeline(signingEngine: ZsignSigningEngine(), storage: storage)

        let signedEntitlementsPlist: [String: Any] = [
            "application-identifier": "ADHOCTEAM.com.sideforge.test.testapp"
        ]
        let signedEntitlementsData = try PropertyListSerialization.data(fromPropertyList: signedEntitlementsPlist, format: .xml, options: 0)
        let signedEntitlementsURL = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".entitlements")
        try signedEntitlementsData.write(to: signedEntitlementsURL)
        defer { try? FileManager.default.removeItem(at: signedEntitlementsURL) }

        let output = try await pipeline.sign(
            originalIPAAt: ipaURL,
            outputName: "TestApp",
            configuration: SigningConfiguration(entitlementsFilePath: signedEntitlementsURL.path, isAdHoc: true)
        )

        let diff = try #require(output.entitlementDiff)
        let byKey = Dictionary(uniqueKeysWithValues: diff.entries.map { ($0.key, $0) })

        #expect(byKey["application-identifier"]?.changeKind == .changed)
        #expect(byKey["application-identifier"]?.originalValue == "ORIGINALTEAM.com.sideforge.test.testapp")
        #expect(byKey["application-identifier"]?.signedValue == "ADHOCTEAM.com.sideforge.test.testapp")
        #expect(byKey["get-task-allow"]?.changeKind == .removed)
    }

    /// `buildNumberOverride` was declared on `SigningConfiguration` since Phase 1 but silently
    /// never applied — `ZsignSigningEngine` has no parameter for it (confirmed by reading it;
    /// unlike `bundleIdentifierOverride`/`displayNameOverride`/`versionOverride`, which really do
    /// reach Zsign). Phase 6 closes that gap by patching `Info.plist` directly before signing;
    /// this proves the override actually lands in the *signed* IPA, not just gets silently
    /// dropped like before.
    @Test func buildNumberOverrideIsAppliedToTheSignedIPA() async throws {
        let ipaURL = try Self.makeFixtureIPA()
        defer { try? FileManager.default.removeItem(at: ipaURL) }

        let storageRoot = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: storageRoot) }
        let storage = try SideforgeStorage(rootURL: storageRoot)
        let pipeline = SigningPipeline(signingEngine: ZsignSigningEngine(), storage: storage)

        let output = try await pipeline.sign(
            originalIPAAt: ipaURL,
            outputName: "TestApp",
            configuration: SigningConfiguration(buildNumberOverride: "42", isAdHoc: true)
        )

        let extractedDir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: extractedDir) }
        try ZIPReader.extract(at: output.signedIPAURL, to: extractedDir)

        let signedInfoPlistURL = extractedDir.appendingPathComponent("Payload/TestApp.app/Info.plist")
        let plistData = try Data(contentsOf: signedInfoPlistURL)
        let plist = try #require(try PropertyListSerialization.propertyList(from: plistData, format: nil) as? [String: Any])
        #expect(plist["CFBundleVersion"] as? String == "42")
        // The override shouldn't clobber fields it has no business touching.
        #expect(plist["CFBundleIdentifier"] as? String == "com.sideforge.test.testapp")
    }

    @Test func missingPayloadFailsBeforeTouchingTheSigningEngine() async throws {
        let fm = FileManager.default
        let emptyDir = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try fm.createDirectory(at: emptyDir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: emptyDir) }
        let ipaURL = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".ipa")
        try ZIPWriter.write(directory: emptyDir, to: ipaURL)
        defer { try? fm.removeItem(at: ipaURL) }

        let storageRoot = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? fm.removeItem(at: storageRoot) }
        let storage = try SideforgeStorage(rootURL: storageRoot)
        let pipeline = SigningPipeline(signingEngine: ZsignSigningEngine(), storage: storage)

        await #expect(throws: (any Error).self) {
            _ = try await pipeline.sign(
                originalIPAAt: ipaURL,
                outputName: "Empty",
                configuration: SigningConfiguration(isAdHoc: true)
            )
        }
    }
}
