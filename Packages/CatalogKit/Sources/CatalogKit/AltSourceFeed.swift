import Foundation
import SideforgeCore

/// AltStore's AltSource JSON feed format — verified live against real feeds
/// (`AltSourceio/AltSource`, `Randomblock1/altstore`) before implementing, not assumed. Top
/// level is `{name, identifier, apps: [...]}`; this only decodes `apps`, since a source's own
/// display `name` already comes from however the user added it (`CatalogSource.name`).
struct AltSourceFeed: Decodable {
    let apps: [AltSourceApp]

    private enum CodingKeys: String, CodingKey {
        case apps
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        apps = try container.decode(LenientArray<AltSourceApp>.self, forKey: .apps).elements
    }
}

/// One app entry. Version info is declared two different ways across real-world feeds — a
/// `versions` array (the current, documented AltSource format; first entry is "latest" per its
/// own spec) or flat fields directly on the app object (still widely used by older/simpler
/// sources) — confirmed both are genuinely in use, so this accepts either.
struct AltSourceApp: Decodable {
    let name: String
    let bundleIdentifier: String
    let developerName: String?
    let subtitle: String?
    let localizedDescription: String?
    let iconURL: URL?
    let screenshotURLs: [URL]
    let version: String?
    let versionDescription: String?
    let downloadURL: URL?
    let size: Int64?
    let minOSVersion: String?

    private enum CodingKeys: String, CodingKey {
        case name, bundleIdentifier, developerName, subtitle, localizedDescription, iconURL, screenshotURLs
        case versions, version, versionDescription, downloadURL, size, minOSVersion
    }

    /// Real feeds observed using two different key names for a version entry's release notes —
    /// AltStore's own docs say `versionDescription`, but a real, live source (`apps.sidestore.io`)
    /// uses `localizedDescription` inside each `versions[]` entry instead. Accepts either rather
    /// than assuming the documented name is the only one actually in use.
    private struct VersionEntry: Decodable {
        let version: String?
        let downloadURL: URL
        let size: Int64?
        let minOSVersion: String?
        let description: String?

        private enum CodingKeys: String, CodingKey {
            case version, downloadURL, size, minOSVersion, versionDescription, localizedDescription
        }

        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            version = try container.decodeIfPresent(String.self, forKey: .version)
            downloadURL = try container.decode(URL.self, forKey: .downloadURL)
            size = try container.decodeIfPresent(Int64.self, forKey: .size)
            minOSVersion = try container.decodeIfPresent(String.self, forKey: .minOSVersion)
            description =
                try container.decodeIfPresent(String.self, forKey: .versionDescription)
                    ?? container.decodeIfPresent(String.self, forKey: .localizedDescription)
        }
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        name = try container.decode(String.self, forKey: .name)
        bundleIdentifier = try container.decode(String.self, forKey: .bundleIdentifier)
        developerName = try container.decodeIfPresent(String.self, forKey: .developerName)
        subtitle = try container.decodeIfPresent(String.self, forKey: .subtitle)
        localizedDescription = try container.decodeIfPresent(String.self, forKey: .localizedDescription)
        iconURL = try container.decodeIfPresent(URL.self, forKey: .iconURL)
        screenshotURLs = try container.decodeIfPresent([URL].self, forKey: .screenshotURLs) ?? []

        if let latest = try container.decodeIfPresent(LenientArray<VersionEntry>.self, forKey: .versions)?.elements.first {
            version = latest.version
            versionDescription = latest.description
            downloadURL = latest.downloadURL
            size = latest.size
            minOSVersion = latest.minOSVersion
        } else {
            version = try container.decodeIfPresent(String.self, forKey: .version)
            versionDescription = try container.decodeIfPresent(String.self, forKey: .versionDescription)
            downloadURL = try container.decodeIfPresent(URL.self, forKey: .downloadURL)
            size = try container.decodeIfPresent(Int64.self, forKey: .size)
            minOSVersion = try container.decodeIfPresent(String.self, forKey: .minOSVersion)
        }
    }

    /// `nil` when there's no usable download URL — the one field `CatalogApp` genuinely can't do
    /// without. The caller (`AltSourceProvider`/`SideforgeSourceProvider`) drops `nil`s rather
    /// than failing the whole feed over one app with no version info at all.
    func asCatalogApp(source: CatalogSource) -> CatalogApp? {
        guard let downloadURL else { return nil }
        return CatalogApp(
            id: "\(source.id).\(bundleIdentifier)",
            name: name,
            developerName: developerName,
            bundleIdentifier: bundleIdentifier,
            version: version,
            iconURL: iconURL,
            screenshotURLs: screenshotURLs,
            summary: localizedDescription ?? subtitle,
            releaseNotes: versionDescription,
            downloadURL: downloadURL,
            declaredSizeInBytes: size,
            minimumOSVersion: minOSVersion,
            source: source
        )
    }
}
