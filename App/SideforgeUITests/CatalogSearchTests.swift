import Foundation
import SideforgeCore
import Testing

@testable import SideforgeUI

struct CatalogSearchTests {
    private func app(_ name: String, developer: String? = nil, bundle: String? = nil, source: String = "Source") -> CatalogApp {
        CatalogApp(
            id: UUID().uuidString,
            name: name,
            developerName: developer,
            bundleIdentifier: bundle,
            downloadURL: URL(string: "https://example.com/a.ipa")!,
            source: CatalogSource(id: source, name: source, kind: .altSource, feedURL: nil, trust: .unverified)
        )
    }

    @Test func ranksExactThenPrefixThenNameThenElsewhere() {
        let index = CatalogSearchIndex(apps: [
            app("Player", developer: "Delta Team"),
            app("My Delta Skin"),
            app("Delta Beta"),
            app("Delta"),
        ])

        #expect(index.results(for: "delta").map(\.name) == ["Delta", "Delta Beta", "My Delta Skin", "Player"])
    }

    @Test func everyWordMustMatchButMayMatchDifferentFields() {
        let index = CatalogSearchIndex(apps: [
            app("YouTube Reborn", developer: "arichorn"),
            app("YouTube Music"),
        ])

        #expect(index.results(for: "tube reborn").map(\.name) == ["YouTube Reborn"])
        #expect(index.results(for: "youtube arichorn").map(\.name) == ["YouTube Reborn"])
        #expect(index.results(for: "youtube nothing").isEmpty)
    }

    @Test func ignoresCaseAndAccentsAndSearchesSourceAndBundleID() {
        let index = CatalogSearchIndex(apps: [
            app("Pokémon", bundle: "com.example.poke", source: "Build Store"),
            app("Other"),
        ])

        #expect(index.results(for: "POKEMON").map(\.name) == ["Pokémon"])
        #expect(index.results(for: "com.example.poke").map(\.name) == ["Pokémon"])
        #expect(index.results(for: "build store").map(\.name) == ["Pokémon"])
    }

    @Test func blankQueryReturnsEverythingInOrder() {
        let index = CatalogSearchIndex(apps: [app("B"), app("A")])
        #expect(index.results(for: "   ").map(\.name) == ["B", "A"])
    }
}
