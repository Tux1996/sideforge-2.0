import Foundation

/// The result of checking a source's cryptographic signature against its stored publisher key —
/// source-scoped, distinct from both `SourceTrust` (curator/user-assigned) and a `GuardFinding`
/// (app-scoped). A verified signature can raise `SourceTrust` up to `.verifiedCommunity` (never
/// automatically `.official`); a missing or mismatched signature never auto-downgrades existing
/// trust, but is still surfaced — silently ignoring it would be exactly the kind of implied-but-
/// not-actually-checked claim SECURITY.md's honesty policy forbids.
public enum SourceVerificationStatus: String, Codable, Sendable, CaseIterable {
    /// The feed's signature matched the stored `publisherPublicKeyBase64`.
    case verified
    /// This source has no stored publisher key, or the feed didn't serve a `.sig` — nothing to
    /// verify against, not a failure.
    case missingSignature
    /// A signature was present but didn't match the stored key — could mean tampering, could
    /// mean the publisher rotated keys without the user re-trusting the new one. Either way,
    /// this is the one status that should visually stand out.
    case signatureMismatch
    /// Not a `.sideforgeSource` — verification doesn't apply to this source kind at all.
    case notApplicable

    public var displayName: String {
        switch self {
        case .verified: "Verified"
        case .missingSignature: "Unsigned"
        case .signatureMismatch: "Signature Mismatch"
        case .notApplicable: "Not Applicable"
        }
    }
}
