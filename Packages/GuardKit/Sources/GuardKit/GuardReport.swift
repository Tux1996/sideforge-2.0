import Foundation

/// The full result of running Guard against one IPA. `score`/`classification` are always
/// derivable from `findings` by re-running `RiskEngine` — nothing here is opaque.
public struct GuardReport: Codable, Sendable, Hashable {
    public var score: Int
    public var classification: RiskClassification
    public var findings: [GuardFinding]
    public var generatedAt: Date
    /// True when at least one inspector couldn't complete (e.g. a malformed Mach-O the parser
    /// gave up on). A report can be incomplete without any individual finding being negative.
    public var isIncomplete: Bool

    public init(
        score: Int,
        classification: RiskClassification,
        findings: [GuardFinding],
        generatedAt: Date = .now,
        isIncomplete: Bool = false
    ) {
        self.score = score
        self.classification = classification
        self.findings = findings
        self.generatedAt = generatedAt
        self.isIncomplete = isIncomplete
    }

    /// The subset of findings that actually moved the score — what "Why this score?" shows.
    public var scoreAffectingFindings: [GuardFinding] {
        findings.filter { $0.scoreImpact != 0 }
    }
}
