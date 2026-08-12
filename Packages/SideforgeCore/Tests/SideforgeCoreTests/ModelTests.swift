import Foundation
import Testing

@testable import SideforgeCore

struct PipelineStateTests {
    @Test func onlyInstalledAndFailedAreTerminal() {
        for state in PipelineState.allCases {
            let expected = state == .installed || state == .failed
            #expect(state.isTerminal == expected)
        }
    }
}

struct IPAManifestTests {
    @Test func deviceFamilyOptionSetCombines() {
        let universal: IPAManifest.DeviceFamily = [.iPhone, .iPad]
        #expect(universal.contains(.iPhone))
        #expect(universal.contains(.iPad))
        #expect(!IPAManifest.DeviceFamily.iPhone.contains(.iPad))
    }
}

struct LibraryEntryTests {
    @Test func hasUpdateAvailableComparesVersionStrings() {
        let upToDate = LibraryEntry(
            id: "com.example.apollo",
            name: "Apollo",
            bundleIdentifier: "com.example.apollo",
            installedVersion: "1.18",
            availableVersion: "1.18"
        )
        #expect(!upToDate.hasUpdateAvailable)

        let stale = LibraryEntry(
            id: "com.example.apollo",
            name: "Apollo",
            bundleIdentifier: "com.example.apollo",
            installedVersion: "1.18",
            availableVersion: "1.19"
        )
        #expect(stale.hasUpdateAvailable)

        let unknown = LibraryEntry(
            id: "com.example.apollo",
            name: "Apollo",
            bundleIdentifier: "com.example.apollo"
        )
        #expect(!unknown.hasUpdateAvailable)
    }
}
