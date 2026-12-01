import GuardKit
import Testing

@testable import SideforgeUI

struct FindingOrderingTests {
    private func finding(_ id: String, _ polarity: GuardFinding.Polarity, _ severity: FindingSeverity, impact: Int = 0) -> GuardFinding {
        GuardFinding(id: id, polarity: polarity, severity: severity, title: id, explanation: "", scoreImpact: impact)
    }

    @Test func negativeFindingsComeFirstWorstFirstThenInformationalThenPositive() {
        let sorted = FindingOrdering.sorted([
            finding("positive", .positive, .informational, impact: 5),
            finding("info", .informational, .informational),
            finding("low", .negative, .low, impact: -3),
            finding("critical", .negative, .critical, impact: -30),
            finding("high", .negative, .high, impact: -15),
        ])
        #expect(sorted.map(\.id) == ["critical", "high", "low", "info", "positive"])
    }

    @Test func equalSeverityFallsBackToBiggerScoreImpactThenTitle() {
        let sorted = FindingOrdering.sorted([
            finding("b-small", .negative, .medium, impact: -2),
            finding("a-big", .negative, .medium, impact: -10),
            finding("a-small", .negative, .medium, impact: -2),
        ])
        #expect(sorted.map(\.id) == ["a-big", "a-small", "b-small"])
    }

    @Test func sortingIsStableAcrossRepeatedCalls() {
        let input = [finding("z", .negative, .low), finding("a", .negative, .low)]
        #expect(FindingOrdering.sorted(input).map(\.id) == FindingOrdering.sorted(input.reversed()).map(\.id))
    }
}
