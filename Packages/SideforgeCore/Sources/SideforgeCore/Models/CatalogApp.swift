import Foundation

/// The normalized shape every catalog entry is reduced to, regardless of whether it came from
/// an AltSource feed, a GitHub release, a direct URL, a local file, or a Sideforge Source.
/// `SideforgeUI` only ever renders this type — never a source-specific payload.
///
/// Bundle identifier is deliberately optional here: per spec, Sideforge does not assume a
/// bundle ID until the IPA itself has been downloaded and inspected. `bundleIdentifier` is
/// filled in from the source's declared metadata when available, but `IPAManifest` (produced
/// after inspection) is the source of truth.
public struct CatalogApp: Identifiable, Codable, Sendable, Hashable {
    public let id: String
    public var name: String
    public var developerName: String?
    public var bundleIdentifier: String?
    public var version: String?
    public var iconURL: URL?
    public var screenshotURLs: [URL]
    public var summary: String?
    public var releaseNotes: String?
    public var downloadURL: URL
    public var declaredSHA256: String?
    public var declaredSizeInBytes: Int64?
    public var minimumOSVersion: String?
    public var source: CatalogSource

    public init(
        id: String,
        name: String,
        developerName: String? = nil,
        bundleIdentifier: String? = nil,
        version: String? = nil,
        iconURL: URL? = nil,
        screenshotURLs: [URL] = [],
        summary: String? = nil,
        releaseNotes: String? = nil,
        downloadURL: URL,
        declaredSHA256: String? = nil,
        declaredSizeInBytes: Int64? = nil,
        minimumOSVersion: String? = nil,
        source: CatalogSource
    ) {
        self.id = id
        self.name = name
        self.developerName = developerName
        self.bundleIdentifier = bundleIdentifier
        self.version = version
        self.iconURL = iconURL
        self.screenshotURLs = screenshotURLs
        self.summary = summary
        self.releaseNotes = releaseNotes
        self.downloadURL = downloadURL
        self.declaredSHA256 = declaredSHA256
        self.declaredSizeInBytes = declaredSizeInBytes
        self.minimumOSVersion = minimumOSVersion
        self.source = source
    }
}
