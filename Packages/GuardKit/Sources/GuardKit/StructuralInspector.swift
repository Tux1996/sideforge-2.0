import Foundation
import SideforgeCore

/// Ties every GuardKit inspector together into the real, on-device static analysis Sideforge
/// Guard performs — spec items 7–12. Every scoring adjustment traces back to exactly one
/// `GuardFinding` (spec item 16); nothing here is an opaque number. Rule-based malware matching
/// (YARA) and reputation checks are still not implemented — the trailing informational finding
/// says so explicitly rather than the report implying a deeper scan than actually ran.
public enum StructuralInspector {
    public struct Result: Sendable {
        public let manifest: IPAManifest
        public let appBundleURL: URL
        public let originalSHA256: String
        public let findings: [GuardFinding]
        public let permissions: [PermissionUsage]
        public let frameworks: [FrameworkInfo]
        public let networkIndicators: [NetworkIndicator]
        public let entitlements: [String: String]?
        /// True when a real inspector couldn't complete (unreadable main executable, or a
        /// still-FairPlay-encrypted binary Sideforge can't meaningfully analyze) — pass this to
        /// `RiskEngine.evaluate(findings:isIncomplete:)` so the classification reflects it.
        public let isIncomplete: Bool
    }

    /// Entitlement keys spec item 10 asks for an "explanation database" of — intentionally
    /// small and honestly incomplete rather than pretending to cover every entitlement that
    /// exists.
    static let entitlementExplanations: [String: String] = [
        "get-task-allow": "Allows a debugger to attach to this app. Normal for a development-signed build; unusual for a production/distribution one.",
        "com.apple.security.get-task-allow": "Allows a debugger to attach to this app. Normal for a development-signed build; unusual for a production/distribution one.",
        "keychain-access-groups": "Controls which apps can share this app's Keychain items. A wildcard or unusually broad value can let other apps read shared credentials.",
        "com.apple.developer.associated-domains": "Lets the app handle links for specific web domains (Universal Links).",
        "com.apple.developer.networking.wifi-info": "Can read Wi-Fi network information (SSID/BSSID).",
        "application-identifier": "The app's unique identifier as seen by iOS, tied to a specific team and bundle ID.",
        "aps-environment": "Registers the app for Apple Push Notification service.",
        "com.apple.developer.team-identifier": "The Apple Developer Team ID this app was signed under.",
    ]

    public static func inspect(
        ipaAt ipaURL: URL,
        extractingTo destinationDirectory: URL,
        declaredSHA256: String? = nil,
        ruleScanner: MalwareRuleScanner = NullMalwareRuleScanner(),
        loadedRuleCount: Int = 0
    ) async throws -> Result {
        let actualSHA256 = try Hashing.sha256(ofFileAt: ipaURL)
        var findings: [GuardFinding] = []
        if let hashFinding = HashAnalyzer.verifyIntegrity(actualSHA256: actualSHA256, declaredSHA256: declaredSHA256) {
            findings.append(hashFinding)
        }

        let extraction = try ArchiveInspector.extractApplicationBundle(fromIPAAt: ipaURL, to: destinationDirectory)
        let manifest = try PlistInspector.parseManifest(appBundleURL: extraction.appBundleURL)

        findings.append(
            GuardFinding(
                id: "structure.valid-ipa",
                polarity: .positive,
                severity: .informational,
                title: "Valid application structure",
                explanation: "The IPA extracted cleanly and contains exactly one application bundle with a readable Info.plist.",
                scoreImpact: 0
            )
        )

        let executableURL = extraction.appBundleURL.appendingPathComponent(manifest.executableName)
        let machOInfo = MachOInspector.inspect(executableAt: executableURL)
        let frameworks = FrameworkInspector.inspectFrameworks(inAppBundleAt: extraction.appBundleURL)
        let permissions = PermissionAnalyzer.declaredPermissions(inAppBundleAt: extraction.appBundleURL)
        let entitlements = EntitlementsExtractor.extractEntitlements(fromExecutableAt: executableURL)

        var binariesForNetworkScan = [executableURL]
        binariesForNetworkScan += frameworks.map { extraction.appBundleURL.appendingPathComponent($0.relativePath) }
        let networkIndicators = mergeIndicators(binariesForNetworkScan.map(DomainAnalyzer.extractIndicators(fromBinaryAt:)))

        var isIncomplete = false

        if let machOInfo {
            appendMachOFindings(machOInfo, frameworks: frameworks, into: &findings, isIncomplete: &isIncomplete)
        } else {
            isIncomplete = true
            findings.append(
                GuardFinding(
                    id: "macho.unreadable",
                    polarity: .negative,
                    severity: .medium,
                    title: "Main executable couldn't be analyzed",
                    explanation: "Sideforge couldn't parse \(manifest.executableName) as a Mach-O binary. Structural, permission, and network-indicator results below are unaffected, but Mach-O-derived findings are unavailable.",
                    affectedFile: manifest.executableName,
                    scoreImpact: -10
                )
            )
        }

        if let entitlements, !entitlements.isEmpty {
            appendEntitlementFindings(entitlements, into: &findings)
        }

        if !permissions.isEmpty {
            findings.append(
                GuardFinding(
                    id: "permissions.declared",
                    polarity: .informational,
                    severity: .informational,
                    title: "\(permissions.count) privacy permission\(permissions.count == 1 ? "" : "s") declared",
                    explanation: "Declaring a permission is not evidence of malicious behavior — it only means the app can ask the system for that access at runtime.",
                    evidence: permissions.map(\.displayName).sorted().joined(separator: ", "),
                    scoreImpact: 0
                )
            )
        }

        if !networkIndicators.isEmpty {
            findings.append(
                GuardFinding(
                    id: "network.indicators-found",
                    polarity: .informational,
                    severity: .informational,
                    title: "\(networkIndicators.count) network indicator\(networkIndicators.count == 1 ? "" : "s") found",
                    explanation: "These are strings that look like URLs, hostnames, or IP addresses found in the binary. A string being present does not prove the app ever contacts it.",
                    scoreImpact: 0
                )
            )
        }

        var ruleFindings: [GuardFinding] = []
        for binaryURL in binariesForNetworkScan {
            if let matches = try? await ruleScanner.scan(binaryAt: binaryURL) {
                ruleFindings.append(contentsOf: matches)
            }
        }
        findings.append(contentsOf: mergeRuleFindings(ruleFindings))

        if loadedRuleCount > 0 {
            findings.append(
                GuardFinding(
                    id: "structure.rule-based-scan-ran",
                    polarity: .informational,
                    severity: .informational,
                    title: "Checked against \(loadedRuleCount) rule\(loadedRuleCount == 1 ? "" : "s")",
                    explanation: "Sideforge's rule-based scanner (YARA-inspired, not YARA-compatible — see SECURITY.md) checked this app's binaries against \(loadedRuleCount) loaded rule\(loadedRuleCount == 1 ? "" : "s"). This is separate from reputation/hash-lookup checks, which are opt-in — see Settings.",
                    scoreImpact: 0
                )
            )
        } else {
            findings.append(
                GuardFinding(
                    id: "structure.rule-based-scan-no-rules-loaded",
                    polarity: .informational,
                    severity: .informational,
                    title: "No malware detection rules loaded",
                    explanation: "No rule files are loaded, so no rule-based matching ran. This report reflects structural analysis only — import a rule file in Settings to enable this. See SECURITY.md's note on the limits of static analysis either way.",
                    scoreImpact: 0
                )
            )
        }

        return Result(
            manifest: manifest,
            appBundleURL: extraction.appBundleURL,
            originalSHA256: actualSHA256,
            findings: findings,
            permissions: permissions,
            frameworks: frameworks,
            networkIndicators: networkIndicators,
            entitlements: entitlements,
            isIncomplete: isIncomplete
        )
    }

    private static func appendMachOFindings(
        _ machOInfo: MachOInfo,
        frameworks: [FrameworkInfo],
        into findings: inout [GuardFinding],
        isIncomplete: inout Bool
    ) {
        if machOInfo.isEncrypted {
            isIncomplete = true
            findings.append(
                GuardFinding(
                    id: "macho.encrypted-binary",
                    polarity: .negative,
                    severity: .high,
                    title: "Binary is still FairPlay-encrypted",
                    explanation: "This executable's LC_ENCRYPTION_INFO_64 load command reports a non-zero cryptid — it's still encrypted, as raw App Store downloads are. Sideforge cannot meaningfully analyze or safely re-sign an encrypted binary.",
                    remediation: "Decrypting App Store binaries is outside Sideforge's scope; this IPA needs to come from a source that provides a decrypted binary.",
                    scoreImpact: -30
                )
            )
        }

        if machOInfo.hasCodeSignature {
            findings.append(
                GuardFinding(
                    id: "macho.code-signature-present",
                    polarity: .positive,
                    severity: .informational,
                    title: "Existing code signature present",
                    explanation: "The main executable already has a code signature (from wherever this IPA originated). Sideforge will replace it when signing.",
                    scoreImpact: 0
                )
            )
        } else {
            findings.append(
                GuardFinding(
                    id: "macho.no-code-signature",
                    polarity: .negative,
                    severity: .low,
                    title: "No existing code signature",
                    explanation: "The main executable has no LC_CODE_SIGNATURE load command. This is common for redistributed or resigned IPAs and isn't itself proof of tampering, but it means Sideforge can't compare against an original signer.",
                    scoreImpact: -5
                )
            )
        }

        let tweakNames = Set(frameworks.filter(\.isKnownTweakFramework).map(\.name))
            .union(
                (machOInfo.linkedDylibs + machOInfo.weakLinkedDylibs).filter { dylibPath in
                    FrameworkInspector.knownTweakFrameworkNames.contains { dylibPath.localizedCaseInsensitiveContains($0) }
                }
            )
        if !tweakNames.isEmpty {
            findings.append(
                GuardFinding(
                    id: "macho.tweak-framework-detected",
                    polarity: .negative,
                    severity: .low,
                    title: "Tweak/injection framework detected",
                    explanation: "This app links against a framework commonly used for runtime code injection (jailbreak tweaks). This is an observable fact, not proof of malicious intent — legitimate apps occasionally bundle these for debugging or legitimate customization.",
                    evidence: tweakNames.sorted().joined(separator: ", "),
                    scoreImpact: -10
                )
            )
        }

        let knownPathPrefixes = ["@rpath/", "@executable_path/", "@loader_path/", "/usr/lib/", "/System/Library/"]
        let unusualPaths = (machOInfo.linkedDylibs + machOInfo.weakLinkedDylibs).filter { path in
            !knownPathPrefixes.contains { path.hasPrefix($0) }
        }
        if !unusualPaths.isEmpty {
            findings.append(
                GuardFinding(
                    id: "macho.unusual-dylib-load-paths",
                    polarity: .informational,
                    severity: .informational,
                    title: "\(unusualPaths.count) dylib load path\(unusualPaths.count == 1 ? "" : "s") outside common locations",
                    explanation: "These linked libraries aren't under the app's own Frameworks directory or a standard system path. Often benign (embedded Swift/vendor libraries), but worth a look.",
                    evidence: unusualPaths.sorted().joined(separator: ", "),
                    scoreImpact: 0
                )
            )
        }
    }

    private static func appendEntitlementFindings(_ entitlements: [String: String], into findings: inout [GuardFinding]) {
        let getTaskAllowKeys = ["get-task-allow", "com.apple.security.get-task-allow"]
        if getTaskAllowKeys.contains(where: { entitlements[$0] == "true" }) {
            findings.append(
                GuardFinding(
                    id: "entitlements.get-task-allow",
                    polarity: .negative,
                    severity: .low,
                    title: "Debuggable (get-task-allow)",
                    explanation: entitlementExplanations["get-task-allow"] ?? "",
                    scoreImpact: -5
                )
            )
        }

        let explainedKeysPresent = entitlements.keys.filter { entitlementExplanations[$0] != nil }
        if !explainedKeysPresent.isEmpty {
            findings.append(
                GuardFinding(
                    id: "entitlements.notable",
                    polarity: .informational,
                    severity: .informational,
                    title: "\(explainedKeysPresent.count) notable entitlement\(explainedKeysPresent.count == 1 ? "" : "s")",
                    explanation: "Entitlements grant specific system capabilities. Tap an entitlement to see what it means.",
                    evidence: explainedKeysPresent.sorted().joined(separator: ", "),
                    scoreImpact: 0
                )
            )
        }
    }

    /// Rule matches are scanned per-binary (main executable, each framework/dylib), so the same
    /// rule can legitimately fire more than once across a bundle — folded into one finding per
    /// rule id here, with every matching file named in `affectedFile`, the same "one finding,
    /// not one per occurrence" shape `mergeIndicators` already uses for network indicators.
    private static func mergeRuleFindings(_ findings: [GuardFinding]) -> [GuardFinding] {
        var merged: [String: GuardFinding] = [:]
        var affectedFilesByID: [String: [String]] = [:]
        for finding in findings {
            if let affectedFile = finding.affectedFile {
                affectedFilesByID[finding.id, default: []].append(affectedFile)
            }
            merged[finding.id] = finding
        }
        return merged.map { id, finding in
            var combined = finding
            if let files = affectedFilesByID[id], !files.isEmpty {
                combined.affectedFile = files.sorted().joined(separator: ", ")
            }
            return combined
        }.sorted { $0.id < $1.id }
    }

    private static func mergeIndicators(_ lists: [[NetworkIndicator]]) -> [NetworkIndicator] {
        var merged: [String: NetworkIndicator] = [:]
        for list in lists {
            for indicator in list {
                if let existing = merged[indicator.value] {
                    merged[indicator.value] = NetworkIndicator(
                        kind: existing.kind,
                        value: existing.value,
                        occurrenceCount: existing.occurrenceCount + indicator.occurrenceCount
                    )
                } else {
                    merged[indicator.value] = indicator
                }
            }
        }
        return merged.values.sorted { $0.value < $1.value }
    }
}
