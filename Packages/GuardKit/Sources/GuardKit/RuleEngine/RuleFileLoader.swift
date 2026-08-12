import Foundation

/// Loads `MalwareRule`s from every `*.json` file in a directory — normally `SideforgeStorage
/// .Directory.rules`, so bundled starter rules and anything the user imports are treated
/// identically once copied there. One malformed rule (or a whole malformed file) is skipped
/// with a diagnostic rather than failing the entire load — the same per-entry tolerance
/// `CatalogKit.LenientArray` already uses for feed parsing, applied here by hand since rule
/// files aren't decoded through a single top-level array type.
public enum RuleFileLoader {
    public struct LoadResult: Sendable {
        public let rules: [MalwareRule]
        public let diagnostics: [String]
    }

    public static func loadRules(from directory: URL) -> LoadResult {
        guard let fileNames = try? FileManager.default.contentsOfDirectory(atPath: directory.path) else {
            return LoadResult(rules: [], diagnostics: [])
        }

        var rules: [MalwareRule] = []
        var diagnostics: [String] = []
        var seenIDs: Set<String> = []

        for fileName in fileNames.sorted() where fileName.hasSuffix(".json") {
            let fileURL = directory.appendingPathComponent(fileName)
            guard let data = try? Data(contentsOf: fileURL) else {
                diagnostics.append("\(fileName): couldn't read file")
                continue
            }
            guard let candidates = try? JSONDecoder().decode([FailableRule].self, from: data) else {
                diagnostics.append("\(fileName): not a valid rule array")
                continue
            }

            for candidate in candidates {
                switch validate(candidate.rule) {
                case let .success(rule):
                    guard !seenIDs.contains(rule.id) else {
                        diagnostics.append("\(fileName): duplicate rule id '\(rule.id)', skipped")
                        continue
                    }
                    seenIDs.insert(rule.id)
                    rules.append(rule)
                case let .failure(failure):
                    diagnostics.append("\(fileName): \(failure.reason)")
                }
            }
        }

        return LoadResult(rules: rules, diagnostics: diagnostics)
    }

    /// Each element's own decode never throws (errors are caught internally), so the *outer*
    /// array decode always succeeds and its unkeyed container's cursor genuinely advances past
    /// every element — the same fix `CatalogKit.LenientArray` needed for the naive `while
    /// !isAtEnd { try? decode... }` pattern, which infinite-loops because `JSONDecoder` doesn't
    /// advance an unkeyed container's cursor when `decode` itself throws.
    private struct FailableRule: Decodable {
        let rule: MalwareRule?
        init(from decoder: Decoder) throws {
            rule = try? MalwareRule(from: decoder)
        }
    }

    private struct ValidationFailure: Error {
        let reason: String
    }

    private static func validate(_ rule: MalwareRule?) -> Result<MalwareRule, ValidationFailure> {
        guard let rule else { return .failure(ValidationFailure(reason: "a rule entry failed to decode")) }
        guard !rule.patterns.isEmpty else { return .failure(ValidationFailure(reason: "rule '\(rule.id)' has no patterns")) }
        guard rule.scoreImpact <= 0 else { return .failure(ValidationFailure(reason: "rule '\(rule.id)' has a positive scoreImpact")) }
        if case let .anyOfCount(requiredCount) = rule.matchRequirement {
            guard requiredCount >= 1, requiredCount <= rule.patterns.count else {
                return .failure(ValidationFailure(reason: "rule '\(rule.id)' has an out-of-range anyOfCount(\(requiredCount))"))
            }
        }
        for pattern in rule.patterns where pattern.matchData() == nil {
            return .failure(ValidationFailure(reason: "rule '\(rule.id)' has an unparseable pattern '\(pattern.value)'"))
        }
        return .success(rule)
    }
}
