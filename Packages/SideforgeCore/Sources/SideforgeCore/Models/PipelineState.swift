import Foundation

/// The state machine every IPA moves through, from the moment it's queued for download to
/// either a successful install or a terminal failure. `DownloadKit`, `GuardKit`, `SigningKit`,
/// and `InstallKit` each own the transitions into and out of their own states; nothing jumps
/// straight from `queued` to `signed`, for example — `ActivityStore` records every hop.
public enum PipelineState: String, Codable, Sendable, CaseIterable {
    case queued
    case downloading
    case downloaded
    case scanning
    case scanComplete
    case awaitingApproval
    case signing
    case signed
    case installing
    /// The signed app has been uploaded and iOS's own installer has been opened on it — the last
    /// thing Sideforge can truthfully say. Whether the user then confirmed the system install
    /// prompt, and whether it completed, is outside Sideforge's visibility, so this is
    /// deliberately distinct from `.installed`.
    case handedOff
    case installed
    case failed

    /// The end of a whole pipeline run: nothing further happens to this IPA on its own.
    public var isTerminal: Bool {
        switch self {
        case .installed, .handedOff, .failed: true
        default: false
        }
    }
}
