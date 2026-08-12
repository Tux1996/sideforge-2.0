import Foundation

/// The one seam every network-fetching `SourceProvider` goes through, instead of calling
/// `URLSession.shared` directly — lets tests substitute real, fixed fixture JSON without a live
/// network call. `URLSession` already satisfies this via its own async API; no wrapper needed.
public protocol HTTPClient: Sendable {
    func data(from url: URL) async throws -> (Data, URLResponse)
}

extension URLSession: HTTPClient {}
