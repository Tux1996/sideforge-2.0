import Foundation

/// Minimal typed networking primitive other modules build on top of. Deliberately thin — no
/// caching, retry, or auth policy lives here; `CatalogKit` and `DownloadKit` layer their own
/// policies on top rather than this growing into a general-purpose HTTP client.
public struct APIClient: Sendable {
    public struct Failure: SideforgeError {
        public let userFacingMessage: String
        public let technicalDetail: String?
    }

    private let session: URLSession

    public init(session: URLSession = .shared) {
        self.session = session
    }

    public func fetchJSON<T: Decodable>(
        _ type: T.Type,
        from url: URL,
        decoder: JSONDecoder = JSONDecoder()
    ) async throws -> T {
        let (data, response) = try await session.data(from: url)
        try Self.validate(response, url: url)
        do {
            return try decoder.decode(T.self, from: data)
        } catch {
            throw Failure(
                userFacingMessage: "Couldn't understand the response from \(url.host ?? url.absoluteString).",
                technicalDetail: String(describing: error)
            )
        }
    }

    public func fetchData(from url: URL) async throws -> Data {
        let (data, response) = try await session.data(from: url)
        try Self.validate(response, url: url)
        return data
    }

    private static func validate(_ response: URLResponse, url: URL) throws {
        guard let http = response as? HTTPURLResponse else { return }
        guard (200..<300).contains(http.statusCode) else {
            throw Failure(
                userFacingMessage: "\(url.host ?? "The server") returned an unexpected response (HTTP \(http.statusCode)).",
                technicalDetail: "GET \(url.absoluteString) -> \(http.statusCode)"
            )
        }
    }
}
