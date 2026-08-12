import Foundation
import GuardKit

/// Prepares an app's entitlements for re-signing and explains what changed — spec item 10's
/// Entitlement Diff. `GuardKit.EntitlementDiff` does the structural diffing; this owns the
/// Sideforge-specific *policy* of what gets changed and why.
public protocol EntitlementManager: Sendable {
    func prepareEntitlements(original: [String: String], configuration: SigningConfiguration) -> [String: String]
    func diff(original: [String: String], signed: [String: String]) -> EntitlementDiff
}

public struct DefaultEntitlementManager: EntitlementManager {
    /// Entitlements Sideforge always strips when re-signing, with the reason shown to the user.
    /// `aps-environment` is the canonical example: it references push credentials tied to the
    /// *original* developer's identity, which stop functioning the moment the app is signed
    /// with a different one — keeping it would silently misrepresent what the resigned app can
    /// actually do.
    public static let alwaysStrippedKeys: [String: String] = [
        "aps-environment": "Removed — Sideforge doesn't have your push notification credentials for this app, so this entitlement can't function once re-signed.",
    ]

    public init() {}

    public func prepareEntitlements(original: [String: String], configuration: SigningConfiguration) -> [String: String] {
        var result = original
        for key in Self.alwaysStrippedKeys.keys {
            result.removeValue(forKey: key)
        }
        return result
    }

    public func diff(original: [String: String], signed: [String: String]) -> EntitlementDiff {
        EntitlementDiff.compute(original: original, signed: signed, explanations: Self.alwaysStrippedKeys)
    }
}
