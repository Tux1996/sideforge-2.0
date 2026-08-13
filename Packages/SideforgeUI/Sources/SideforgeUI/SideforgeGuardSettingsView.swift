import SwiftUI

struct SideforgeGuardSettingsView: View {
    @State private var requireConfirmationForHighRisk = GuardSettings.requireConfirmationForHighRisk

    private static let whatGuardChecks: [(title: String, detail: String)] = [
        ("Structural validity", "The IPA extracts cleanly into exactly one application bundle with a readable Info.plist."),
        ("Mach-O structure", "Linked/weak-linked libraries, rpaths, code-signature presence, and whether the binary is still FairPlay-encrypted."),
        ("Entitlements", "Read from the binary's embedded code signature, with a small explanation database for notable keys."),
        ("Permissions", "Declared NS*UsageDescription keys — declaring one is never itself evidence of anything."),
        ("Frameworks & dylibs", "Enumerated and checked for known tweak/injection framework names."),
        ("Network indicators", "URL/hostname/IP-shaped strings found in the binary — static indicators, not proof of contact."),
        ("Rule-based matching", "Sideforge's own YARA-inspired rule engine — see Settings → Security to manage loaded rules."),
    ]

    var body: some View {
        Form {
            Section {
                Toggle("Confirm Before Signing High-Risk Apps", isOn: $requireConfirmationForHighRisk)
                    .onChange(of: requireConfirmationForHighRisk) { _, newValue in
                        GuardSettings.requireConfirmationForHighRisk = newValue
                    }
            } footer: {
                Text("When on, signing an app Guard classifies High Risk or Known Threat shows a confirmation before proceeding, instead of going straight to the Sign sheet.")
            }

            Section {
                ForEach(Self.whatGuardChecks, id: \.title) { item in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.title).font(.subheadline.weight(.semibold))
                        Text(item.detail).font(.caption).foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 2)
                }
            } header: {
                Text("What Sideforge Guard Checks")
            } footer: {
                Text("Guard's inspectors always run together — there's no way to disable individual checks, since each one contributes to one explainable score. Manage loaded malware-detection rules in Settings → Security, and hash-reputation lookups in Settings → Reputation Providers.")
            }
        }
        .navigationTitle("Sideforge Guard")
    }
}
