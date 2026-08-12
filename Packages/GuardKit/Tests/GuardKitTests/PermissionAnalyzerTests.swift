import Foundation
import Testing

@testable import GuardKit

struct PermissionAnalyzerTests {
    private static func writeInfoPlist(_ plist: [String: Any], in appDir: URL) throws {
        try FileManager.default.createDirectory(at: appDir, withIntermediateDirectories: true)
        let data = try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
        try data.write(to: appDir.appendingPathComponent("Info.plist"))
    }

    @Test func extractsDeclaredPermissionsWithUsageDescriptions() throws {
        let appDir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".app", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: appDir) }
        try Self.writeInfoPlist(
            [
                "CFBundleIdentifier": "com.example.test",
                "NSCameraUsageDescription": "Scan documents",
                "NSMicrophoneUsageDescription": "Record voice memos",
            ],
            in: appDir
        )

        let permissions = PermissionAnalyzer.declaredPermissions(inAppBundleAt: appDir)
        let byKey = Dictionary(uniqueKeysWithValues: permissions.map { ($0.infoPlistKey, $0) })

        #expect(byKey["NSCameraUsageDescription"]?.displayName == "Camera")
        #expect(byKey["NSCameraUsageDescription"]?.usageDescription == "Scan documents")
        #expect(byKey["NSMicrophoneUsageDescription"]?.displayName == "Microphone")
        #expect(permissions.count == 2)
    }

    @Test func noUsageKeysReturnsEmpty() throws {
        let appDir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".app", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: appDir) }
        try Self.writeInfoPlist(["CFBundleIdentifier": "com.example.test"], in: appDir)

        #expect(PermissionAnalyzer.declaredPermissions(inAppBundleAt: appDir).isEmpty)
    }
}
