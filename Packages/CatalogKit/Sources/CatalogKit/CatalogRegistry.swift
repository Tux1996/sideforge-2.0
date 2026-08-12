import Foundation
import SideforgeCore

/// Routes a `CatalogSource` to the `SourceProvider` that knows how to fetch it. This is the one
/// place that knows providers exist at all — everything downstream works with `CatalogApp`.
public actor CatalogRegistry {
    private var providers: [CatalogSource.Kind: SourceProvider]

    public init(providers: [SourceProvider]) {
        self.providers = Dictionary(uniqueKeysWithValues: providers.map { ($0.sourceKind, $0) })
    }

    public func apps(for source: CatalogSource) async throws -> [CatalogApp] {
        guard let provider = providers[source.kind] else {
            throw SourceProviderError(
                userFacingMessage: "Sideforge doesn't know how to read \(source.kind.rawValue) sources yet.",
                technicalDetail: "No SourceProvider registered for CatalogSource.Kind.\(source.kind)"
            )
        }
        return try await provider.fetchApps(from: source)
    }
}
