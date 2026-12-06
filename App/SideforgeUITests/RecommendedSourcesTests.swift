import CatalogKit
import Foundation
import SideforgeCore
import Testing
@testable import SideforgeUI

@Suite struct RecommendedSourcesTests {
    private let everything = RecommendedSources.all + RecommendedSources.appdbPublic

    /// Adding a source replaces whatever has the same id, so a repeated id would silently drop one.
    @Test func idsAreUnique() {
        #expect(Set(everything.map(\.id)).count == everything.count)
    }

    @Test func feedsAreDistinctHTTPSAddresses() {
        #expect(everything.allSatisfy { $0.feedURL?.scheme == "https" })
        #expect(Set(everything.compactMap { $0.feedURL?.absoluteString }).count == everything.count)
    }

    /// Being on a built-in list is not verification.
    @Test func everythingStartsUnverified() {
        #expect(everything.allSatisfy { $0.trust == .unverified })
    }

    private actor InMemorySources: SourceRepository {
        private(set) var stored: [CatalogSource]
        private(set) var addCalls = 0
        init(_ stored: [CatalogSource] = []) { self.stored = stored }
        func sources() async throws -> [CatalogSource] { stored }
        func addSource(_ source: CatalogSource) async throws {
            addCalls += 1
            stored.removeAll { $0.id == source.id }
            stored.append(source)
        }
        func removeSource(id: String) async throws { stored.removeAll { $0.id == id } }
    }

    @Test func addingLeavesExistingSourcesUntouchedAndCountsOnlyNewOnes() async {
        let mine = RecommendedSources.all[0]
        var changed = mine
        changed.trust = .verifiedCommunity
        let repository = InMemorySources([changed])

        let added = await RecommendedSources.add(RecommendedSources.all, to: repository)

        #expect(added == RecommendedSources.all.count - 1)
        #expect(await repository.addCalls == added)
        let stored = await repository.stored
        #expect(stored.first == changed) // not re-added, so neither moved nor reset
        #expect(stored.count == RecommendedSources.all.count)
    }

    @Test func addingTwiceAddsNothingTheSecondTime() async {
        let repository = InMemorySources()
        _ = await RecommendedSources.add(RecommendedSources.all, to: repository)
        let second = await RecommendedSources.add(RecommendedSources.all, to: repository)
        #expect(second == 0)
    }

    @Test func noticesSayWhatHappened() {
        #expect(RecommendedSources.notice(added: 0, of: 12).contains("already have all 12"))
        #expect(RecommendedSources.notice(added: 9, of: 12).contains("Added 9 sources (3 already there)"))
        #expect(RecommendedSources.notice(added: 1, of: 1).contains("Added 1 source."))
    }
}
