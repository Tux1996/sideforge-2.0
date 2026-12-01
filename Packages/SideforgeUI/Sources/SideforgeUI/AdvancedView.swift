import SwiftUI

struct AdvancedView: View {
    @Environment(\.sideforgeDependencies) private var dependencies
    @State private var requireBiometricsBeforeSigning = AdvancedSettings.requireBiometricsBeforeSigning
    @State private var expiryRemindersEnabled = ExpiryReminderSettings.isEnabled
    @State private var testReminderStatus: String?

    private var biometricsAvailable: Bool {
        dependencies?.biometricAuthenticator.canAuthenticate() ?? false
    }

    var body: some View {
        Form {
            Section {
                Toggle("Require Face ID / Touch ID Before Signing", isOn: $requireBiometricsBeforeSigning)
                    .disabled(!biometricsAvailable)
                    .onChange(of: requireBiometricsBeforeSigning) { _, newValue in
                        AdvancedSettings.requireBiometricsBeforeSigning = newValue
                    }
            } footer: {
                if biometricsAvailable {
                    Text("Prompts for Face ID or Touch ID immediately before Sideforge signs an app — on top of, not instead of, whatever certificate you've chosen.")
                } else {
                    Text("Face ID/Touch ID isn't set up on this device, so this can't be turned on right now.")
                }
            }

            Section {
                Toggle("Remind Me Before Apps Expire", isOn: $expiryRemindersEnabled)
                    .onChange(of: expiryRemindersEnabled) { _, newValue in
                        ExpiryReminderSettings.isEnabled = newValue
                        Task {
                            if newValue {
                                let entries = (try? dependencies?.libraryRepository.fetchAll()) ?? []
                                await ExpiryReminders.shared.rescheduleAll(entries)
                            } else {
                                await ExpiryReminders.shared.cancelAll()
                            }
                        }
                    }
                Button("Send Test Reminder") {
                    Task {
                        let delivered = await ExpiryReminders.shared.sendTestReminder()
                        testReminderStatus = delivered
                            ? "Scheduled — it should arrive in a few seconds."
                            : "Notifications aren't allowed for Sideforge. Turn them on in the iOS Settings app."
                    }
                }
                if let testReminderStatus {
                    Text(testReminderStatus).font(.caption).foregroundStyle(.secondary)
                }
            } header: {
                Text("Expiry Reminders")
            } footer: {
                Text("Apps signed with a free developer profile stop launching after 7 days. Sideforge sends a notification 2 days and 12 hours before each signed app expires, so there's time to re-sign it.")
            }
        }
        .navigationTitle("Advanced")
    }
}
