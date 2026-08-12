import Foundation
import Testing

@testable import GuardKit

struct RuleFileLoaderTests {
    private static func makeTempDirectory() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    @Test func loadsValidRulesFromFile() throws {
        let directory = try Self.makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }

        let json = """
        [{"id":"a","title":"A","severity":"low","scoreImpact":-5,"indicatesKnownThreat":false,"explanation":"e",
          "patterns":[{"kind":"asciiString","value":"x","caseSensitive":false}],"matchRequirement":"all"}]
        """
        try Data(json.utf8).write(to: directory.appendingPathComponent("rules.json"))

        let result = RuleFileLoader.loadRules(from: directory)
        #expect(result.rules.map(\.id) == ["a"])
        #expect(result.diagnostics.isEmpty)
    }

    @Test func skipsMalformedRuleWithoutFailingWholeFile() throws {
        let directory = try Self.makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }

        let json = """
        [
          {"id":"good","title":"Good","severity":"low","scoreImpact":-5,"indicatesKnownThreat":false,"explanation":"e",
           "patterns":[{"kind":"asciiString","value":"x","caseSensitive":false}],"matchRequirement":"all"},
          {"id":"bad-positive-score","title":"Bad","severity":"low","scoreImpact":5,"indicatesKnownThreat":false,"explanation":"e",
           "patterns":[{"kind":"asciiString","value":"x","caseSensitive":false}],"matchRequirement":"all"},
          {"id":"bad-no-patterns","title":"Bad","severity":"low","scoreImpact":-5,"indicatesKnownThreat":false,"explanation":"e",
           "patterns":[],"matchRequirement":"all"}
        ]
        """
        try Data(json.utf8).write(to: directory.appendingPathComponent("rules.json"))

        let result = RuleFileLoader.loadRules(from: directory)
        #expect(result.rules.map(\.id) == ["good"])
        #expect(result.diagnostics.count == 2)
    }

    @Test func duplicateRuleIDsAcrossFilesAreSkippedAfterFirst() throws {
        let directory = try Self.makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }

        let ruleJSON = { (id: String) in
            """
            [{"id":"\(id)","title":"T","severity":"low","scoreImpact":-5,"indicatesKnownThreat":false,"explanation":"e",
              "patterns":[{"kind":"asciiString","value":"x","caseSensitive":false}],"matchRequirement":"all"}]
            """
        }
        try Data(ruleJSON("dup").utf8).write(to: directory.appendingPathComponent("a.json"))
        try Data(ruleJSON("dup").utf8).write(to: directory.appendingPathComponent("b.json"))

        let result = RuleFileLoader.loadRules(from: directory)
        #expect(result.rules.count == 1)
        #expect(result.diagnostics.count == 1)
    }

    @Test func outOfRangeAnyOfCountIsRejected() throws {
        let directory = try Self.makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }

        let json = """
        [{"id":"bad","title":"T","severity":"low","scoreImpact":-5,"indicatesKnownThreat":false,"explanation":"e",
          "patterns":[{"kind":"asciiString","value":"x","caseSensitive":false}],"matchRequirement":{"anyOfCount":5}}]
        """
        try Data(json.utf8).write(to: directory.appendingPathComponent("rules.json"))

        let result = RuleFileLoader.loadRules(from: directory)
        #expect(result.rules.isEmpty)
        #expect(result.diagnostics.count == 1)
    }

    @Test func nonExistentDirectoryReturnsEmptyNotFailure() {
        let result = RuleFileLoader.loadRules(from: URL(filePath: "/nonexistent/does-not-exist"))
        #expect(result.rules.isEmpty)
        #expect(result.diagnostics.isEmpty)
    }

    @Test func bundledStarterRulesParseAndValidate() throws {
        let directory = try Self.makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }

        try Data(BundledMalwareRules.json.utf8).write(to: directory.appendingPathComponent(BundledMalwareRules.fileName))

        let result = RuleFileLoader.loadRules(from: directory)
        #expect(result.diagnostics.isEmpty)
        #expect(result.rules.count == 2)
    }
}
