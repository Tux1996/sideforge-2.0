import Foundation
import Testing

@testable import DownloadKit
@testable import SideforgeCore

struct DownloadStateMachineTests {
    @Test func validForwardTransitions() {
        #expect(DownloadStateMachine.canTransition(from: .queued, to: .downloading))
        #expect(DownloadStateMachine.canTransition(from: .downloading, to: .downloaded))
        #expect(DownloadStateMachine.canTransition(from: .queued, to: .failed))
        #expect(DownloadStateMachine.canTransition(from: .downloading, to: .failed))
        #expect(DownloadStateMachine.canTransition(from: .failed, to: .queued))
    }

    @Test func disallowsSkippingStates() {
        #expect(!DownloadStateMachine.canTransition(from: .queued, to: .downloaded))
        #expect(!DownloadStateMachine.canTransition(from: .downloaded, to: .downloading))
        #expect(!DownloadStateMachine.canTransition(from: .downloaded, to: .queued))
    }

    @Test func validateThrowsExplainableErrorOnInvalidTransition() {
        #expect(throws: DownloadStateMachine.InvalidTransition.self) {
            try DownloadStateMachine.validate(from: .queued, to: .installed)
        }
    }

    @Test func validateReturnsTargetStateOnSuccess() throws {
        let result = try DownloadStateMachine.validate(from: .queued, to: .downloading)
        #expect(result == .downloading)
    }
}

struct DownloadTaskTests {
    @Test func fractionCompletedComputesFromBytes() {
        var task = DownloadTask(
            sourceURL: URL(string: "https://example.com/apollo.ipa")!,
            destinationURL: URL(filePath: "/tmp/apollo.ipa"),
            totalBytes: 200
        )
        task.bytesReceived = 50
        #expect(task.fractionCompleted == 0.25)
    }

    @Test func fractionCompletedIsNilWithoutTotalBytes() {
        let task = DownloadTask(
            sourceURL: URL(string: "https://example.com/apollo.ipa")!,
            destinationURL: URL(filePath: "/tmp/apollo.ipa")
        )
        #expect(task.fractionCompleted == nil)
    }
}
