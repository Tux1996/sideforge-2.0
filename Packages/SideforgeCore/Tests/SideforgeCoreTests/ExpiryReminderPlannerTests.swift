import Foundation
import Testing

@testable import SideforgeCore

struct ExpiryReminderPlannerTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private func at(hours: Double) -> Date { now.addingTimeInterval(hours * 3_600) }

    @Test func farFutureExpiryGetsBothReminders() {
        let reminders = ExpiryReminderPlanner.reminders(expiresAt: at(hours: 7 * 24), now: now)
        #expect(reminders.map(\.stage) == [.twoDays, .twelveHours])
        #expect(reminders[0].fireDate == at(hours: 7 * 24 - 48))
        #expect(reminders[1].fireDate == at(hours: 7 * 24 - 12))
    }

    @Test func expiryUnderTwoDaysSkipsTheEarlierReminder() {
        let reminders = ExpiryReminderPlanner.reminders(expiresAt: at(hours: 30), now: now)
        #expect(reminders.map(\.stage) == [.twelveHours])
    }

    @Test func expiryUnderTwelveHoursGetsNothing() {
        #expect(ExpiryReminderPlanner.reminders(expiresAt: at(hours: 5), now: now).isEmpty)
    }

    @Test func alreadyExpiredGetsNothing() {
        #expect(ExpiryReminderPlanner.reminders(expiresAt: at(hours: -3), now: now).isEmpty)
    }

    @Test func exactlyOnABoundaryDoesNotScheduleInThePast() {
        // Fire date == now isn't "in the future" — don't schedule a notification for this instant.
        #expect(ExpiryReminderPlanner.reminders(expiresAt: at(hours: 12), now: now).isEmpty)
    }
}
