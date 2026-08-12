import Foundation

/// Metadata about an imported `.p12`/`.pfx` signing identity — spec item 5. Sideforge does not
/// persist a `SecIdentity` into the system Keychain; it keeps the original `.p12` bytes on disk
/// (see ARCHITECTURE.md storage layout) and the password in `SecureCredentialStore`, then hands
/// both directly to the signing engine at sign time — mirroring `Zsign.sign`'s own
/// `p12Path`/`p12Password` parameters.
public struct SigningCertificate: Identifiable, Codable, Sendable, Hashable {
    public let id: String
    public var displayName: String
    public var subjectSummary: String
    public var teamIdentifier: String?
    public var serialNumber: String?
    public var expirationDate: Date?
    /// Key into `SecureCredentialStore` where this certificate's P12 password is stored. The
    /// password itself never appears on this type.
    public var passwordCredentialKey: String
    /// Path, relative to Sideforge's storage root, to the original `.p12` file.
    public var p12RelativePath: String

    public init(
        id: String,
        displayName: String,
        subjectSummary: String,
        teamIdentifier: String?,
        serialNumber: String?,
        expirationDate: Date?,
        passwordCredentialKey: String,
        p12RelativePath: String
    ) {
        self.id = id
        self.displayName = displayName
        self.subjectSummary = subjectSummary
        self.teamIdentifier = teamIdentifier
        self.serialNumber = serialNumber
        self.expirationDate = expirationDate
        self.passwordCredentialKey = passwordCredentialKey
        self.p12RelativePath = p12RelativePath
    }

    public var isExpired: Bool {
        guard let expirationDate else { return false }
        return expirationDate < .now
    }
}
