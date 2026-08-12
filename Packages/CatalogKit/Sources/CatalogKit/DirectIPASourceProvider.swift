import Foundation
import SideforgeCore

/// The one `SourceProvider` with no feed to parse: the source's `feedURL` *is* the download —
/// spec item 20's "Direct IPA" import. Sideforge does not assume a bundle identifier here; that
/// only becomes known once the IPA is actually downloaded and inspected (`IPAManifest`).
public struct DirectIPASourceProvider: SourceProvider {
    public let sourceKind: CatalogSource.Kind = .directIPA

    public init() {}

    public func fetchApps(from source: CatalogSource) async throws -> [CatalogApp] {
        guard let feedURL = source.feedURL else {
            throw SourceProviderError(
                userFacingMessage: "This source doesn't have a download URL configured.",
                technicalDetail: "CatalogSource.feedURL was nil for direct IPA source \(source.id)"
            )
        }

        let name = feedURL.deletingPathExtension().lastPathComponent
        return [
            CatalogApp(
                id: "\(source.id).\(feedURL.absoluteString)",
                name: name.isEmpty ? "Imported App" : name,
                downloadURL: feedURL,
                source: source
            )
        ]
    }
}
