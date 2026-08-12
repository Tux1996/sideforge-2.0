import Foundation
import Testing

@testable import GuardKit
@testable import SideforgeCore

struct GuardReportStoreTests {
    private static func makeStore() throws -> (store: GuardReportStore, root: URL) {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let storage = try SideforgeStorage(rootURL: root)
        return (GuardReportStore(storage: storage), root)
    }

    @Test func saveThenLoadRoundTrips() throws {
        let (store, root) = try Self.makeStore()
        defer { try? FileManager.default.removeItem(at: root) }

        let report = GuardReport(
            score: 82,
            classification: .moderateRisk,
            findings: [GuardFinding(id: "a", polarity: .negative, severity: .low, title: "A", explanation: "e", scoreImpact: -5)]
        )

        let path = try store.save(report, forSHA256: "abc123")
        let loaded = store.load(relativePath: path)

        #expect(loaded?.score == 82)
        #expect(loaded?.classification == .moderateRisk)
        #expect(loaded?.findings.first?.id == "a")
    }

    @Test func loadingMissingReportReturnsNil() throws {
        let (store, root) = try Self.makeStore()
        defer { try? FileManager.default.removeItem(at: root) }

        #expect(store.load(relativePath: "report-does-not-exist.json") == nil)
    }
}
