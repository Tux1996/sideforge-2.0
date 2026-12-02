import Foundation
import SideforgeCore
import Testing
@testable import CatalogKit

@Suite struct CatalogAppGroupTests {
    private let first = CatalogSource(id: "one", name: "One", kind: .altSource, trust: .unverified)
    private let second = CatalogSource(id: "two", name: "Two", kind: .altSource, trust: .unverified)

    private func app(
        _ id: String,
        name: String = "Tube",
        bundleID: String? = "com.example.tube",
        version: String?,
        source: CatalogSource? = nil
    ) -> CatalogApp {
        CatalogApp(
            id: id,
            name: name,
            bundleIdentifier: bundleID,
            version: version,
            downloadURL: URL(string: "https://example.com/\(id).ipa")!,
            source: source ?? first
        )
    }

    @Test func buildsOfOneAppCollapseWithTheNewestInFront() {
        let groups = CatalogAppGroup.grouping([
            app("a", version: "19.9"),
            app("b", version: "19.21.3"),
            app("c", version: "19.10"),
        ])
        #expect(groups.count == 1)
        #expect(groups[0].latest.id == "b")
        #expect(groups[0].versions.map(\.id) == ["b", "c", "a"])
        #expect(groups[0].olderCount == 2)
    }

    @Test func differentNameBundleOrSourceStaysSeparate() {
        let groups = CatalogAppGroup.grouping([
            app("a", version: "1"),
            app("b", name: "Tube Enhanced", version: "2"),
            app("c", bundleID: "com.example.other", version: "3"),
            app("d", version: "4", source: second),
        ])
        #expect(groups.map(\.id) == ["a", "b", "c", "d"])
    }

    @Test func caseAndSurroundingSpaceDoNotSplitAGroup() {
        let groups = CatalogAppGroup.grouping([
            app("a", name: "Tube", bundleID: "com.Example.Tube", version: "1"),
            app("b", name: " TUBE ", version: "2"),
        ])
        #expect(groups.map(\.id) == ["b"])
    }

    @Test func entriesWithoutABundleIdentifierAreNeverGrouped() {
        let groups = CatalogAppGroup.grouping([
            app("a", bundleID: nil, version: "1"),
            app("b", bundleID: nil, version: "2"),
            app("c", bundleID: "", version: "3"),
        ])
        #expect(groups.count == 3)
    }

    @Test func groupsKeepFirstAppearanceOrderAndTiesKeepFeedOrder() {
        let groups = CatalogAppGroup.grouping([
            app("none", version: nil),
            app("x", name: "Other", version: "1"),
            app("same-1", version: "2.0"),
            app("same-2", version: "2.0"),
        ])
        #expect(groups.map(\.id) == ["same-1", "x"])
        #expect(groups[0].versions.map(\.id) == ["same-1", "same-2", "none"])
    }
}
