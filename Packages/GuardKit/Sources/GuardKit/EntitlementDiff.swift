import Foundation

/// A single entitlement Sideforge can show the user, with an explanation of what it grants —
/// spec item 10's "explanation database."
public struct EntitlementInfo: Identifiable, Codable, Sendable, Hashable {
    public var id: String { key }
    public var key: String
    public var value: String
    public var explanation: String?

    public init(key: String, value: String, explanation: String? = nil) {
        self.key = key
        self.value = value
        self.explanation = explanation
    }
}

/// What changed between an app's original entitlements and what Sideforge signed it with —
/// spec item 10's Entitlement Diff. Computed, not hand-maintained, so it can never drift from
/// what was actually signed.
public struct EntitlementDiff: Codable, Sendable, Hashable {
    public enum ChangeKind: String, Codable, Sendable {
        case added
        case removed
        case changed
        case unchanged
    }

    public struct Entry: Identifiable, Codable, Sendable, Hashable {
        public var id: String { key }
        public var key: String
        public var originalValue: String?
        public var signedValue: String?
        public var changeKind: ChangeKind
        /// Why Sideforge changed or removed this entitlement, when applicable — spec item 10
        /// requires this be explained, not just shown.
        public var explanation: String?
    }

    public var entries: [Entry]

    public init(entries: [Entry]) {
        self.entries = entries
    }

    /// Diffs two flattened (key -> stringified value) entitlement maps. `explanations` lets a
    /// caller attach a reason for specific keys (e.g. `"aps-environment": "Removed — Sideforge
    /// doesn't have your push notification credentials, so this entitlement can't function"`).
    public static func compute(
        original: [String: String],
        signed: [String: String],
        explanations: [String: String] = [:]
    ) -> EntitlementDiff {
        let allKeys = Set(original.keys).union(signed.keys).sorted()
        let entries: [Entry] = allKeys.map { key in
            let originalValue = original[key]
            let signedValue = signed[key]
            let changeKind: ChangeKind =
                switch (originalValue, signedValue) {
                case (nil, .some): .added
                case (.some, nil): .removed
                case let (.some(old), .some(new)) where old != new: .changed
                default: .unchanged
                }

            return Entry(
                key: key,
                originalValue: originalValue,
                signedValue: signedValue,
                changeKind: changeKind,
                explanation: explanations[key]
            )
        }
        return EntitlementDiff(entries: entries)
    }
}
