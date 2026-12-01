import Foundation
import Testing

@testable import SideforgeCore

struct PipelineStateTests {
    @Test func onlyInstalledHandedOffAndFailedAreTerminal() {
        for state in PipelineState.allCases {
            let expected = state == .installed || state == .handedOff || state == .failed
            #expect(state.isTerminal == expected)
        }
    }

    @Test func eachRecordKindIsFinishedAtItsOwnLastStep() {
        func record(_ kind: ActivityKind, _ state: PipelineState) -> ActivityRecord {
            ActivityRecord(appName: "App", kind: kind, state: state, statusDescription: "")
        }
        #expect(record(.download, .downloaded).isFinished)
        #expect(!record(.download, .downloading).isFinished)
        #expect(record(.guardScan, .scanComplete).isFinished)
        #expect(record(.signing, .signed).isFinished)
        #expect(!record(.signing, .signing).isFinished)
        #expect(!record(.installation, .installing).isFinished)
        #expect(record(.installation, .handedOff).isFinished)
        #expect(record(.installation, .failed).isFinished)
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
