import Foundation

/// Turns a list of findings into a `GuardReport`. Kept as a protocol so the scoring policy can
/// evolve (or be swapped per-deployment) without touching the inspectors that produce findings.
public protocol RiskEngine: Sendable {
    func evaluate(findings: [GuardFinding], isIncomplete: Bool) -> GuardReport
}

extension RiskEngine {
    public func evaluate(findings: [GuardFinding]) -> GuardReport {
        evaluate(findings: findings, isIncomplete: false)
    }
}

/// The default, transparent scoring policy: start at 100, apply every finding's `scoreImpact`,
/// clamp to 0...100. A `.knownThreat` finding or an incomplete scan overrides the
/// score-derived classification — see `RiskClassification`.
public struct RuleBasedRiskEngine: RiskEngine {
    public init() {}

    public func evaluate(findings: [GuardFinding], isIncomplete: Bool) -> GuardReport {
        let rawScore = 100 + findings.reduce(into: 0) { total, finding in total += finding.scoreImpact }
        let score = max(0, min(100, rawScore))
        let hasKnownThreat = findings.contains(where: \.indicatesKnownThreat)

        let classification: RiskClassification =
            if isIncomplete {
                .analysisIncomplete
            } else if hasKnownThreat {
                .knownThreat
            } else {
                RiskClassification(score: score)
            }

        return GuardReport(
            score: score,
            classification: classification,
            findings: findings,
            isIncomplete: isIncomplete
        )
    }
}
