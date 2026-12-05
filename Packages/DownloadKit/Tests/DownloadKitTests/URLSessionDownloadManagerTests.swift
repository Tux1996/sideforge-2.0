import Foundation
import Testing

@testable import DownloadKit
@testable import SideforgeCore

/// Serialized because the tests share `StubURLProtocol`'s table, and `reset()` empties all of it.
@Suite(.serialized)
struct URLSessionDownloadManagerTests {
    private static func makeManager() -> URLSessionDownloadManager {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubURLProtocol.self]
        return URLSessionDownloadManager(configuration: configuration)
    }

    private static func tempDestination() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".ipa")
    }

    /// No completion callback/continuation exists on the `DownloadManager` protocol (real
    /// downloads are progress-driven, not request/response) — polling `task(for:)` until a
    /// terminal state is the same shape of wait every other async-completion test in this
    /// codebase would use absent a dedicated notification mechanism.
    private static func waitForTerminalState(_ manager: URLSessionDownloadManager, id: DownloadTask.ID) async throws -> DownloadTask {
        for _ in 0..<100 {
            if let task = await manager.task(for: id), task.state == .downloaded || task.state == .failed {
                return task
            }
            try await Task.sleep(for: .milliseconds(20))
        }
        Issue.record("Download did not reach a terminal state in time")
        return try #require(await manager.task(for: id))
    }

    @Test func successfulDownloadVerifiesChecksumAndMovesFileToDestination() async throws {
        let sourceURL = URL(string: "https://example.invalid/\(UUID().uuidString)/Apollo.ipa")!
        let payload = Data("fake ipa bytes for this test".utf8)
        StubURLProtocol.stub(url: sourceURL, data: payload)
        defer { StubURLProtocol.reset() }

        let manager = Self.makeManager()
        let destinationURL = Self.tempDestination()
        defer { try? FileManager.default.removeItem(at: destinationURL) }

        let id = await manager.enqueue(sourceURL: sourceURL, destinationURL: destinationURL, expectedSHA256: Hashing.sha256(of: payload))
        let finished = try await Self.waitForTerminalState(manager, id: id)

        #expect(finished.state == .downloaded)
        #expect(FileManager.default.fileExists(atPath: destinationURL.path))
        #expect(try Data(contentsOf: destinationURL) == payload)
    }

    @Test func checksumMismatchMarksFailedAndDoesNotWriteDestination() async throws {
        let sourceURL = URL(string: "https://example.invalid/\(UUID().uuidString)/Apollo.ipa")!
        let payload = Data("fake ipa bytes for this test".utf8)
        StubURLProtocol.stub(url: sourceURL, data: payload)
        defer { StubURLProtocol.reset() }

        let manager = Self.makeManager()
        let destinationURL = Self.tempDestination()
        defer { try? FileManager.default.removeItem(at: destinationURL) }

        let id = await manager.enqueue(sourceURL: sourceURL, destinationURL: destinationURL, expectedSHA256: "0000000000000000000000000000000000000000000000000000000000000000")
        let finished = try await Self.waitForTerminalState(manager, id: id)

        #expect(finished.state == .failed)
        #expect(!FileManager.default.fileExists(atPath: destinationURL.path))
    }

    @Test func downloadWithoutExpectedChecksumStillSucceeds() async throws {
        let sourceURL = URL(string: "https://example.invalid/\(UUID().uuidString)/Apollo.ipa")!
        let payload = Data("no checksum supplied for this one".utf8)
        StubURLProtocol.stub(url: sourceURL, data: payload)
        defer { StubURLProtocol.reset() }

        let manager = Self.makeManager()
        let destinationURL = Self.tempDestination()
        defer { try? FileManager.default.removeItem(at: destinationURL) }

        let id = await manager.enqueue(sourceURL: sourceURL, destinationURL: destinationURL)
        let finished = try await Self.waitForTerminalState(manager, id: id)

        #expect(finished.state == .downloaded)
    }

    @Test func taskStartsAtDownloadingBeforeReachingDownloaded() async throws {
        let sourceURL = URL(string: "https://example.invalid/\(UUID().uuidString)/Apollo.ipa")!
        StubURLProtocol.stub(url: sourceURL, data: Data("x".utf8))
        defer { StubURLProtocol.reset() }

        let manager = Self.makeManager()
        let destinationURL = Self.tempDestination()
        defer { try? FileManager.default.removeItem(at: destinationURL) }

        let id = await manager.enqueue(sourceURL: sourceURL, destinationURL: destinationURL)
        let immediatelyAfterEnqueue = await manager.task(for: id)
        #expect(immediatelyAfterEnqueue?.state == .downloading)

        let finished = try await Self.waitForTerminalState(manager, id: id)
        #expect(finished.state == .downloaded)
    }

    @Test func unreachableSourceMarksFailed() async throws {
        // No stub registered for this URL — StubURLProtocol fails it with .fileDoesNotExist.
        let sourceURL = URL(string: "https://example.invalid/\(UUID().uuidString)/Missing.ipa")!
        let manager = Self.makeManager()
        let destinationURL = Self.tempDestination()
        defer { try? FileManager.default.removeItem(at: destinationURL) }

        let id = await manager.enqueue(sourceURL: sourceURL, destinationURL: destinationURL)
        let finished = try await Self.waitForTerminalState(manager, id: id)

        #expect(finished.state == .failed)
    }

    /// Runs one stubbed download to completion and reports what ended up on disk.
    private static func download(statusCode: Int = 200, contentType: String? = nil, data: Data) async throws -> (task: DownloadTask, saved: Bool) {
        let sourceURL = URL(string: "https://example.invalid/\(UUID().uuidString)/App.ipa")!
        StubURLProtocol.stub(url: sourceURL, statusCode: statusCode, contentType: contentType, data: data)

        let manager = makeManager()
        let destinationURL = tempDestination()
        defer { try? FileManager.default.removeItem(at: destinationURL) }

        let id = await manager.enqueue(sourceURL: sourceURL, destinationURL: destinationURL)
        let finished = try await waitForTerminalState(manager, id: id)
        return (finished, FileManager.default.fileExists(atPath: destinationURL.path))
    }

    @Test(arguments: [(404, "no longer works"), (403, "refused"), (503, "had a problem"), (418, "didn't send the file")])
    func errorStatusFailsWithAReasonAndSavesNothing(statusCode: Int, expectedPhrase: String) async throws {
        let result = try await Self.download(statusCode: statusCode, data: Data("not found".utf8))

        #expect(result.task.state == .failed)
        #expect(result.task.failureReason?.contains(expectedPhrase) == true)
        #expect(result.task.failureReason?.contains("\(statusCode)") == true)
        #expect(!result.saved)
    }

    @Test func webPageInPlaceOfTheFileFails() async throws {
        let result = try await Self.download(contentType: "text/html; charset=utf-8", data: Data("<!doctype html>".utf8))

        #expect(result.task.state == .failed)
        #expect(result.task.failureReason?.contains("web page") == true)
        #expect(!result.saved)
    }

    @Test func archiveMislabelledAsHTMLStillDownloads() async throws {
        let result = try await Self.download(contentType: "text/html", data: Data("PK\u{03}\u{04}rest".utf8))

        #expect(result.task.state == .downloaded)
        #expect(result.task.failureReason == nil)
        #expect(result.saved)
    }
}
