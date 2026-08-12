import Foundation
import SideforgeCore

/// The download-specific slice of spec item 19's full pipeline state machine: `queued` →
/// `downloading` → `downloaded`, with `failed` reachable (and retryable back to `queued`) from
/// either in-progress state. Later stages (scanning, signing, installing) own their own
/// transitions — this only validates the states a `DownloadManager` is responsible for.
public enum DownloadStateMachine {
    public struct InvalidTransition: SideforgeError {
        public let userFacingMessage: String
        public let technicalDetail: String?
    }

    static let allowedTransitions: [PipelineState: Set<PipelineState>] = [
        .queued: [.downloading, .failed],
        .downloading: [.downloaded, .failed],
        .downloaded: [],
        .failed: [.queued],
    ]

    public static func canTransition(from: PipelineState, to: PipelineState) -> Bool {
        allowedTransitions[from]?.contains(to) ?? false
    }

    /// Validates and returns `to` on success, throwing an explainable error otherwise — for
    /// callers that want to fail fast rather than check `canTransition` themselves.
    public static func validate(from: PipelineState, to: PipelineState) throws -> PipelineState {
        guard canTransition(from: from, to: to) else {
            throw InvalidTransition(
                userFacingMessage: "This download can't move from \(from.rawValue) to \(to.rawValue).",
                technicalDetail: "Disallowed DownloadStateMachine transition: \(from) -> \(to)"
            )
        }
        return to
    }
}
