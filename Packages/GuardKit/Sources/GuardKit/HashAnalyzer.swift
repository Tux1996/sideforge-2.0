import Foundation

/// Compares a downloaded file's actual hash against what its source declared — spec item 14's
/// Source Integrity check. Hash *computation* lives in `SideforgeCore.Hashing`; this is purely
/// the comparison-to-finding step, kept separate so it stays trivially testable.
public enum HashAnalyzer {
    /// Returns `nil` when there's nothing to compare against (the source didn't declare a
    /// hash) — that's not itself a finding, positive or negative.
    public static func verifyIntegrity(actualSHA256: String, declaredSHA256: String?) -> GuardFinding? {
        guard let declaredSHA256 else { return nil }

        if actualSHA256.caseInsensitiveCompare(declaredSHA256) == .orderedSame {
            return GuardFinding(
                id: "hash.source-verified",
                polarity: .positive,
                severity: .informational,
                title: "Source hash verified",
                explanation: "The downloaded file's SHA-256 matches what the source declared.",
                evidence: actualSHA256,
                scoreImpact: 0
            )
        }

        return GuardFinding(
            id: "hash.source-mismatch",
            polarity: .negative,
            severity: .critical,
            title: "Source Integrity Failure",
            explanation: """
                The downloaded file's SHA-256 does not match what the source declared. This can \
                mean a corrupted download, a compromised source, or a tampered file. Signing or \
                installing this file requires explicit acknowledgement of this failure.
                """,
            evidence: "Expected \(declaredSHA256), got \(actualSHA256)",
            remediation: "Delete this download and re-fetch it, or inspect it anyway at your own risk.",
            scoreImpact: -100
        )
    }
}
