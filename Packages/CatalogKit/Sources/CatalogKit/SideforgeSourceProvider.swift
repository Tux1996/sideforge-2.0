import Foundation
import SideforgeCore

/// Fetches and parses a Sideforge Source feed — spec item 20's last format. Real signature
/// verification (`verifySource`) is a separate call from `fetchApps`, not folded into it:
/// `fetchApps` only needs to succeed at listing apps, while verification is a source-level trust
/// question the UI (`SourcesView`/`AddSourceSheet`) decides what to do with — never auto-jumping
/// a source's `SourceTrust` past `.verifiedCommunity` on a match, never auto-downgrading on a
/// mismatch (see `SourceVerificationStatus`'s doc comment).
public struct SideforgeSourceProvider: SourceProvider {
    public let sourceKind: CatalogSource.Kind = .sideforgeSource

    private let httpClient: HTTPClient

    public init(httpClient: HTTPClient = URLSession.shared) {
        self.httpClient = httpClient
    }

    public func fetchApps(from source: CatalogSource) async throws -> [CatalogApp] {
        let data = try await FeedFetcher.fetchData(feedURL: source.feedURL, source: source, httpClient: httpClient)

        let feed: SideforgeSourceFeed
        do {
            feed = try JSONDecoder().decode(SideforgeSourceFeed.self, from: data)
        } catch {
            throw SourceProviderError(
                userFacingMessage: "\"\(source.name)\" doesn't look like a valid Sideforge Source feed.",
                technicalDetail: String(describing: error)
            )
        }

        return feed.apps.compactMap { $0.asCatalogApp(source: source) }.uniquingIDs()
    }

    /// Fetches the feed's raw bytes again (verification must run against exactly what a client
    /// receives, not the re-decoded/re-encoded `SideforgeSourceFeed`) plus the sibling `<feedURL>
    /// .sig` resource, and checks it against `source.publisherPublicKeyBase64`. A missing `.sig`
    /// (404) is treated as "no signature," not a fetch error — most sources simply won't have
    /// one, and that's a normal, expected state, not a failure.
    public func verifySource(_ source: CatalogSource) async -> SourceVerificationStatus {
        guard source.kind == .sideforgeSource else { return .notApplicable }
        guard let feedURL = source.feedURL, let publisherPublicKeyBase64 = source.publisherPublicKeyBase64 else {
            return .missingSignature
        }

        guard let feedData = try? await FeedFetcher.fetchData(feedURL: feedURL, source: source, httpClient: httpClient) else {
            return .missingSignature
        }

        let signatureURL = feedURL.appendingPathExtension("sig")
        guard let (signatureData, response) = try? await httpClient.data(from: signatureURL),
              let httpResponse = response as? HTTPURLResponse, (200..<300).contains(httpResponse.statusCode),
              let signatureBase64 = String(data: signatureData, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines)
        else {
            return .missingSignature
        }

        switch SideforgeSourceVerifier.verify(feedBytes: feedData, signatureBase64: signatureBase64, publicKeyBase64: publisherPublicKeyBase64) {
        case .verified: return .verified
        case .invalid: return .signatureMismatch
        case .missing: return .missingSignature
        }
    }
}
