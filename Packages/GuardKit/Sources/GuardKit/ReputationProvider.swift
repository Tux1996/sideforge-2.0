import Foundation

/// A hash-based reputation lookup service — "hash-only by default" per ROADMAP.md's Phase 7.
/// Deliberately has no upload/deep-analysis method: that path is scoped out of this phase
/// entirely (see ROADMAP.md's Phase 7 notes) rather than shipped half-built. A concrete
/// implementation (`CatalogKit.VirusTotalReputationProvider`) sends only a SHA-256 that's
/// already computed everywhere in this codebase (`SideforgeCore.Hashing`) — never the file
/// itself — and only when the user has explicitly opted in via Settings.
public protocol ReputationProvider: Sendable {
    var name: String { get }
    /// `nil` means the provider has no data for this hash (not an error) — distinct from
    /// `throws`, which means the lookup itself failed (network, auth, rate limit).
    func lookupReputation(sha256: String) async throws -> ReputationResult?
}

/// One provider's verdict on a hash. Deliberately holds the raw detection ratio, not a
/// pre-baked verdict — `ReputationThresholdPolicy` decides how that ratio should affect a
/// `GuardFinding`, so the policy (and its honesty guarantees) live in one place, not duplicated
/// per provider.
public struct ReputationResult: Sendable, Codable, Hashable {
    public var providerName: String
    public var detectionCount: Int
    public var totalEngines: Int
    public var permalink: URL?
    public var checkedAt: Date

    public init(providerName: String, detectionCount: Int, totalEngines: Int, permalink: URL? = nil, checkedAt: Date = .now) {
        self.providerName = providerName
        self.detectionCount = detectionCount
        self.totalEngines = totalEngines
        self.permalink = permalink
        self.checkedAt = checkedAt
    }

    public var detectionRatio: Double {
        guard totalEngines > 0 else { return 0 }
        return Double(detectionCount) / Double(totalEngines)
    }
}

/// The honest default — no reputation provider configured. Never throws, never has data; Guard
/// reports say so via an informational finding rather than implying a lookup happened.
public struct NullReputationProvider: ReputationProvider {
    public let name = "None"
    public init() {}
    public func lookupReputation(sha256: String) async throws -> ReputationResult? { nil }
}

/// Decides how a raw detection ratio may affect a `GuardFinding` — kept as its own type so the
/// "never let one obscure engine brand something a known threat" guarantee lives in exactly one
/// place, not duplicated per provider. Both floors must be met, not just the ratio: "2 of 3
/// engines flagged this" is 66% but a meaninglessly small sample, and shouldn't carry the same
/// weight as "40 of 70."
public struct ReputationThresholdPolicy: Sendable {
    public var knownThreatMinimumRatio: Double
    public var knownThreatMinimumEngineCount: Int

    public init(knownThreatMinimumRatio: Double = 0.5, knownThreatMinimumEngineCount: Int = 10) {
        self.knownThreatMinimumRatio = knownThreatMinimumRatio
        self.knownThreatMinimumEngineCount = knownThreatMinimumEngineCount
    }

    /// Maps a lookup result to a `GuardFinding` — always an explainable, evidence-carrying
    /// finding, never a silent score adjustment.
    public func finding(for result: ReputationResult) -> GuardFinding {
        let evidence = "\(result.detectionCount) of \(result.totalEngines) engines (\(result.providerName))"

        guard result.detectionCount > 0 else {
            return GuardFinding(
                id: "reputation.\(result.providerName.lowercased()).clean",
                polarity: .positive,
                severity: .informational,
                title: "No reputation hits",
                explanation: "\(result.providerName) has no record of any engine flagging this file's hash.",
                evidence: evidence,
                scoreImpact: 0
            )
        }

        let meetsKnownThreatThreshold = result.totalEngines >= knownThreatMinimumEngineCount && result.detectionRatio >= knownThreatMinimumRatio

        return GuardFinding(
            id: "reputation.\(result.providerName.lowercased()).flagged",
            polarity: .negative,
            severity: meetsKnownThreatThreshold ? .critical : .medium,
            title: meetsKnownThreatThreshold ? "Flagged by multiple reputation engines" : "Flagged by a minority of reputation engines",
            explanation: meetsKnownThreatThreshold
                ? "A clear majority of \(result.providerName)'s scanning engines flagged this file's hash."
                : "Some of \(result.providerName)'s scanning engines flagged this file's hash, but not enough to be conclusive — false positives from individual engines are common. Treat this as a signal to investigate further, not a verdict.",
            evidence: evidence,
            remediation: result.permalink.map { "See the full report: \($0.absoluteString)" },
            scoreImpact: meetsKnownThreatThreshold ? -50 : -10,
            indicatesKnownThreat: meetsKnownThreatThreshold
        )
    }
}
