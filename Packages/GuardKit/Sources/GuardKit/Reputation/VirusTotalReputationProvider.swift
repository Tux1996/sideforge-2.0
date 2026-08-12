import Foundation
import SideforgeCore

/// The real, hash-only-by-default `ReputationProvider` — VirusTotal's public API v3
/// (`GET /api/v3/files/{sha256}`) reports what other engines have said about a hash without
/// ever uploading the file itself, which is exactly "hash-only by default" from ROADMAP.md's
/// Phase 7 wording. Ships no API key of its own — every request uses a key the user supplies
/// (free tier) via Settings, stored through `VaultKit.SecureCredentialStore`, never hardcoded or
/// bundled. Deep upload (posting the actual binary for full analysis) is deliberately not
/// implemented this phase — see ROADMAP.md's Phase 7 notes.
public struct VirusTotalReputationProvider: ReputationProvider {
    public let name = "VirusTotal"

    private let httpClient: ReputationHTTPClient
    private let apiKeyProvider: @Sendable () async throws -> String

    /// `apiKeyProvider` is a closure, not a plain `String`, so the key is only ever read from
    /// the Keychain at the moment of an actual lookup — this type never holds a copy of it
    /// longer than one call needs.
    public init(httpClient: ReputationHTTPClient = URLSession.shared, apiKeyProvider: @escaping @Sendable () async throws -> String) {
        self.httpClient = httpClient
        self.apiKeyProvider = apiKeyProvider
    }

    public func lookupReputation(sha256: String) async throws -> ReputationResult? {
        guard let url = URL(string: "https://www.virustotal.com/api/v3/files/\(sha256)") else { return nil }
        var request = URLRequest(url: url)
        request.setValue(try await apiKeyProvider(), forHTTPHeaderField: "x-apikey")

        let (data, response) = try await httpClient.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse else {
            throw ReputationLookupError(userFacingMessage: "VirusTotal returned an unexpected response.", technicalDetail: nil)
        }

        // No record of this hash — a normal, common outcome, not an error.
        if httpResponse.statusCode == 404 { return nil }

        guard (200..<300).contains(httpResponse.statusCode) else {
            let message = httpResponse.statusCode == 401
                ? "VirusTotal rejected the configured API key — check it in Settings."
                : "Couldn't reach VirusTotal."
            throw ReputationLookupError(userFacingMessage: message, technicalDetail: "HTTP \(httpResponse.statusCode)")
        }

        let decoded: FileResponse
        do {
            decoded = try JSONDecoder().decode(FileResponse.self, from: data)
        } catch {
            throw ReputationLookupError(userFacingMessage: "VirusTotal's response couldn't be read.", technicalDetail: String(describing: error))
        }

        let stats = decoded.data.attributes.lastAnalysisStats
        return ReputationResult(
            providerName: name,
            detectionCount: stats.malicious + stats.suspicious,
            totalEngines: stats.malicious + stats.suspicious + stats.undetected + stats.harmless + stats.timeout,
            permalink: URL(string: "https://www.virustotal.com/gui/file/\(sha256)")
        )
    }

    private struct FileResponse: Decodable {
        struct Data: Decodable {
            let attributes: Attributes
        }
        struct Attributes: Decodable {
            let lastAnalysisStats: Stats
            private enum CodingKeys: String, CodingKey {
                case lastAnalysisStats = "last_analysis_stats"
            }
        }
        struct Stats: Decodable {
            let malicious: Int
            let suspicious: Int
            let undetected: Int
            let harmless: Int
            let timeout: Int
        }
        let data: Data
    }
}

private struct ReputationLookupError: SideforgeError {
    let userFacingMessage: String
    let technicalDetail: String?
}
