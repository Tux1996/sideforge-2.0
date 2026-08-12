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
    case installed
    case failed

    /// States from which a failure is still recoverable by retrying the same step.
    public var isTerminal: Bool {
        switch self {
        case .installed, .failed: true
        default: false
        }
    }
}
