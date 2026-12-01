import Foundation

/// Compares app version strings the way a person reads them: "1.10" is newer than "1.9", a
/// leading "v" is ignored ("v1.2" == "1.2"), a missing trailing component counts as zero
/// ("1.2" == "1.2.0"), and a pre-release tag sorts *before* its release ("1.2-beta" < "1.2").
/// Catalog feeds use all of these shapes — AltStore `version`, GitHub `tag_name` — so a plain
/// string comparison (which says "1.10" < "1.9") would flag the wrong apps as having updates.
public enum VersionComparator {
    public static func compare(_ lhs: String, _ rhs: String) -> ComparisonResult {
        let left = tokens(lhs)
        let right = tokens(rhs)
        for index in 0..<min(left.count, right.count) {
            let result = compareToken(left[index], right[index])
            if result != .orderedSame { return result }
        }
        if left.count == right.count { return .orderedSame }

        // Equal over the shared prefix, so only the longer version's extra components matter.
        // A pre-release tag ("-beta") makes it older than the shorter, plain version; any
        // non-zero number makes it newer; all zeros ("1.2.0" vs "1.2") changes nothing.
        let leftIsLonger = left.count > right.count
        let extra = leftIsLonger ? left[right.count...] : right[left.count...]
        let longerVersionIsNewer: Bool?
        if case .text = extra.first {
            longerVersionIsNewer = false
        } else if extra.contains(where: { $0 != .number(0) }) {
            longerVersionIsNewer = true
        } else {
            longerVersionIsNewer = nil
        }
        guard let longerVersionIsNewer else { return .orderedSame }
        return (leftIsLonger == longerVersionIsNewer) ? .orderedDescending : .orderedAscending
    }

    /// Whether `candidate` is strictly newer than `installed`.
    public static func isNewer(_ candidate: String, than installed: String) -> Bool {
        compare(candidate, installed) == .orderedDescending
    }

    private enum Token: Equatable {
        case number(Int)
        case text(String)
    }

    private static func tokens(_ version: String) -> [Token] {
        var trimmed = version.trimmingCharacters(in: .whitespaces)
        if let first = trimmed.first, first == "v" || first == "V", trimmed.dropFirst().first?.isNumber == true {
            trimmed.removeFirst()
        }
        return trimmed
            .split(whereSeparator: { !$0.isLetter && !$0.isNumber })
            .map { part in Int(part).map(Token.number) ?? .text(part.lowercased()) }
    }

    private static func compareToken(_ lhs: Token, _ rhs: Token) -> ComparisonResult {
        switch (lhs, rhs) {
        case (.number(let a), .number(let b)):
            a == b ? .orderedSame : (a < b ? .orderedAscending : .orderedDescending)
        case (.text(let a), .text(let b)):
            a == b ? .orderedSame : (a < b ? .orderedAscending : .orderedDescending)
        case (.number, .text):
            .orderedDescending
        case (.text, .number):
            .orderedAscending
        }
    }
}
