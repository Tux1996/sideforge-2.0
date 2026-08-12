import Foundation

/// Production-quality download management — spec item 19: concurrency, pause/resume,
/// cancellation, retry, progress, checksum verification. The protocol is defined now; a real
/// `URLSession`-backed (background-capable) implementation is Phase 2 work, once there's an
/// actual catalog/pipeline to download for.
public protocol DownloadManager: Sendable {
    @discardableResult
    func enqueue(sourceURL: URL, destinationURL: URL) async -> DownloadTask.ID

    func cancel(_ id: DownloadTask.ID) async
    func task(for id: DownloadTask.ID) async -> DownloadTask?
    func allTasks() async -> [DownloadTask]
}
