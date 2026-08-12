import Foundation
import SideforgeCore

/// Parses an extracted `.app`'s `Info.plist` (plus a light directory scan) into `IPAManifest` —
/// spec item 7's manifest fields: bundle id, version, build, executable, min OS, architectures,
/// device families.
public enum PlistInspector {
    public struct Failure: SideforgeError {
        public let userFacingMessage: String
        public let technicalDetail: String?
    }

    public static func parseManifest(appBundleURL: URL) throws -> IPAManifest {
        let infoPlistURL = appBundleURL.appendingPathComponent("Info.plist")
        guard let data = try? Data(contentsOf: infoPlistURL) else {
            throw Failure(userFacingMessage: "This app is missing its Info.plist.", technicalDetail: infoPlistURL.path)
        }
        guard let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any] else {
            throw Failure(userFacingMessage: "This app's Info.plist couldn't be read.", technicalDetail: infoPlistURL.path)
        }
        guard let bundleIdentifier = plist["CFBundleIdentifier"] as? String, !bundleIdentifier.isEmpty else {
            throw Failure(userFacingMessage: "This app's Info.plist is missing a bundle identifier.", technicalDetail: nil)
        }
        guard let executableName = plist["CFBundleExecutable"] as? String, !executableName.isEmpty else {
            throw Failure(userFacingMessage: "This app's Info.plist is missing its executable name.", technicalDetail: nil)
        }

        let displayName = (plist["CFBundleDisplayName"] as? String) ?? (plist["CFBundleName"] as? String) ?? bundleIdentifier
        let version = (plist["CFBundleShortVersionString"] as? String) ?? "0"
        let buildNumber = (plist["CFBundleVersion"] as? String) ?? "0"
        let minimumOSVersion = (plist["MinimumOSVersion"] as? String) ?? "0"

        let deviceFamilyNumbers = (plist["UIDeviceFamily"] as? [Int]) ?? [1]
        var deviceFamilies: IPAManifest.DeviceFamily = []
        if deviceFamilyNumbers.contains(1) { deviceFamilies.insert(.iPhone) }
        if deviceFamilyNumbers.contains(2) { deviceFamilies.insert(.iPad) }
        if deviceFamilies.isEmpty { deviceFamilies = .iPhone }

        let executableURL = appBundleURL.appendingPathComponent(executableName)
        let architectures = MachOInspector.architectures(ofExecutableAt: executableURL)

        let (frameworks, dylibs) = scanFrameworks(in: appBundleURL.appendingPathComponent("Frameworks"))
        let plugins = scanBundleIdentifiers(in: appBundleURL.appendingPathComponent("PlugIns"))

        return IPAManifest(
            bundleIdentifier: bundleIdentifier,
            displayName: displayName,
            version: version,
            buildNumber: buildNumber,
            executableName: executableName,
            minimumOSVersion: minimumOSVersion,
            supportedArchitectures: architectures,
            deviceFamilies: deviceFamilies,
            frameworks: frameworks,
            dylibs: dylibs,
            pluginBundleIdentifiers: plugins,
            extensionBundleIdentifiers: [],
            embeddedProvisioningProfilePresent: FileManager.default.fileExists(
                atPath: appBundleURL.appendingPathComponent("embedded.mobileprovision").path
            )
        )
    }

    private static func scanFrameworks(in frameworksURL: URL) -> (frameworks: [String], dylibs: [String]) {
        guard let contents = try? FileManager.default.contentsOfDirectory(atPath: frameworksURL.path) else {
            return ([], [])
        }
        let frameworks = contents.filter { $0.hasSuffix(".framework") }
        let dylibs = contents.filter { $0.hasSuffix(".dylib") }
        return (frameworks, dylibs)
    }

    private static func scanBundleIdentifiers(in directoryURL: URL) -> [String] {
        guard let contents = try? FileManager.default.contentsOfDirectory(at: directoryURL, includingPropertiesForKeys: nil) else {
            return []
        }
        return contents.compactMap { bundleURL -> String? in
            guard bundleURL.pathExtension == "appex" else { return nil }
            let plistURL = bundleURL.appendingPathComponent("Info.plist")
            guard
                let data = try? Data(contentsOf: plistURL),
                let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]
            else { return nil }
            return plist["CFBundleIdentifier"] as? String
        }
    }
}
