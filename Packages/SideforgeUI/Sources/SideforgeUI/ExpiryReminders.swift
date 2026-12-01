import SideforgeCore
import UserNotifications

/// Whether Sideforge nags before a signed app expires. On by default — the 7-day lifetime of a
/// free provisioning profile is exactly the thing people forget — but never pushes anything
/// until the user has granted notification permission, which is only requested the first time a
/// reminder would actually be scheduled.
enum ExpiryReminderSettings {
    private static let key = "expiryRemindersEnabled"

    static var isEnabled: Bool {
        get { UserDefaults.standard.object(forKey: key) as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: key) }
    }
}

/// Schedules local notifications ahead of each signed app's expiry. `ExpiryReminderPlanner`
/// (SideforgeCore, tested) decides *when*; this only talks to `UNUserNotificationCenter`.
///
/// Identifiers are `expiry.<bundleIdentifier>.<stage>`, so re-signing an app replaces its old
/// reminders rather than stacking new ones, and deleting an app can cancel exactly its own.
@MainActor
final class ExpiryReminders: NSObject, UNUserNotificationCenterDelegate {
    static let shared = ExpiryReminders()

    private static let identifierPrefix = "expiry."
    private let center = UNUserNotificationCenter.current()

    /// Without a delegate, iOS silently drops a notification that fires while the app is open.
    func activate() {
        center.delegate = self
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .list, .sound]
    }

    // MARK: - Scheduling

    /// Replaces `bundleIdentifier`'s reminders with ones matching `expiresAt`. A `nil` date (ad-hoc
    /// signing — nothing to expire) just clears them.
    func schedule(appName: String, bundleIdentifier: String, expiresAt: Date?) async {
        cancel(bundleIdentifier: bundleIdentifier)
        guard ExpiryReminderSettings.isEnabled, let expiresAt else { return }

        let reminders = ExpiryReminderPlanner.reminders(expiresAt: expiresAt)
        guard !reminders.isEmpty, await ensureAuthorization() else { return }

        for reminder in reminders {
            let content = UNMutableNotificationContent()
            content.title = "\(appName) expires soon"
            content.body = "It stops launching in about \(reminder.stage == .twoDays ? "2 days" : "12 hours"). "
                + "Open Sideforge → Library and swipe right on it to re-sign."
            content.sound = .default

            let components = Calendar.current.dateComponents(
                [.year, .month, .day, .hour, .minute, .second],
                from: reminder.fireDate
            )
            let request = UNNotificationRequest(
                identifier: Self.identifier(bundleIdentifier, reminder.stage),
                content: content,
                trigger: UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
            )
            try? await center.add(request)
        }
    }

    func cancel(bundleIdentifier: String) {
        center.removePendingNotificationRequests(
            withIdentifiers: ExpiryReminderPlanner.Reminder.Stage.allCases.map { Self.identifier(bundleIdentifier, $0) }
        )
    }

    func cancelAll() async {
        let pending = await center.pendingNotificationRequests()
        center.removePendingNotificationRequests(
            withIdentifiers: pending.map(\.identifier).filter { $0.hasPrefix(Self.identifierPrefix) }
        )
    }

    /// Rebuilds every app's reminders — used when the user turns reminders back on.
    func rescheduleAll(_ entries: [LibraryEntry]) async {
        for entry in entries {
            await schedule(appName: entry.name, bundleIdentifier: entry.bundleIdentifier, expiresAt: entry.signingExpiresAt)
        }
    }

    /// A reminder in five seconds, so the user can confirm notifications actually reach them
    /// without waiting for a real expiry. Returns `false` if permission isn't granted.
    func sendTestReminder() async -> Bool {
        guard await ensureAuthorization() else { return false }
        let content = UNMutableNotificationContent()
        content.title = "Sideforge test reminder"
        content.body = "This is how an expiry reminder will look."
        content.sound = .default
        let request = UNNotificationRequest(
            identifier: "\(Self.identifierPrefix)test",
            content: content,
            trigger: UNTimeIntervalNotificationTrigger(timeInterval: 5, repeats: false)
        )
        return (try? await center.add(request)) != nil
    }

    // MARK: - Permission

    private func ensureAuthorization() async -> Bool {
        switch await center.notificationSettings().authorizationStatus {
        case .authorized, .provisional, .ephemeral:
            return true
        case .notDetermined:
            return (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
        default:
            return false
        }
    }

    private static func identifier(_ bundleIdentifier: String, _ stage: ExpiryReminderPlanner.Reminder.Stage) -> String {
        "\(identifierPrefix)\(bundleIdentifier).\(stage.rawValue)"
    }
}
