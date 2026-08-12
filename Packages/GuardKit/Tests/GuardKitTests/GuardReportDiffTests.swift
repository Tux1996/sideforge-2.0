import Foundation
import Testing

@testable import GuardKit

struct GuardReportDiffTests {
    private static func finding(id: String, severity: FindingSeverity = .low, scoreImpact: Int = -5, knownThreat: Bool = false) -> GuardFinding {
        GuardFinding(id: id, polarity: .negative, severity: severity, title: id, explanation: "e", scoreImpact: scoreImpact, indicatesKnownThreat: knownThreat)
    }

    private static func report(score: Int, findings: [GuardFinding]) -> GuardReport {
        GuardReport(score: score, classification: RiskClassification(score: score), findings: findings)
    }

    @Test func detectsAddedRemovedChangedAndUnchanged() {
        let previous = Self.report(score: 90, findings: [
            Self.finding(id: "stays-same"),
            Self.finding(id: "gets-removed"),
            Self.finding(id: "gets-worse", severity: .low, scoreImpact: -5),
        ])
        let current = Self.report(score: 75, findings: [
            Self.finding(id: "stays-same"),
            Self.finding(id: "gets-worse", severity: .high, scoreImpact: -20),
            Self.finding(id: "brand-new"),
        ])

        let diff = GuardReportDiff.compute(previous: previous, current: current)
        let byID = Dictionary(uniqueKeysWithValues: diff.entries.map { ($0.findingID, $0) })

        #expect(byID["stays-same"]?.changeKind == .unchanged)
        #expect(byID["gets-removed"]?.changeKind == .removed)
        #expect(byID["gets-worse"]?.changeKind == .changed)
        #expect(byID["brand-new"]?.changeKind == .added)
        #expect(diff.scoreDelta == -15)
    }

    @Test func evidenceTextChangesAloneDoNotCountAsChanged() {
        let previous = Self.report(score: 100, findings: [
            GuardFinding(id: "count", polarity: .informational, severity: .informational, title: "t", explanation: "e", evidence: "12 indicators", scoreImpact: 0)
        ])
        let current = Self.report(score: 100, findings: [
            GuardFinding(id: "count", polarity: .informational, severity: .informational, title: "t", explanation: "e", evidence: "13 indicators", scoreImpact: 0)
        ])

        let diff = GuardReportDiff.compute(previous: previous, current: current)
        #expect(diff.entries.first?.changeKind == .unchanged)
    }

    @Test func identicalReportsProduceEmptyDiff() {
        let report = Self.report(score: 90, findings: [Self.finding(id: "a")])
        let diff = GuardReportDiff.compute(previous: report, current: report)
        #expect(diff.isEmpty)
        #expect(diff.scoreDelta == 0)
    }

    @Test func classificationChangeIsCaptured() {
        let previous = Self.report(score: 95, findings: [])
        let current = Self.report(score: 40, findings: [])
        let diff = GuardReportDiff.compute(previous: previous, current: current)
        #expect(diff.previousClassification == .lowRisk)
        #expect(diff.currentClassification == .highRisk)
        #expect(!diff.isEmpty)
    }
}
