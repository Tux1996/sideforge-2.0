import InstallKit
import SideforgeCore
import SwiftUI

/// Settings → Installation, spec item 4's "real navigation target, not a dead end" now made
/// real: shows whether this device already trusts Sideforge's local certificate authority (the
/// one-time setup `itms-services://` installs need — see ARCHITECTURE.md), and installs the
/// `.mobileconfig` trust profile the only way that actually works from a sideloaded app: hand
/// Safari a URL serving it with the `application/x-apple-aspen-config` content type, which
/// triggers Safari's own "Install Profile" flow (Settings → General → VPN & Device Management).
/// `QLPreviewController`/`.quickLookPreview` was tried first and does *not* offer an install
/// action for an arbitrary local file — only Safari (or Mail) handling a correctly content-typed
/// download does; Sideforge cannot install a profile on its own.
struct InstallationSettingsView: View {
    @Environment(\.sideforgeDependencies) private var dependencies
    @Environment(\.openURL) private var openURL
    @State private var isTrusted: Bool?
    @State private var isCheckingTrust = false
    @State private var errorMessage: String?

    var body: some View {
        List {
            Section {
                HStack {
                    Text("Trust Status")
                    Spacer()
                    trustStatusView
                }
            } footer: {
                Text("Sideforge signs a local certificate authority on this device so it can serve app installs over HTTPS, which iOS requires. Install the one-time trust profile below in Safari, then re-check.")
            }

            Section {
                Button("Install Trust Profile") {
                    Task { await installTrustProfile() }
                }
                Button("Re-check Trust Status") {
                    Task { await checkTrust() }
                }
            }

            if let errorMessage {
                Section {
                    Text(errorMessage).foregroundStyle(.red)
                }
            }
        }
        .navigationTitle("Installation")
        .navigationBarTitleDisplayMode(.inline)
        .task { await checkTrust() }
    }

    @ViewBuilder
    private var trustStatusView: some View {
        if isCheckingTrust {
            ProgressView()
        } else if let isTrusted {
            Label(isTrusted ? "Trusted" : "Not Trusted", systemImage: isTrusted ? "checkmark.seal.fill" : "exclamationmark.triangle.fill")
                .foregroundStyle(isTrusted ? .green : .orange)
                .labelStyle(.titleAndIcon)
        } else {
            Text("Unknown").foregroundStyle(.secondary)
        }
    }

    private func checkTrust() async {
        guard let dependencies else { return }
        isCheckingTrust = true
        defer { isCheckingTrust = false }
        isTrusted = await dependencies.installer.checkTrustStatus()
    }

    /// Opens the local server's `.mobileconfig` URL via `openURL`, which hands an `https://` URL
    /// off to Safari (Sideforge claims no universal link for `127.0.0.1`) — the only surface that
    /// actually recognizes `application/x-apple-aspen-config` and offers to install it. Only
    /// works on a real device: the Simulator has no Settings profile-install flow to complete.
    private func installTrustProfile() async {
        guard let dependencies else { return }
        do {
            let profileURL = try await dependencies.installer.trustProfileInstallURL()
            beginLocalServerHandoffBackgroundTask()
            openURL(profileURL)
        } catch {
            errorMessage = (error as? any SideforgeError)?.userFacingMessage ?? error.localizedDescription
        }
    }
}
