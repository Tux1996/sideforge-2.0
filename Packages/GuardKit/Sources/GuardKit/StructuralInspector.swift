import Foundation
import SideforgeCore

/// Ties `ArchiveInspector` + `PlistInspector` + `HashAnalyzer` together into what Phase 2 can
/// honestly report: structural validity and source integrity. Full static analysis (Mach-O load
/// commands, entitlements, permissions, network indicators — spec items 8–12) is Phase 3; the
/// informational finding this always appends says so explicitly, rather than the report
/// implying a deeper scan happened.
public enum StructuralInspector {
    public struct Result: Sendable {
        public let manifest: IPAManifest
        public let appBundleURL: URL
        public let originalSHA256: String
        public let findings: [GuardFinding]
    }

    public static func inspect(
        ipaAt ipaURL: URL,
        extractingTo destinationDirectory: URL,
        declaredSHA256: String? = nil
    ) throws -> Result {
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
        findings.append(
            GuardFinding(
                id: "structure.partial-scan",
                polarity: .informational,
                severity: .informational,
                title: "Deep static analysis not yet available",
                explanation: """
                    Mach-O load command inspection, entitlement analysis, permission analysis, and \
                    network indicator extraction aren't implemented yet. This report only reflects \
                    structural validity and source integrity — see SECURITY.md's note on the limits \
                    of static analysis.
                    """,
                scoreImpact: 0
            )
        )

        return Result(
            manifest: manifest,
            appBundleURL: extraction.appBundleURL,
            originalSHA256: actualSHA256,
            findings: findings
        )
    }
}
