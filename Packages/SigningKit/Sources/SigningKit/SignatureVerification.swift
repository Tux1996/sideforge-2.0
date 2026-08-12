import Foundation

/// Result of re-checking a signature after signing — spec item 25's Post-Signing Verification.
/// A successful return from the signing call is never treated as sufficient on its own;
/// `SigningPipeline` only marks an app "Signature Verified" after this comes back `isValid`.
public struct SignatureVerification: Sendable, Hashable {
    public var isValid: Bool
    public var signingIdentityName: String?
    public var teamIdentifier: String?
    public var expirationDate: Date?
    /// Human-readable problems found, if any — empty when `isValid` is true.
    public var issues: [String]

    public init(
        isValid: Bool,
        signingIdentityName: String? = nil,
        teamIdentifier: String? = nil,
        expirationDate: Date? = nil,
        issues: [String] = []
    ) {
        self.isValid = isValid
        self.signingIdentityName = signingIdentityName
        self.teamIdentifier = teamIdentifier
        self.expirationDate = expirationDate
        self.issues = issues
    }
}
