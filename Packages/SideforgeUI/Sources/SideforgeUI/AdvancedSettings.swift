import Foundation

/// The one power-user toggle in this batch — "Require Face ID/Touch ID Before Signing" — backs
/// `VaultKit.BiometricAuthenticating`, a protocol that's existed since Phase 1 specifically for
/// this preference (see its own doc comment) but had no UI caller until now. `UserDefaults`-
/// backed, read fresh at the point of use (`SignSheet.performSign()`), the same pattern every
/// other Phase 8-and-later settings addition in this batch uses.
public enum AdvancedSettings {
    private static let requireBiometricsBeforeSigningKey = "advanced.requireBiometricsBeforeSigning"

    /// Defaults to off — this is an optional gate that adds friction, not a safety requirement;
    /// a user who wants it turns it on deliberately.
    public static var requireBiometricsBeforeSigning: Bool {
        get { UserDefaults.standard.bool(forKey: requireBiometricsBeforeSigningKey) }
        set { UserDefaults.standard.set(newValue, forKey: requireBiometricsBeforeSigningKey) }
    }
}
