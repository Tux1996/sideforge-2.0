import Foundation
import SideforgeCore

/// One download's current state — spec item 19. A `DownloadManager` implementation (Phase 2:
/// a real `URLSession`-backed one, background-capable per spec) owns the transitions; this type
/// is the state itself, kept UI/network-agnostic so `SideforgeUI`'s Activity screen and tests
/// can both work with it directly.
public struct DownloadTask: Identifiable, Sendable, Hashable {
    public let id: UUID
    public var sourceURL: URL
    public var destinationURL: URL
    public var state: PipelineState
    public var bytesReceived: Int64
    public var totalBytes: Int64?
    public var lastUpdatedAt: Date
    /// Why the download failed, in words fit to show the user. `nil` unless `state` is `.failed`.
    public var failureReason: String?

    public init(
        id: UUID = UUID(),
        sourceURL: URL,
        destinationURL: URL,
        state: PipelineState = .queued,
        bytesReceived: Int64 = 0,
        totalBytes: Int64? = nil,
        lastUpdatedAt: Date = .now
    ) {
        self.id = id
        self.sourceURL = sourceURL
        self.destinationURL = destinationURL
        self.state = state
        self.bytesReceived = bytesReceived
        self.totalBytes = totalBytes
        self.lastUpdatedAt = lastUpdatedAt
    }

    public var fractionCompleted: Double? {
        guard let totalBytes, totalBytes > 0 else { return nil }
        return Double(bytesReceived) / Double(totalBytes)
    }
}
