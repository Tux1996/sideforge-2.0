import Foundation

/// Sideforge Guard's inspectors are deliberately not individually toggleable — each one
/// contributes evidence to one explainable score, and switching pieces off would undermine that
/// "explainable, consistent scoring" guarantee (see `GuardKit`'s own doc comments) for real
/// coupling risk and little real benefit (e.g. `FrameworkInspector`'s output feeds both
/// tweak-detection *and* the rule-based malware scanner's binary list — disabling it silently
/// weakens more than the one thing a user meant to turn off). The one real, safely-scoped
/// setting here is a UI-only behavioral gate, not a scanning-pipeline change.
public enum GuardSettings {
    private static let requireConfirmationForHighRiskKey = "guard.requireConfirmationForHighRisk"

    public static var requireConfirmationForHighRisk: Bool {
        get {
            UserDefaults.standard.object(forKey: requireConfirmationForHighRiskKey) as? Bool ?? true
        }
        set { UserDefaults.standard.set(newValue, forKey: requireConfirmationForHighRiskKey) }
    }
}
