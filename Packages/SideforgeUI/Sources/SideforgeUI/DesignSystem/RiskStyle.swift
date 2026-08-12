import GuardKit
import SwiftUI

/// Visual treatment for `GuardKit.RiskClassification` — lives entirely in SideforgeUI (GuardKit
/// stays UI-framework-free) as a computed-only extension, so it carries no stored state and adds
/// nothing to the model itself.
///
/// Deliberately conventional traffic-light semantics (green → red), not a brand-distinctive
/// palette — of every place to prioritize identity over instant comprehension, a security risk
/// indicator is the wrong one.
extension RiskClassification {
    var color: Color {
        switch self {
        case .lowRisk: Color("RiskLow")
        case .moderateRisk: Color("RiskModerate")
        case .elevatedRisk: Color("RiskElevated")
        case .highRisk: Color("RiskHigh")
        case .knownThreat: Color("RiskKnownThreat")
        case .analysisIncomplete: Color("RiskIncomplete")
        }
    }

    var systemImage: String {
        switch self {
        case .lowRisk: "checkmark.shield.fill"
        case .moderateRisk: "shield.fill"
        case .elevatedRisk: "exclamationmark.shield.fill"
        case .highRisk: "exclamationmark.triangle.fill"
        case .knownThreat: "xmark.shield.fill"
        case .analysisIncomplete: "questionmark.shield.fill"
        }
    }
}
