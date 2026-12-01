import GuardKit

/// How a Guard report's findings are ordered and signalled on screen. Engine order is the order
/// the inspectors ran in, which buries the one thing that matters under the routine ones; the user
/// should see what's wrong first.
enum FindingOrdering {
    /// Negative findings first (most severe, then biggest score impact, first), then
    /// informational, then positive. Ties keep a stable alphabetical order so the list doesn't
    /// reshuffle between two scans of the same app.
    static func sorted(_ findings: [GuardFinding]) -> [GuardFinding] {
        findings.sorted { lhs, rhs in
            let lhsGroup = groupRank(lhs.polarity)
            let rhsGroup = groupRank(rhs.polarity)
            if lhsGroup != rhsGroup { return lhsGroup < rhsGroup }
            if lhs.severity != rhs.severity { return lhs.severity > rhs.severity }
            if lhs.scoreImpact != rhs.scoreImpact { return lhs.scoreImpact < rhs.scoreImpact }
            return lhs.title < rhs.title
        }
    }

    private static func groupRank(_ polarity: GuardFinding.Polarity) -> Int {
        switch polarity {
        case .negative: 0
        case .informational: 1
        case .positive: 2
        }
    }
}
