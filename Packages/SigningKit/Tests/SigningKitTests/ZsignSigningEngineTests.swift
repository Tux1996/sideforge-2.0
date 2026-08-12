import Foundation
import Testing

@testable import SigningKit

struct ZsignSigningEngineTests {
    @Test func signingWithoutIdentityThrowsBeforeTouchingZsign() async {
        let engine = ZsignSigningEngine()
        await #expect(throws: ZsignSigningEngine.Failure.self) {
            _ = try await engine.sign(
                application: URL(filePath: "/tmp/does-not-matter.app"),
                configuration: SigningConfiguration() // no p12, not ad-hoc
            )
        }
    }

    @Test func mainExecutableURLReadsCFBundleExecutableFromInfoPlist() throws {
        let appURL = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".app")
        try FileManager.default.createDirectory(at: appURL, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: appURL) }

        let plist: [String: Any] = ["CFBundleExecutable": "Apollo"]
        let plistData = try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
        try plistData.write(to: appURL.appendingPathComponent("Info.plist"))

        let executableURL = try ZsignSigningEngine.mainExecutableURL(inAppBundle: appURL)
        #expect(executableURL.lastPathComponent == "Apollo")
    }

    @Test func mainExecutableURLThrowsWhenInfoPlistMissing() {
        let appURL = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".app")
        #expect(throws: ZsignSigningEngine.Failure.self) {
            try ZsignSigningEngine.mainExecutableURL(inAppBundle: appURL)
        }
    }
}
