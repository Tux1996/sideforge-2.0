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
}
