import Foundation

/// What signing produced. `signedSHA256` is `nil` when `signedApplicationURL` still points at an
/// unpacked `.app` bundle rather than a repackaged `.ipa` — repackaging and hashing the final
/// archive is `SigningPipeline`'s job (Phase 2); `AppSigningEngine` only signs what it's handed.
public struct SigningResult: Sendable, Hashable {
    public var signedApplicationURL: URL
    public var signedSHA256: String?
    public var signedAt: Date
    public var warnings: [String]

    public init(
        signedApplicationURL: URL,
        signedSHA256: String?,
        signedAt: Date = .now,
        warnings: [String] = []
    ) {
        self.signedApplicationURL = signedApplicationURL
        self.signedSHA256 = signedSHA256
        self.signedAt = signedAt
        self.warnings = warnings
    }
}
