import Foundation
import SideforgeCore

/// The real `DownloadManager`. A dedicated `URLSession` backed by a small `NSObject`-conforming
/// delegate class — actors can't conform to `URLSessionDelegate` directly, so delegate callbacks
/// hop into this actor via `Task { await manager?.handle...(...) }`.
///
/// **Foreground only.** This is a plain `URLSessionConfiguration.default` session, not a true
/// OS-level `URLSessionConfiguration.background` one — a background session needs a
/// `UIApplicationDelegateAdaptor` plus `handleEventsForBackgroundURLSession` completion-handler
/// wiring in the app target, whose correctness can't be verified here (no way to
/// background-suspend-and-resume a real download in this environment). That's a deliberate,
/// documented gap, not an oversight — see ROADMAP.md.
public actor URLSessionDownloadManager: DownloadManager {
    public struct Failure: SideforgeError {
        public let userFacingMessage: String
        public let technicalDetail: String?
    }

    private let session: URLSession
    private let sessionDelegate: SessionDelegate
    private let activityStore: ActivityStore?

    private var tasksByID: [DownloadTask.ID: DownloadTask] = [:]
    private var expectedSHA256ByID: [DownloadTask.ID: String] = [:]
    private var activityRecordIDByTaskID: [DownloadTask.ID: ActivityRecord.ID] = [:]
    private var taskIDBySessionTaskIdentifier: [Int: DownloadTask.ID] = [:]

    /// `configuration` defaults to `.default` (a real, foreground network session); tests
    /// substitute a configuration with a stub `URLProtocol` registered so downloads never hit
    /// the real network.
    public init(activityStore: ActivityStore? = nil, configuration: URLSessionConfiguration = .default) {
        self.activityStore = activityStore
        let delegate = SessionDelegate()
        self.sessionDelegate = delegate
        self.session = URLSession(configuration: configuration, delegate: delegate, delegateQueue: nil)
        delegate.manager = self
    }

    @discardableResult
    public func enqueue(sourceURL: URL, destinationURL: URL) async -> DownloadTask.ID {
        await enqueue(sourceURL: sourceURL, destinationURL: destinationURL, expectedSHA256: nil)
    }

    /// The `DownloadManager` protocol stays source-agnostic (no `CatalogApp` knowledge), so
    /// checksum verification against a declared SHA-256 is exposed here as a concrete-type
    /// convenience rather than a protocol requirement — callers that have a
    /// `CatalogApp.declaredSHA256` pass it; callers that don't (a local file re-download, say)
    /// simply omit it and get no verification, same as the protocol method.
    @discardableResult
    public func enqueue(sourceURL: URL, destinationURL: URL, expectedSHA256: String?) async -> DownloadTask.ID {
        let task = DownloadTask(sourceURL: sourceURL, destinationURL: destinationURL)
        tasksByID[task.id] = task
        if let expectedSHA256 {
            expectedSHA256ByID[task.id] = expectedSHA256
        }

        let activityID = await activityStore?.begin(
            ActivityRecord(appName: destinationURL.lastPathComponent, kind: .download, state: .queued, statusDescription: "Queued…")
        )
        if let activityID {
            activityRecordIDByTaskID[task.id] = activityID
        }

        let sessionTask = session.downloadTask(with: sourceURL)
        taskIDBySessionTaskIdentifier[sessionTask.taskIdentifier] = task.id

        await updateTask(task.id) { $0.state = .downloading }
        await post(task.id, statusDescription: "Downloading…")
        sessionTask.resume()
        return task.id
    }

    public func cancel(_ id: DownloadTask.ID) async {
        for sessionTask in await session.allTasks where taskIDBySessionTaskIdentifier[sessionTask.taskIdentifier] == id {
            sessionTask.cancel()
        }
    }

    public func task(for id: DownloadTask.ID) async -> DownloadTask? {
        tasksByID[id]
    }

    public func allTasks() async -> [DownloadTask] {
        Array(tasksByID.values)
    }

    // MARK: - Delegate callback handlers

    /// Called from `SessionDelegate` on this actor after hopping off the delegate queue.
    func handleProgress(sessionTaskIdentifier: Int, totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64) async {
        guard let id = taskIDBySessionTaskIdentifier[sessionTaskIdentifier] else { return }
        await updateTask(id) {
            $0.bytesReceived = totalBytesWritten
            if totalBytesExpectedToWrite > 0 { $0.totalBytes = totalBytesExpectedToWrite }
        }
        let fraction = totalBytesExpectedToWrite > 0 ? Double(totalBytesWritten) / Double(totalBytesExpectedToWrite) : nil
        await post(id, statusDescription: fraction.map { "\(Int($0 * 100))%" } ?? "Downloading…", fractionCompleted: fraction)
    }

    /// `temporaryFileURL` has already been moved to a stable location by `SessionDelegate` —
    /// the original `location` `URLSessionDownloadDelegate` hands over is deleted the instant
    /// that delegate call returns, so it can't survive the hop into this actor.
    func handleFinished(sessionTaskIdentifier: Int, temporaryFileURL: URL, statusCode: Int?, mimeType: String?) async {
        guard let id = taskIDBySessionTaskIdentifier[sessionTaskIdentifier], var task = tasksByID[id] else {
            try? FileManager.default.removeItem(at: temporaryFileURL)
            return
        }
        defer { try? FileManager.default.removeItem(at: temporaryFileURL) }

        do {
            // `URLSession` counts any reply as a finished download, so without this a "page not
            // found" body is saved as the IPA and surfaces later as a baffling import error.
            if let failure = Self.rejection(statusCode: statusCode, mimeType: mimeType, fileURL: temporaryFileURL) {
                throw failure
            }

            if let expected = expectedSHA256ByID[id] {
                let actual = try Hashing.sha256(ofFileAt: temporaryFileURL)
                guard actual.caseInsensitiveCompare(expected) == .orderedSame else {
                    throw Failure(
                        userFacingMessage: "The downloaded file didn't match its expected checksum.",
                        technicalDetail: "Expected \(expected), got \(actual)"
                    )
                }
            }

            try? FileManager.default.removeItem(at: task.destinationURL)
            try FileManager.default.createDirectory(
                at: task.destinationURL.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            try FileManager.default.moveItem(at: temporaryFileURL, to: task.destinationURL)

            task.state = .downloaded
            tasksByID[id] = task
            await post(id, state: .downloaded, statusDescription: "Downloaded", fractionCompleted: 1)
        } catch {
            let message = (error as? any SideforgeError)?.userFacingMessage ?? error.localizedDescription
            task.state = .failed
            task.failureReason = message
            tasksByID[id] = task
            await post(id, state: .failed, statusDescription: "Failed", failureReason: message)
        }
    }

    func handleCompletedWithError(sessionTaskIdentifier: Int, error: Error) async {
        guard let id = taskIDBySessionTaskIdentifier[sessionTaskIdentifier] else { return }
        let message = Self.message(for: error)
        await updateTask(id) {
            $0.state = .failed
            $0.failureReason = message
        }
        await post(id, state: .failed, statusDescription: "Failed", failureReason: message)
    }

    // MARK: - Explaining failures

    /// Why a reply that arrived intact still isn't the app that was asked for, if it isn't.
    private static func rejection(statusCode: Int?, mimeType: String?, fileURL: URL) -> Failure? {
        if let statusCode, !(200..<300).contains(statusCode) {
            let message =
                switch statusCode {
                case 404, 410:
                    "The source's download link no longer works (HTTP \(statusCode)). The file has been moved or removed."
                case 401, 403:
                    "The source refused the download (HTTP \(statusCode)). It may require a login or subscription, or the link may have expired."
                case 500...599:
                    "The source's server had a problem (HTTP \(statusCode)). Try again later."
                default:
                    "The source's server didn't send the file (HTTP \(statusCode))."
                }
            return Failure(userFacingMessage: message, technicalDetail: "HTTP \(statusCode)")
        }
        // Some hosts label files carelessly, so a web page is only rejected if the bytes aren't
        // a ZIP archive (which is what an IPA is) either.
        if mimeType?.lowercased() == "text/html", !startsLikeZip(fileURL) {
            return Failure(
                userFacingMessage: "The source's link opens a web page instead of an app file, so there's nothing to download.",
                technicalDetail: "text/html response without a ZIP signature"
            )
        }
        return nil
    }

    private static func startsLikeZip(_ fileURL: URL) -> Bool {
        guard let handle = try? FileHandle(forReadingFrom: fileURL) else { return false }
        defer { try? handle.close() }
        return (try? handle.read(upToCount: 2)) == Data("PK".utf8)
    }

    private static func message(for error: Error) -> String {
        if let error = error as? any SideforgeError { return error.userFacingMessage }
        if (error as? URLError)?.code == .cannotFindHost {
            return "The source's download server couldn't be found. The link is probably dead."
        }
        return error.localizedDescription
    }

    // MARK: - State bookkeeping

    private func updateTask(_ id: DownloadTask.ID, _ transform: (inout DownloadTask) -> Void) async {
        guard var task = tasksByID[id] else { return }
        transform(&task)
        task.lastUpdatedAt = .now
        tasksByID[id] = task
    }

    /// Same "build the mutation closure from plain `Sendable` values" shape as
    /// `SigningKit/SigningPipeline.swift`'s `post(_:...)` — a closure created inside this actor
    /// and handed to `ActivityStore.update` (main-actor-isolated) otherwise trips Swift 6's
    /// "sending risks a data race" check.
    private func post(
        _ taskID: DownloadTask.ID,
        state: PipelineState? = nil,
        statusDescription: String? = nil,
        fractionCompleted: Double? = nil,
        failureReason: String? = nil
    ) async {
        guard let activityID = activityRecordIDByTaskID[taskID] else { return }
        await activityStore?.update(id: activityID) { record in
            if let state { record.state = state }
            if let statusDescription { record.statusDescription = statusDescription }
            if let fractionCompleted { record.fractionCompleted = fractionCompleted }
            if let failureReason { record.failureReason = failureReason }
        }
    }
}

private final class SessionDelegate: NSObject, URLSessionDownloadDelegate, @unchecked Sendable {
    weak var manager: URLSessionDownloadManager?

    func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didWriteData bytesWritten: Int64,
        totalBytesWritten: Int64,
        totalBytesExpectedToWrite: Int64
    ) {
        let id = downloadTask.taskIdentifier
        Task { [manager] in
            await manager?.handleProgress(
                sessionTaskIdentifier: id,
                totalBytesWritten: totalBytesWritten,
                totalBytesExpectedToWrite: totalBytesExpectedToWrite
            )
        }
    }

    /// Real, documented `URLSessionDownloadDelegate` API contract, not an assumption: `location`
    /// is deleted the instant this method returns, so it must be moved synchronously — right
    /// here, before hopping into the actor asynchronously — or the file is gone by the time
    /// `handleFinished` runs.
    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        let stableTemporaryURL = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let id = downloadTask.taskIdentifier
        do {
            try FileManager.default.moveItem(at: location, to: stableTemporaryURL)
        } catch {
            let failure = URLSessionDownloadManager.Failure(
                userFacingMessage: "Couldn't save the downloaded file.",
                technicalDetail: String(describing: error)
            )
            Task { [manager] in await manager?.handleCompletedWithError(sessionTaskIdentifier: id, error: failure) }
            return
        }
        let statusCode = (downloadTask.response as? HTTPURLResponse)?.statusCode
        let mimeType = downloadTask.response?.mimeType
        Task { [manager] in
            await manager?.handleFinished(
                sessionTaskIdentifier: id,
                temporaryFileURL: stableTemporaryURL,
                statusCode: statusCode,
                mimeType: mimeType
            )
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        // Success is already handled by `didFinishDownloadingTo` — this only fires meaningfully
        // for cancellation/network failures.
        guard let error else { return }
        let id = task.taskIdentifier
        Task { [manager] in await manager?.handleCompletedWithError(sessionTaskIdentifier: id, error: error) }
    }
}
