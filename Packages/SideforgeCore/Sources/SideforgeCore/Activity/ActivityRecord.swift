import Foundation

/// One entry in the Activity feed — a download, a Guard scan, a signing operation, or an
/// install, at a point in time. `ActivityStore` appends and mutates these; `SideforgeUI` only
/// ever reads them.
public struct ActivityRecord: Identifiable, Codable, Sendable, Hashable {
    public let id: UUID
    public var appName: String
    public var kind: ActivityKind
    public var state: PipelineState
    /// Short, human-readable status ("Inspecting frameworks…", "118 MB / 187 MB"), never a raw
    /// error code — see `SideforgeError`.
    public var statusDescription: String
    /// `0...1`, or `nil` when progress isn't determinate (e.g. queued, or a scan step with no
    /// meaningful percentage).
    public var fractionCompleted: Double?
    public var startedAt: Date
    public var updatedAt: Date
    public var failureReason: String?

    /// Whether this one operation has reached its own last step. `PipelineState.isTerminal` marks
    /// the end of a whole IPA's journey, but each record tracks a single step of it — a download
    /// record legitimately ends at `.downloaded` and a signing record at `.signed`, and those
    /// should be clearable from the Activity feed too, not stuck there forever.
    public var isFinished: Bool {
        if state.isTerminal { return true }
        switch kind {
        case .download: return state == .downloaded
        case .guardScan: return state == .scanComplete
        case .signing: return state == .signed
        case .installation: return false
        }
    }

    public init(
        id: UUID = UUID(),
        appName: String,
        kind: ActivityKind,
        state: PipelineState,
        statusDescription: String,
        fractionCompleted: Double? = nil,
        startedAt: Date = .now,
        updatedAt: Date = .now,
        failureReason: String? = nil
    ) {
        self.id = id
        self.appName = appName
        self.kind = kind
        self.state = state
        self.statusDescription = statusDescription
        self.fractionCompleted = fractionCompleted
        self.startedAt = startedAt
        self.updatedAt = updatedAt
        self.failureReason = failureReason
    }
}
