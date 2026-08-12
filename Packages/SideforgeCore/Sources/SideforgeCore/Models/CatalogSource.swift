import Foundation

/// A provider of catalog apps — an AltStore-compatible source, a GitHub repo exposing IPA
/// releases, a signed Sideforge Source, or the synthetic "Local" source used for direct
/// file imports. `CatalogKit`'s `SourceProvider` implementations produce these; the UI never
/// needs to know which kind of feed a source actually is.
public struct CatalogSource: Identifiable, Codable, Sendable, Hashable {
    public enum Kind: String, Codable, Sendable {
        case altSource
        case gitHubReleases
        case directIPA
        case localImport
        case sideforgeSource

        public var displayName: String {
            switch self {
            case .altSource: "AltSource"
            case .gitHubReleases: "GitHub Releases"
            case .directIPA: "Direct IPA"
            case .localImport: "Local Import"
            case .sideforgeSource: "Sideforge Source"
            }
        }
    }

    public let id: String
    public var name: String
    public var kind: Kind
    public var feedURL: URL?
    public var trust: SourceTrust
    public var iconURL: URL?
    public var lastRefreshedAt: Date?
    /// The publisher's Ed25519 public key (base64), trust-on-first-use — the user pastes this
    /// when adding a `.sideforgeSource`, the same "known_hosts" model SSH uses, rather than
    /// auto-fetching a key from the same host being verified (which would provide no real trust
    /// elevation). `nil` for every other `Kind`, and for a `.sideforgeSource` the user hasn't
    /// supplied a key for — verification simply can't run without one.
    public var publisherPublicKeyBase64: String?

    public init(
        id: String,
        name: String,
        kind: Kind,
        feedURL: URL? = nil,
        trust: SourceTrust,
        iconURL: URL? = nil,
        lastRefreshedAt: Date? = nil,
        publisherPublicKeyBase64: String? = nil
    ) {
        self.id = id
        self.name = name
        self.kind = kind
        self.feedURL = feedURL
        self.trust = trust
        self.iconURL = iconURL
        self.lastRefreshedAt = lastRefreshedAt
        self.publisherPublicKeyBase64 = publisherPublicKeyBase64
    }

    /// The synthetic source every directly-imported (Files/share-sheet) IPA belongs to.
    public static let localImports = CatalogSource(
        id: "com.sideforge.source.local-imports",
        name: "Local Imports",
        kind: .localImport,
        trust: .local
    )
}
