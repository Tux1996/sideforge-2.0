import Foundation
import Testing

@testable import CatalogKit
@testable import SideforgeCore

struct DirectIPASourceProviderTests {
    @Test func producesOneCatalogAppNamedFromTheURL() async throws {
        let source = CatalogSource(
            id: "direct.apollo",
            name: "Apollo Direct Download",
            kind: .directIPA,
            feedURL: URL(string: "https://example.com/releases/Apollo.ipa"),
            trust: .unverified
        )
        let provider = DirectIPASourceProvider()

        let apps = try await provider.fetchApps(from: source)

        #expect(apps.count == 1)
        #expect(apps[0].name == "Apollo")
        #expect(apps[0].downloadURL == source.feedURL)
        #expect(apps[0].bundleIdentifier == nil) // not assumed until the IPA is inspected
    }

    @Test func throwsWhenFeedURLIsMissing() async {
        let source = CatalogSource(id: "direct.broken", name: "Broken", kind: .directIPA, trust: .unverified)
        let provider = DirectIPASourceProvider()

        await #expect(throws: SourceProviderError.self) {
            try await provider.fetchApps(from: source)
        }
    }
}

struct CatalogRegistryTests {
    @Test func routesToTheRegisteredProviderForItsKind() async throws {
        let registry = CatalogRegistry(providers: [
            DirectIPASourceProvider(),
            UnimplementedSourceProvider(sourceKind: .altSource),
        ])
        let source = CatalogSource(
            id: "direct.apollo",
            name: "Apollo",
            kind: .directIPA,
            feedURL: URL(string: "https://example.com/Apollo.ipa"),
            trust: .unverified
        )

        let apps = try await registry.apps(for: source)
        #expect(apps.count == 1)
    }

    @Test func unregisteredKindThrows() async {
        let registry = CatalogRegistry(providers: [DirectIPASourceProvider()])
        let source = CatalogSource(id: "alt.example", name: "Example AltSource", kind: .altSource, trust: .community)

        await #expect(throws: SourceProviderError.self) {
            try await registry.apps(for: source)
        }
    }
}
