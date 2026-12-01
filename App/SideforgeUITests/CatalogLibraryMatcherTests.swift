import Foundation
import SideforgeCore
import Testing

@testable import SideforgeUI

struct CatalogLibraryMatcherTests {
    private func app(name: String = "Apollo", bundleID: String? = nil, version: String? = "1.2") -> CatalogApp {
        let source = CatalogSource(id: "s", name: "S", kind: .altSource, feedURL: nil, trust: .community)
        return CatalogApp(id: name, name: name, bundleIdentifier: bundleID, version: version, downloadURL: URL(string: "https://e.com/a.ipa")!, source: source)
    }

    private let apollo: [(name: String, bundleIdentifier: String, version: String?)] = [("Apollo", "com.example.apollo", "1.2")]

    @Test func appNotInLibraryIsNotInLibrary() {
        #expect(CatalogLibraryMatcher.status(for: app(name: "Delta"), in: apollo) == .notInLibrary)
    }

    @Test func matchesByBundleIdentifierWhenTheCatalogDeclaresOne() {
        #expect(CatalogLibraryMatcher.status(for: app(name: "Renamed", bundleID: "com.example.apollo"), in: apollo) == .inLibrary)
    }

    @Test func fallsBackToCaseInsensitiveNameWithoutABundleIdentifier() {
        #expect(CatalogLibraryMatcher.status(for: app(name: "apollo"), in: apollo) == .inLibrary)
    }

    @Test func flagsAnUpdateOnlyWhenTheCatalogVersionIsActuallyNewer() {
        #expect(CatalogLibraryMatcher.status(for: app(version: "1.10"), in: apollo) == .updateAvailable(newVersion: "1.10"))
        #expect(CatalogLibraryMatcher.status(for: app(version: "v1.2.0"), in: apollo) == .inLibrary)
        #expect(CatalogLibraryMatcher.status(for: app(version: "1.1"), in: apollo) == .inLibrary)
    }

    @Test func missingVersionsNeverClaimAnUpdate() {
        #expect(CatalogLibraryMatcher.status(for: app(version: nil), in: apollo) == .inLibrary)
    }
}
