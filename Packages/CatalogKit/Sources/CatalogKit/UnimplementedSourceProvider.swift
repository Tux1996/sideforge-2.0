import Foundation
import SideforgeCore

/// Feed parsing for AltSource, GitHub Releases, and Sideforge Source feeds is Phase 5 work
/// (ROADMAP.md) — real HTTP/JSON parsing against live feed formats, not something worth
/// stubbing out convincingly before then. This throws clearly rather than returning an empty
/// list, so a caller can't mistake "not implemented" for "this source has no apps."
public struct UnimplementedSourceProvider: SourceProvider {
    public let sourceKind: CatalogSource.Kind

    public init(sourceKind: CatalogSource.Kind) {
        self.sourceKind = sourceKind
    }

    public func fetchApps(from source: CatalogSource) async throws -> [CatalogApp] {
        throw SourceProviderError(
            userFacingMessage: "\(sourceKind.rawValue.capitalized) sources aren't supported yet.",
            technicalDetail: "No SourceProvider implementation for \(sourceKind) (Phase 5 work — see ROADMAP.md)."
        )
    }
}
