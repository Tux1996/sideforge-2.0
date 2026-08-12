import Foundation

/// Production-quality download management — spec item 19: concurrency, cancellation, progress,
/// checksum verification. `URLSessionDownloadManager` (Phase 5) is the real implementation —
/// see its doc comment for what's deliberately still foreground-only.
public protocol DownloadManager: Sendable {
    @discardableResult
    func enqueue(sourceURL: URL, destinationURL: URL) async -> DownloadTask.ID

    func cancel(_ id: DownloadTask.ID) async
    func task(for id: DownloadTask.ID) async -> DownloadTask?
    func allTasks() async -> [DownloadTask]
}
