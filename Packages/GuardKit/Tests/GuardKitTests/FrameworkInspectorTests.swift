import Foundation
import Testing

@testable import GuardKit

struct FrameworkInspectorTests {
    @Test func enumeratesFrameworksAndDylibsAndFlagsKnownTweakNames() throws {
        let fm = FileManager.default
        let appDir = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".app", isDirectory: true)
        try fm.createDirectory(at: appDir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: appDir) }

        let frameworksDir = appDir.appendingPathComponent("Frameworks")
        try fm.createDirectory(at: frameworksDir.appendingPathComponent("Alamofire.framework"), withIntermediateDirectories: true)
        try Data("dummy".utf8).write(to: frameworksDir.appendingPathComponent("Alamofire.framework/Alamofire"))

        try fm.createDirectory(at: frameworksDir.appendingPathComponent("CydiaSubstrate.framework"), withIntermediateDirectories: true)
        try Data("dummy".utf8).write(to: frameworksDir.appendingPathComponent("CydiaSubstrate.framework/CydiaSubstrate"))

        try Data("dummy".utf8).write(to: frameworksDir.appendingPathComponent("Injected.dylib"))

        let frameworks = FrameworkInspector.inspectFrameworks(inAppBundleAt: appDir)
        let byName = Dictionary(uniqueKeysWithValues: frameworks.map { ($0.name, $0) })

        #expect(byName["Alamofire"]?.isKnownTweakFramework == false)
        #expect(byName["CydiaSubstrate"]?.isKnownTweakFramework == true)
        #expect(byName["Injected.dylib"]?.isKnownTweakFramework == false)
        #expect(frameworks.count == 3)
    }

    @Test func detectsRealCodeSignature() throws {
        let fm = FileManager.default
        let appDir = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".app", isDirectory: true)
        let frameworkDir = appDir.appendingPathComponent("Frameworks/Signed.framework")
        try fm.createDirectory(at: frameworkDir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: appDir) }

        let signedBinary = try CodesignFixture.makeExecutable()
        defer { try? fm.removeItem(at: signedBinary) }
        try fm.copyItem(at: signedBinary, to: frameworkDir.appendingPathComponent("Signed"))

        let frameworks = FrameworkInspector.inspectFrameworks(inAppBundleAt: appDir)
        #expect(frameworks.first { $0.name == "Signed" }?.isSigned == true)
    }

    @Test func missingFrameworksDirectoryReturnsEmpty() throws {
        let appDir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".app", isDirectory: true)
        try FileManager.default.createDirectory(at: appDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: appDir) }

        #expect(FrameworkInspector.inspectFrameworks(inAppBundleAt: appDir).isEmpty)
    }
}
