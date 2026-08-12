import Foundation
import SideforgeCore

/// Builds Apple's documented OTA install manifest — the plist `itms-services://
/// ?action=download-manifest&url=...` fetches to learn where the `.ipa` actually is and what
/// it's for. Real `Codable`-backed plist construction, not string templating.
public enum OTAManifest {
    public struct Failure: SideforgeError {
        public let userFacingMessage: String
        public let technicalDetail: String?
    }

    private struct Asset: Encodable {
        let kind: String
        let url: String
    }

    private struct Metadata: Encodable {
        let bundleIdentifier: String
        let bundleVersion: String
        let kind: String
        let title: String

        enum CodingKeys: String, CodingKey {
            case bundleIdentifier = "bundle-identifier"
            case bundleVersion = "bundle-version"
            case kind
            case title
        }
    }

    private struct Item: Encodable {
        let assets: [Asset]
        let metadata: Metadata
    }

    private struct Manifest: Encodable {
        let items: [Item]
    }

    public static func makeManifest(
        ipaURL: URL,
        bundleIdentifier: String,
        bundleVersion: String,
        title: String
    ) throws -> Data {
        let manifest = Manifest(items: [
            Item(
                assets: [Asset(kind: "software-package", url: ipaURL.absoluteString)],
                metadata: Metadata(bundleIdentifier: bundleIdentifier, bundleVersion: bundleVersion, kind: "software", title: title)
            )
        ])

        let encoder = PropertyListEncoder()
        encoder.outputFormat = .xml
        do {
            return try encoder.encode(manifest)
        } catch {
            throw Failure(userFacingMessage: "Couldn't build the installer manifest.", technicalDetail: String(describing: error))
        }
    }
}
