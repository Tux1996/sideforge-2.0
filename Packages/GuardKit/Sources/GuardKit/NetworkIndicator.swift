import Foundation

/// A hostname, IP address, or URL found via static extraction from a binary's strings — spec
/// item 12. Deliberately named "indicator," not "connection" or "contacted host": a string
/// embedded in a binary does not prove the app ever reaches it. `DomainAnalyzer` produces
/// these; nothing downstream is allowed to claim otherwise in its display text.
public struct NetworkIndicator: Identifiable, Codable, Sendable, Hashable {
    public enum Kind: String, Codable, Sendable {
        case hostname
        case ipAddress
        case url
    }

    public var id: String { value }
    public var kind: Kind
    public var value: String
    /// How many times this string appeared during extraction — a rough signal of prominence,
    /// not confidence.
    public var occurrenceCount: Int

    public init(kind: Kind, value: String, occurrenceCount: Int = 1) {
        self.kind = kind
        self.value = value
        self.occurrenceCount = occurrenceCount
    }
}
