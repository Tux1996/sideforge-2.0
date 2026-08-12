import Foundation

/// One embedded framework or dylib — spec item 11. Detecting a known tweak/injection framework
/// name is never itself proof of malicious intent (spec item 11 explicitly forbids
/// auto-classifying one as malware); this only reports the observable fact for `RiskEngine` to
/// weigh, not a verdict.
public struct FrameworkInfo: Sendable, Hashable {
    public let name: String
    public let relativePath: String
    public let isSigned: Bool
    public let isKnownTweakFramework: Bool
}

public enum FrameworkInspector {
    /// Names commonly associated with jailbreak tweak injection. Short and explicitly
    /// non-exhaustive — spec item 11 doesn't ask for a complete database, just honest,
    /// explainable flags for the well-known cases.
    public static let knownTweakFrameworkNames: Set<String> = [
        "CydiaSubstrate", "Substrate", "Substitute", "TweakInject", "libhooker",
        "Cephei", "CepheiUI", "Orion", "ellekit", "libellekit",
    ]

    public static func inspectFrameworks(inAppBundleAt appBundleURL: URL) -> [FrameworkInfo] {
        let frameworksURL = appBundleURL.appendingPathComponent("Frameworks")
        guard let contents = try? FileManager.default.contentsOfDirectory(atPath: frameworksURL.path) else {
            return []
        }

        var results: [FrameworkInfo] = []
        for entryName in contents.sorted() {
            let entryURL = frameworksURL.appendingPathComponent(entryName)
            let binaryURL: URL
            let displayName: String

            if entryName.hasSuffix(".framework") {
                displayName = (entryName as NSString).deletingPathExtension
                binaryURL = entryURL.appendingPathComponent(displayName)
            } else if entryName.hasSuffix(".dylib") {
                displayName = entryName
                binaryURL = entryURL
            } else {
                continue
            }

            let isSigned = MachOInspector.inspect(executableAt: binaryURL)?.hasCodeSignature ?? false
            let isTweak = knownTweakFrameworkNames.contains { displayName.localizedCaseInsensitiveContains($0) }

            results.append(
                FrameworkInfo(
                    name: displayName,
                    relativePath: "Frameworks/\(entryName)",
                    isSigned: isSigned,
                    isKnownTweakFramework: isTweak
                )
            )
        }
        return results
    }
}
