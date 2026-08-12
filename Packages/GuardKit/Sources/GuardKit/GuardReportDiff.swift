import Foundation

/// What changed between two Guard scans of the same app across an update — the Security Diff
/// feature. Mirrors `EntitlementDiff`'s shape and computed-not-hand-maintained philosophy:
/// nothing here can drift from what the two reports actually say.
public struct GuardReportDiff: Codable, Sendable, Hashable {
    public enum ChangeKind: String, Codable, Sendable {
        case added
        case removed
        case changed
        case unchanged
    }

    public struct Entry: Identifiable, Codable, Sendable, Hashable {
        public var id: String { findingID }
        public var findingID: String
        public var previous: GuardFinding?
        public var current: GuardFinding?
        public var changeKind: ChangeKind
    }

    public var entries: [Entry]
    public var previousScore: Int
    public var currentScore: Int
    public var previousClassification: RiskClassification
    public var currentClassification: RiskClassification

    public var scoreDelta: Int { currentScore - previousScore }

    /// Entries an update actually changed — `.unchanged` filtered out, since most findings
    /// legitimately persist untouched across a routine update and showing that is just noise.
    public var changedEntries: [Entry] {
        entries.filter { $0.changeKind != .unchanged }
    }

    public var isEmpty: Bool {
        changedEntries.isEmpty && previousClassification == currentClassification
    }

    public init(
        entries: [Entry],
        previousScore: Int,
        currentScore: Int,
        previousClassification: RiskClassification,
        currentClassification: RiskClassification
    ) {
        self.entries = entries
        self.previousScore = previousScore
        self.currentScore = currentScore
        self.previousClassification = previousClassification
        self.currentClassification = currentClassification
    }

    /// Diffs two reports' findings by `id`. A finding present in both counts as `.changed` only
    /// when `severity`, `scoreImpact`, or `indicatesKnownThreat` differ — `evidence`/
    /// `explanation` text is deliberately excluded from the comparison, since routine wording or
    /// count-text changes (e.g. "12 network indicators" -> "13") aren't security-relevant and
    /// would otherwise spam every update with noise.
    public static func compute(previous: GuardReport, current: GuardReport) -> GuardReportDiff {
        let previousByID = Dictionary(uniqueKeysWithValues: previous.findings.map { ($0.id, $0) })
        let currentByID = Dictionary(uniqueKeysWithValues: current.findings.map { ($0.id, $0) })
        let allIDs = Set(previousByID.keys).union(currentByID.keys).sorted()

        let entries: [Entry] = allIDs.map { findingID in
            let previousFinding = previousByID[findingID]
            let currentFinding = currentByID[findingID]
            let changeKind: ChangeKind =
                switch (previousFinding, currentFinding) {
                case (nil, .some): .added
                case (.some, nil): .removed
                case let (.some(old), .some(new)) where isMeaningfullyDifferent(old, new): .changed
                default: .unchanged
                }

            return Entry(findingID: findingID, previous: previousFinding, current: currentFinding, changeKind: changeKind)
        }

        return GuardReportDiff(
            entries: entries,
            previousScore: previous.score,
            currentScore: current.score,
            previousClassification: previous.classification,
            currentClassification: current.classification
        )
    }

    private static func isMeaningfullyDifferent(_ lhs: GuardFinding, _ rhs: GuardFinding) -> Bool {
        lhs.severity != rhs.severity || lhs.scoreImpact != rhs.scoreImpact || lhs.indicatesKnownThreat != rhs.indicatesKnownThreat
    }
}
