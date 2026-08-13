import SwiftUI

/// Matches SECURITY.md's own "Network privacy" wording — a static description of the three
/// tiers, a live status line for the one that's user-configurable, and the real activity log
/// (`PrivacyActivityLog`) that closes the gap SECURITY.md's Phase 7 edit explicitly flagged as
/// not yet implemented.
struct PrivacyView: View {
    @Environment(\.sideforgeDependencies) private var dependencies
    @State private var logEntries: [PrivacyActivityLogEntry] = []
    @State private var isPresentingClearConfirmation = false

    private static let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .short
        formatter.timeStyle = .short
        return formatter
    }()

    var body: some View {
        Form {
            Section("Local Scan") {
                Label("On by default", systemImage: "checkmark.circle")
                Text("No IPA ever leaves the device for Sideforge Guard's structural, entitlement, permission, or rule-based analysis.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Hash Reputation") {
                Label(reputationStatusText, systemImage: ReputationSettings.providerKind == .none ? "circle" : "checkmark.circle")
                Text("Opt-in. Only a SHA-256 hash — never the file itself — is sent to whichever provider you choose in Settings → Reputation Providers.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Deep Analysis") {
                Label("Not implemented", systemImage: "xmark.circle")
                Text("Uploading the actual IPA for full analysis doesn't exist in Sideforge yet — this isn't a dormant or hidden capability, the code for it simply isn't there.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section {
                if logEntries.isEmpty {
                    Text("No outbound reputation requests yet.")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(logEntries) { entry in
                        VStack(alignment: .leading, spacing: 2) {
                            Text("\(entry.providerName) — \(entry.sha256Prefix)…")
                                .font(.system(.subheadline, design: .monospaced))
                            Text(Self.dateFormatter.string(from: entry.date))
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                    }
                    Button("Clear Log", role: .destructive) { isPresentingClearConfirmation = true }
                }
            } header: {
                Text("Activity Log")
            } footer: {
                Text("Every hash-reputation request Sideforge has sent, most recent first — the last \(PrivacyActivityLog.maximumEntries) only.")
            }
        }
        .navigationTitle("Privacy")
        .task { reload() }
        .confirmationDialog("Clear Activity Log?", isPresented: $isPresentingClearConfirmation, titleVisibility: .visible) {
            Button("Clear Log", role: .destructive) { clearLog() }
        }
    }

    private var reputationStatusText: String {
        switch ReputationSettings.providerKind {
        case .none: "Off"
        case .virusTotal: "On — VirusTotal"
        case .privateServer: "On — Private Server"
        }
    }

    private func reload() {
        guard let storage = dependencies?.storage else { return }
        logEntries = PrivacyActivityLog.entries(storage: storage)
    }

    private func clearLog() {
        guard let storage = dependencies?.storage else { return }
        PrivacyActivityLog.clear(storage: storage)
        reload()
    }
}
