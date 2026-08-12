import Foundation

/// A signed, verified IPA ready to hand off to an `AppInstaller`. `SigningPipeline` (Phase 2)
/// produces these only after `SignatureVerification.isValid` comes back true — nothing earlier
/// in the pipeline can construct one.
public struct SignedPackage: Sendable, Hashable {
    public var ipaURL: URL
    public var sha256: String
    public var bundleIdentifier: String
    public var version: String
    public var displayName: String

    public init(
        ipaURL: URL,
        sha256: String,
        bundleIdentifier: String,
        version: String,
        displayName: String
    ) {
        self.ipaURL = ipaURL
        self.sha256 = sha256
        self.bundleIdentifier = bundleIdentifier
        self.version = version
        self.displayName = displayName
    }
}
