import Foundation
import Testing

@testable import DownloadKit
@testable import SideforgeCore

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
}
