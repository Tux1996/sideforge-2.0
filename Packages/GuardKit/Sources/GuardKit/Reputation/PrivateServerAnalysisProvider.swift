import Foundation
import SideforgeCore

/// A user-configured, self-hosted `ReputationProvider` — the "optional private-server deep
/// analysis" ROADMAP.md's Phase 7 names, kept on the same hash-only contract as
/// `VirusTotalReputationProvider` rather than as a separate system (see that type's doc comment
/// for why "never silent" should mean the same thing regardless of backend). There's no existing
/// third-party private-analysis-server API to match, so this defines Sideforge's own minimal
/// contract: `GET {baseURL}/reputation/{sha256}` returning
/// `{"detectionCount": Int, "totalEngines": Int, "permalink": String?}`. A server implementing
/// that shape works; nothing else is assumed about how it's built. Off/unconfigured by default —
/// `AppDependencies` only constructs this when the user has entered a base URL in Settings.
public struct PrivateServerAnalysisProvider: ReputationProvider {
    public let name: String
    private let baseURL: URL
    private let httpClient: ReputationHTTPClient

    public init(name: String = "Private Server", baseURL: URL, httpClient: ReputationHTTPClient = URLSession.shared) {
        self.name = name
        self.baseURL = baseURL
        self.httpClient = httpClient
    }

    public func lookupReputation(sha256: String) async throws -> ReputationResult? {
        let url = baseURL.appendingPathComponent("reputation").appendingPathComponent(sha256)
        let (data, response) = try await httpClient.data(for: URLRequest(url: url))

        guard let httpResponse = response as? HTTPURLResponse else {
            throw PrivateServerLookupError(userFacingMessage: "\(name) returned an unexpected response.", technicalDetail: nil)
        }
        if httpResponse.statusCode == 404 { return nil }
        guard (200..<300).contains(httpResponse.statusCode) else {
            throw PrivateServerLookupError(userFacingMessage: "Couldn't reach \(name).", technicalDetail: "HTTP \(httpResponse.statusCode)")
        }

        let decoded: LookupResponse
        do {
            decoded = try JSONDecoder().decode(LookupResponse.self, from: data)
        } catch {
            throw PrivateServerLookupError(userFacingMessage: "\(name)'s response couldn't be read.", technicalDetail: String(describing: error))
        }

        return ReputationResult(
            providerName: name,
            detectionCount: decoded.detectionCount,
            totalEngines: decoded.totalEngines,
            permalink: decoded.permalink.flatMap(URL.init(string:))
        )
    }

    private struct LookupResponse: Decodable {
        let detectionCount: Int
        let totalEngines: Int
        let permalink: String?
    }
}

private struct PrivateServerLookupError: SideforgeError {
    let userFacingMessage: String
    let technicalDetail: String?
}
