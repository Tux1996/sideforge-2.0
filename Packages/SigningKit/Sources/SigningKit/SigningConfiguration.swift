import Foundation

/// Everything an `AppSigningEngine` needs to sign one application. Deliberately carries
/// resolved file-system paths, not `VaultKit` record identifiers — that keeps engines agnostic
/// of how Sideforge stores certificates. Resolving a user's certificate/profile *selection*
/// down to these paths is `SigningPipeline`'s job (Phase 2).
///
/// Fields map directly to spec items 23 (Basic Signing Mode) and 24 (Advanced Signing Mode);
/// the basic/advanced split is a UI concern; the sheet of options is the same struct either way.
public struct SigningConfiguration: Sendable, Hashable {
    // MARK: Signing identity (required unless `isAdHoc`)

    public var p12Path: String
    public var p12Password: String
    public var provisioningProfilePath: String?

    // MARK: Basic options

    public var bundleIdentifierOverride: String?
    public var displayNameOverride: String?

    // MARK: Advanced options

    public var versionOverride: String?
    public var buildNumberOverride: String?
    public var entitlementsFilePath: String?
    public var removeExistingProvisioning: Bool
    public var dylibPathsToInject: [String]
    public var dylibIdentifiersToRemove: [String]
    public var isAdHoc: Bool

    public init(
        p12Path: String = "",
        p12Password: String = "",
        provisioningProfilePath: String? = nil,
        bundleIdentifierOverride: String? = nil,
        displayNameOverride: String? = nil,
        versionOverride: String? = nil,
        buildNumberOverride: String? = nil,
        entitlementsFilePath: String? = nil,
        removeExistingProvisioning: Bool = false,
        dylibPathsToInject: [String] = [],
        dylibIdentifiersToRemove: [String] = [],
        isAdHoc: Bool = false
    ) {
        self.p12Path = p12Path
        self.p12Password = p12Password
        self.provisioningProfilePath = provisioningProfilePath
        self.bundleIdentifierOverride = bundleIdentifierOverride
        self.displayNameOverride = displayNameOverride
        self.versionOverride = versionOverride
        self.buildNumberOverride = buildNumberOverride
        self.entitlementsFilePath = entitlementsFilePath
        self.removeExistingProvisioning = removeExistingProvisioning
        self.dylibPathsToInject = dylibPathsToInject
        self.dylibIdentifiersToRemove = dylibIdentifiersToRemove
        self.isAdHoc = isAdHoc
    }

    /// True when this configuration has enough to actually sign: either ad-hoc, or a p12 path
    /// and password are both present. Doesn't validate the files exist or the password is
    /// correct — that's `AppSigningEngine.sign`'s job.
    public var hasSigningIdentity: Bool {
        isAdHoc || (!p12Path.isEmpty && !p12Password.isEmpty)
    }
}
