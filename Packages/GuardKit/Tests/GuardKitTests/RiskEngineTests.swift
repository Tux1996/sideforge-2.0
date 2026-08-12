import Foundation
import Testing

@testable import GuardKit

struct RiskEngineTests {
    private let engine = RuleBasedRiskEngine()

    @Test func noFindingsScoresPerfectAndLowRisk() {
        let report = engine.evaluate(findings: [], isIncomplete: false)
        #expect(report.score == 100)
        #expect(report.classification == .lowRisk)
    }

    @Test func negativeFindingsReduceScore() {
        let findings = [
            GuardFinding(
                id: "macho.injected-dylib",
                polarity: .negative,
                severity: .medium,
                title: "3 injected dylibs",
                explanation: "test",
                scoreImpact: -15
            ),
            GuardFinding(
                id: "network.external-indicators",
                polarity: .negative,
                severity: .low,
                title: "11 external network indicators",
                explanation: "test",
                scoreImpact: -5
            ),
        ]
        let report = engine.evaluate(findings: findings, isIncomplete: false)
        #expect(report.score == 80)
        #expect(report.classification == .moderateRisk)
        #expect(report.scoreAffectingFindings.count == 2)
    }

    @Test func scoreClampsAtZeroNotNegative() {
        let findings = [
            GuardFinding(id: "a", polarity: .negative, severity: .critical, title: "a", explanation: "a", scoreImpact: -60),
            GuardFinding(id: "b", polarity: .negative, severity: .critical, title: "b", explanation: "b", scoreImpact: -60),
        ]
        let report = engine.evaluate(findings: findings, isIncomplete: false)
        #expect(report.score == 0)
        #expect(report.classification == .highRisk)
    }

    @Test func knownThreatFindingOverridesScoreDerivedClassification() {
        let findings = [
            GuardFinding(
                id: "yara.known-malware-family",
                polarity: .negative,
                severity: .critical,
                title: "Matches known malware signature",
                explanation: "test",
                scoreImpact: -5,
                indicatesKnownThreat: true
            )
        ]
        let report = engine.evaluate(findings: findings, isIncomplete: false)
        // Score alone (95) would be Low Risk — the known-threat flag must win regardless.
        #expect(report.score == 95)
        #expect(report.classification == .knownThreat)
    }

    @Test func incompleteScanOverridesEverythingElse() {
        let findings = [
            GuardFinding(
                id: "yara.known-malware-family",
                polarity: .negative,
                severity: .critical,
                title: "test",
                explanation: "test",
                indicatesKnownThreat: true
            )
        ]
        let report = engine.evaluate(findings: findings, isIncomplete: true)
        #expect(report.classification == .analysisIncomplete)
    }

    @Test func classificationThresholds() {
        #expect(RiskClassification(score: 100) == .lowRisk)
        #expect(RiskClassification(score: 90) == .lowRisk)
        #expect(RiskClassification(score: 89) == .moderateRisk)
        #expect(RiskClassification(score: 70) == .moderateRisk)
        #expect(RiskClassification(score: 69) == .elevatedRisk)
        #expect(RiskClassification(score: 50) == .elevatedRisk)
        #expect(RiskClassification(score: 49) == .highRisk)
        #expect(RiskClassification(score: 0) == .highRisk)
    }
}
