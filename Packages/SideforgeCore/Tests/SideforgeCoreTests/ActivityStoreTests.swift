import Foundation
import Testing

@testable import SideforgeCore

@MainActor
struct ActivityStoreTests {
    @Test func beginInsertsAtFront() {
        let store = ActivityStore()
        let firstID = store.begin(
            ActivityRecord(appName: "Apollo", kind: .download, state: .queued, statusDescription: "Queued")
        )
        let secondID = store.begin(
            ActivityRecord(appName: "RetroArch", kind: .download, state: .queued, statusDescription: "Queued")
        )

        #expect(store.records.map(\.id) == [secondID, firstID])
    }

    @Test func updateMutatesMatchingRecordOnly() {
        let store = ActivityStore()
        let id = store.begin(
            ActivityRecord(appName: "Apollo", kind: .download, state: .queued, statusDescription: "Queued")
        )

        store.update(id: id) { record in
            record.state = .downloading
            record.fractionCompleted = 0.5
            record.statusDescription = "94 MB / 187 MB"
        }

        #expect(store.records[0].state == .downloading)
        #expect(store.records[0].fractionCompleted == 0.5)
    }

    @Test func clearCompletedRemovesOnlyFinishedRecords() {
        let store = ActivityStore()
        let installedID = store.begin(
            ActivityRecord(appName: "Apollo", kind: .installation, state: .installed, statusDescription: "Installed")
        )
        let signedID = store.begin(
            ActivityRecord(appName: "Apollo", kind: .signing, state: .signed, statusDescription: "Signed")
        )
        let signingID = store.begin(
            ActivityRecord(appName: "RetroArch", kind: .signing, state: .signing, statusDescription: "Signing…")
        )

        store.clearCompleted()

        #expect(store.records.map(\.id) == [signingID])
        #expect(!store.records.map(\.id).contains(installedID))
        #expect(!store.records.map(\.id).contains(signedID))
    }
}
