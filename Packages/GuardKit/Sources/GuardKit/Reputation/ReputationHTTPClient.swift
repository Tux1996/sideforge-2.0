import Foundation

/// The network seam `VirusTotalReputationProvider`/`PrivateServerAnalysisProvider` go through
/// instead of calling `URLSession.shared` directly, so tests can substitute fixed fixture
/// responses — the same DI pattern `CatalogKit.HTTPClient` already uses for its source
/// providers. A distinct type rather than reusing `CatalogKit.HTTPClient` directly: GuardKit
/// doesn't depend on CatalogKit (see ARCHITECTURE.md's dependency graph — they're siblings, both
/// depending only on `SideforgeCore`), and a shared protocol name in both modules would create
/// an ambiguous-reference risk in any file that imports both (the composition root does).
///
/// Uses `URLRequest`, not just a bare `URL`, because a reputation lookup needs to set an API-key
/// header — `CatalogKit.HTTPClient`'s feeds never needed that.
public protocol ReputationHTTPClient: Sendable {
    func data(for request: URLRequest) async throws -> (Data, URLResponse)
}

extension URLSession: ReputationHTTPClient {}
