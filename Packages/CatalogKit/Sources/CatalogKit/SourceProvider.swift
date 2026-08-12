import Foundation
import SideforgeCore

/// Normalizes one kind of catalog feed (AltSource, GitHub Releases, a direct IPA URL, or a
/// Sideforge Source) into `CatalogApp`s — spec item 20. `SideforgeUI` only ever renders
/// `CatalogApp`; it never branches on which provider produced one.
public protocol SourceProvider: Sendable {
    var sourceKind: CatalogSource.Kind { get }
    func fetchApps(from source: CatalogSource) async throws -> [CatalogApp]
}

public struct SourceProviderError: SideforgeError {
    public let userFacingMessage: String
    public let technicalDetail: String?
}
