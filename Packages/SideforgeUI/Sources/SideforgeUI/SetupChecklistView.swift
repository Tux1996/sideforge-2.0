import SwiftUI

/// A "Get Ready" card listing what's still missing before signing and installing will work, each
/// row linking straight to the Settings screen that fixes it. Shown while anything is missing and
/// gone once everything's set up — a new user's first screen otherwise gives no hint that signing
/// needs a certificate and profile, or that Install needs a relay server.
struct SetupChecklistSection: View {
    let status: SetupStatus

    var body: some View {
        Section {
            row(
                title: "Signing certificate",
                detail: "Import a .p12 so Sideforge can sign apps.",
                isDone: status.validCertificateCount > 0
            ) { CertificatesView() }
            row(
                title: "Provisioning profile",
                detail: "Import a .mobileprovision for your device.",
                isDone: status.validProfileCount > 0
            ) { ProvisioningProfilesView() }
            row(
                title: "Install relay server",
                detail: "Add your relay's address and secret so Install works.",
                isDone: status.canInstall
            ) { RelayInstallSettingsView() }
        } header: {
            Text("Get Ready")
        } footer: {
            Text("Signing and security checks work as soon as the first two are done. Installing also needs your relay server.")
        }
    }

    private func row<Destination: View>(
        title: String,
        detail: String,
        isDone: Bool,
        @ViewBuilder destination: () -> Destination
    ) -> some View {
        NavigationLink {
            destination()
        } label: {
            HStack(spacing: 12) {
                Image(systemName: isDone ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(isDone ? Color.green : Color.secondary)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.subheadline.weight(.semibold))
                    if !isDone {
                        Text(detail).font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityValue(isDone ? "Done" : "Not done")
    }
}
