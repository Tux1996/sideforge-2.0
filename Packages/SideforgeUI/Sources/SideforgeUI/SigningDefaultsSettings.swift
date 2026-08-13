import Foundation

/// User-pinned overrides for `SignSheet`'s defaults, layered on top of `SigningKit`'s existing
/// "newest non-expired" heuristic (`DefaultCertificateManager`/`DefaultProvisioningManager`) —
/// that heuristic stays the fallback when nothing's pinned, or when a pinned cert/profile no
/// longer exists (deleted since). `UserDefaults`-backed and read fresh at the point of use, the
/// same pattern `ReputationSettings` (`SideforgeDependencies.swift`) already established: this
/// is settings a screen deep in Settings changes and `SignSheet` needs to see next time it opens,
/// not something requiring live mid-screen reactivity.
public enum SigningDefaultsSettings {
    private static let preferredCertificateIDKey = "signingDefaults.preferredCertificateID"
    private static let preferredProvisioningProfileIDKey = "signingDefaults.preferredProvisioningProfileID"
    private static let alwaysUseAdHocKey = "signingDefaults.alwaysUseAdHoc"
    private static let defaultToAdvancedModeKey = "signingDefaults.defaultToAdvancedMode"

    public static var preferredCertificateID: String? {
        get { UserDefaults.standard.string(forKey: preferredCertificateIDKey) }
        set { UserDefaults.standard.set(newValue, forKey: preferredCertificateIDKey) }
    }

    public static var preferredProvisioningProfileID: String? {
        get { UserDefaults.standard.string(forKey: preferredProvisioningProfileIDKey) }
        set { UserDefaults.standard.set(newValue, forKey: preferredProvisioningProfileIDKey) }
    }

    public static var alwaysUseAdHoc: Bool {
        get { UserDefaults.standard.bool(forKey: alwaysUseAdHocKey) }
        set { UserDefaults.standard.set(newValue, forKey: alwaysUseAdHocKey) }
    }

    public static var defaultToAdvancedMode: Bool {
        get { UserDefaults.standard.bool(forKey: defaultToAdvancedModeKey) }
        set { UserDefaults.standard.set(newValue, forKey: defaultToAdvancedModeKey) }
    }
}
