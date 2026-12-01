import Foundation

/// When to nudge the user that a signed app is about to stop launching. Pure and clock-injectable
/// so the rules are testable; `SideforgeUI` turns each result into a local notification.
///
/// Two nudges: two days out (time to re-sign at leisure) and twelve hours out (last chance). A
/// reminder whose moment has already passed is never produced — an app signed with a profile that
/// has one day left shouldn't get a "two days left" notification, it should get only the later one.
public enum ExpiryReminderPlanner {
    public struct Reminder: Equatable, Sendable {
        public enum Stage: String, Sendable, CaseIterable {
            case twoDays
            case twelveHours
        }

        public let stage: Stage
        public let fireDate: Date
    }

    private static let offsets: [(Reminder.Stage, TimeInterval)] = [
        (.twoDays, 48 * 60 * 60),
        (.twelveHours, 12 * 60 * 60),
    ]

    public static func reminders(expiresAt: Date, now: Date = .now) -> [Reminder] {
        offsets.compactMap { stage, offset in
            let fireDate = expiresAt.addingTimeInterval(-offset)
            return fireDate > now ? Reminder(stage: stage, fireDate: fireDate) : nil
        }
    }
}
