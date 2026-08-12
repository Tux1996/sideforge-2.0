import Foundation

/// Where an IPA came from and what it looked like at each stage. Original and signed hashes
/// are kept as distinct, unambiguously-named fields on purpose — see spec item 13, "never
/// confuse them."
public struct ProvenanceRecord: Codable, Sendable, Hashable {
    public struct Origin: Codable, Sendable, Hashable {
        public var sourceID: String?
        public var downloadURL: URL?
        public var downloadedAt: Date?
        public var originalBundleIdentifier: String?
        public var originalVersion: String?
    }

    public struct SigningProvenance: Codable, Sendable, Hashable {
        public var signingIdentityName: String
        public var provisioningProfileName: String?
        public var signedAt: Date
        public var sideforgeVersion: String
        public var signingConfigurationDescription: String
    }

    public var originalSHA256: String
    public var origin: Origin
    public var signedSHA256: String?
    public var signing: SigningProvenance?

    public init(
        originalSHA256: String,
        origin: Origin,
        signedSHA256: String? = nil,
        signing: SigningProvenance? = nil
    ) {
        self.originalSHA256 = originalSHA256
        self.origin = origin
        self.signedSHA256 = signedSHA256
        self.signing = signing
    }
}
