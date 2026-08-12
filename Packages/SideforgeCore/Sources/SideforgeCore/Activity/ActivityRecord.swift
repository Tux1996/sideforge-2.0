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
