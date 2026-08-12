import Foundation

/// Translates declared privacy usage descriptions into human-readable permissions — spec item 9.
/// Declaring a permission is a fact about the binary, never itself evidence of malicious
/// behavior (see SECURITY.md) — callers must not turn these into negatively-scored findings on
/// their own; `StructuralInspector` only ever adds them as informational.
public enum PermissionAnalyzer {
    public static func declaredPermissions(inAppBundleAt appBundleURL: URL) -> [PermissionUsage] {
        guard
            let data = try? Data(contentsOf: appBundleURL.appendingPathComponent("Info.plist")),
            let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]
        else { return [] }

        var results: [PermissionUsage] = []
        for (key, displayName) in PermissionUsage.knownDisplayNames {
            guard let usageDescription = plist[key] as? String else { continue }
            results.append(PermissionUsage(infoPlistKey: key, displayName: displayName, usageDescription: usageDescription))
        }
        return results.sorted { $0.displayName < $1.displayName }
    }
}
