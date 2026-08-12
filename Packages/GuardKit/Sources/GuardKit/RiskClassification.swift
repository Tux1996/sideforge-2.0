import Foundation

/// Guard's verdict on an application. Deliberately has no "Safe" case — see SECURITY.md's "No
/// false security claims" policy. `.knownThreat` and `.analysisIncomplete` are set by
/// `RiskEngine` independent of score (a rule match or an inspector failure overrides the
/// numeric score's classification).
public enum RiskClassification: String, Codable, Sendable {
    case lowRisk
    case moderateRisk
    case elevatedRisk
    case highRisk
    case knownThreat
    case analysisIncomplete

    /// Score-only thresholds. Callers needing the full picture (known-threat rule matches,
    /// incomplete scans) should go through `RiskEngine`, which applies those overrides on top
    /// of this.
    public init(score: Int) {
        switch score {
        case 90...100: self = .lowRisk
        case 70..<90: self = .moderateRisk
        case 50..<70: self = .elevatedRisk
        default: self = .highRisk
        }
    }

    public var displayName: String {
        switch self {
        case .lowRisk: "Low Risk"
        case .moderateRisk: "Moderate Risk"
        case .elevatedRisk: "Elevated Risk"
        case .highRisk: "High Risk"
        case .knownThreat: "Known Threat"
        case .analysisIncomplete: "Analysis Incomplete"
        }
    }
}
