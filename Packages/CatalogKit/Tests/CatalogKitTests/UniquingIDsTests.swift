import Foundation
import SideforgeCore
import Testing

@testable import CatalogKit

struct UniquingIDsTests {
    @Test func repeatedIDsGetSuffixesAndTheFirstKeepsItsOwn() {
        let source = CatalogSource(id: "s", name: "S", kind: .altSource, feedURL: nil, trust: .unverified)
        let apps = ["s.a", "s.a", "s.b", "s.a"].enumerated().map { index, id in
            CatalogApp(id: id, name: "App \(index)", downloadURL: URL(string: "https://example.com/\(index).ipa")!, source: source)
        }

        let unique = apps.uniquingIDs()

        #expect(unique.map(\.id) == ["s.a", "s.a#2", "s.b", "s.a#3"])
        #expect(unique.map(\.name) == apps.map(\.name))
        #expect(unique.map(\.downloadURL) == apps.map(\.downloadURL))
    }
}
