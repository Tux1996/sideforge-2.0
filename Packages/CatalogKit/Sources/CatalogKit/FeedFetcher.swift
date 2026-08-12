import Foundation
import SideforgeCore

/// The fetch-and-validate-HTTP-status step every JSON-feed-based `SourceProvider`
/// (`AltSourceProvider`, `SideforgeSourceProvider`) needs identically — pulled out once rather
/// than duplicated, since only the decode step after this differs between them.
enum FeedFetcher {
    static func fetchData(feedURL: URL?, source: CatalogSource, httpClient: HTTPClient) async throws -> Data {
        guard let feedURL else {
            throw SourceProviderError(
                userFacingMessage: "This source doesn't have a feed URL configured.",
                technicalDetail: "CatalogSource.feedURL was nil for \(source.id)"
            )
        }

        do {
            let (data, response) = try await httpClient.data(from: feedURL)
            guard let httpResponse = response as? HTTPURLResponse, (200..<300).contains(httpResponse.statusCode) else {
                let statusCode = (response as? HTTPURLResponse)?.statusCode
                throw SourceProviderError(
                    userFacingMessage: "Couldn't reach \"\(source.name)\".",
                    technicalDetail: "Unexpected HTTP status\(statusCode.map { " \($0)" } ?? "") fetching \(feedURL.absoluteString)"
                )
            }
            return data
        } catch let error as SourceProviderError {
            throw error
        } catch {
            throw SourceProviderError(
                userFacingMessage: "Couldn't reach \"\(source.name)\".",
                technicalDetail: String(describing: error)
            )
        }
    }
}
