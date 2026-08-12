import Foundation

/// Severity of a negative finding. Informational and positive findings don't carry meaningful
/// severity beyond `.informational`.
public enum FindingSeverity: String, Codable, Sendable, Comparable {
    case informational
    case low
    case medium
    case high
    case critical

    private var rank: Int {
        switch self {
        case .informational: 0
        case .low: 1
        case .medium: 2
        case .high: 3
        case .critical: 4
        }
    }

    public static func < (lhs: FindingSeverity, rhs: FindingSeverity) -> Bool {
        lhs.rank < rhs.rank
    }
}

/// One line of a Guard report — spec item 32's required shape: severity, title, explanation,
/// evidence, affected file, rule identifier, remediation. Every score adjustment `RiskEngine`
/// makes traces back to exactly one of these; there is no unexplained scoring.
public struct GuardFinding: Identifiable, Codable, Sendable, Hashable {
    public enum Polarity: String, Codable, Sendable {
        case positive
        case negative
        case informational
    }

    /// Stable rule identifier (e.g. `"macho.injected-dylib"`), doubles as `Identifiable.id`.
    public let id: String
    public var polarity: Polarity
    public var severity: FindingSeverity
    public var title: String
    public var explanation: String
    public var evidence: String?
    public var affectedFile: String?
    public var remediation: String?
    /// Signed delta this finding contributes to the 0–100 Guard score. Zero for purely
    /// informational findings.
    public var scoreImpact: Int
    /// When true, `RiskEngine` classifies the report `.knownThreat` regardless of score —
    /// reserved for rule-based malware matches, not general risk indicators.
    public var indicatesKnownThreat: Bool

    public init(
        id: String,
        polarity: Polarity,
        severity: FindingSeverity,
        title: String,
        explanation: String,
        evidence: String? = nil,
        affectedFile: String? = nil,
        remediation: String? = nil,
        scoreImpact: Int = 0,
        indicatesKnownThreat: Bool = false
    ) {
        self.id = id
        self.polarity = polarity
        self.severity = severity
        self.title = title
        self.explanation = explanation
        self.evidence = evidence
        self.affectedFile = affectedFile
        self.remediation = remediation
        self.scoreImpact = scoreImpact
        self.indicatesKnownThreat = indicatesKnownThreat
    }
}
