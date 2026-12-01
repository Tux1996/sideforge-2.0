import Foundation

/// How soon a signed app stops launching, expressed the way a person wants to read it. Pure and
/// clock-injectable so it's testable; `SideforgeUI` only picks colors for each `Urgency`.
public enum SigningExpiry {
    public enum Urgency: Sendable, Equatable {
        case expired
        /// Less than two days left — re-sign now.
        case critical
        /// Less than five days left.
        case warning
        case ok
    }

    private static let day: TimeInterval = 24 * 60 * 60

    public static func urgency(expiresAt: Date, now: Date = .now) -> Urgency {
        let remaining = expiresAt.timeIntervalSince(now)
        if remaining <= 0 { return .expired }
        if remaining < 2 * day { return .critical }
        if remaining < 5 * day { return .warning }
        return .ok
    }

    public static func description(expiresAt: Date, now: Date = .now) -> String {
        let remaining = expiresAt.timeIntervalSince(now)
        if remaining <= 0 {
            let days = Int(-remaining / day)
            switch days {
            case 0: return "Expired today"
            case 1: return "Expired yesterday"
            default: return "Expired \(days) days ago"
            }
        }
        let days = Int(remaining / day)
        switch days {
        case 0: return "Expires today"
        case 1: return "Expires tomorrow"
        default: return "Expires in \(days) days"
        }
    }

    /// The earlier of the given dates, ignoring `nil`s — a signed app is only as durable as the
    /// shorter-lived of its certificate and provisioning profile.
    public static func earliest(_ dates: Date?...) -> Date? {
        dates.compactMap { $0 }.min()
    }
}
