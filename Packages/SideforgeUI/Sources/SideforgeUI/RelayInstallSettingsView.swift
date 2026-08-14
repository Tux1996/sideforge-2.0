import SwiftUI

/// Settings → Installation. Configures the user's own relay server (see
/// `InstallKit.RelayInstaller`'s doc comment for why Install needs one at all — real-device
/// testing proved `itms-services://` won't fetch from an on-device self-signed CA). Mirrors
/// `ReputationProvidersView`'s exact shape: a plain-text base URL in `UserDefaults`, a shared
/// secret in `VaultKit.SecureCredentialStore` alongside the VirusTotal API key, and a "Test
/// Connection" action against the relay's existing `/health` endpoint — a real reachability
/// check, not a cosmetic placeholder.
struct RelayInstallSettingsView: View {
    @Environment(\.sideforgeDependencies) private var dependencies
    @State private var baseURLText = RelayInstallSettings.baseURL?.absoluteString ?? ""
    @State private var secret = ""
    @State private var hasStoredSecret = false
    @State private var statusMessage: String?
    @State private var isTestingConnection = false

    var body: some View {
        Form {
            Section {
                TextField("https://your-relay.example", text: $baseURLText)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .keyboardType(.URL)
                    .onChange(of: baseURLText) { _, newValue in
                        RelayInstallSettings.baseURL = URL(string: newValue)
                    }
            } header: {
                Text("Relay Server URL")
            } footer: {
                Text("Sideforge signs apps entirely on-device, but iOS's own installer (itms-services://) refuses to fetch from a self-signed certificate — even one you've trusted yourself. Installing needs a real, publicly-trusted HTTPS server you control to relay the signed app through. See ARCHITECTURE.md.")
            }

            Section {
                SecureField(hasStoredSecret ? "Secret saved — enter a new one to replace it" : "Shared Secret", text: $secret)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                Button("Save Secret") { Task { await saveSecret() } }
                    .disabled(secret.isEmpty)
                if hasStoredSecret {
                    Button("Remove Secret", role: .destructive) { Task { await removeSecret() } }
                }
            } footer: {
                Text("Must match the relay server's own upload secret exactly.")
            }

            Section {
                Button {
                    Task { await testConnection() }
                } label: {
                    if isTestingConnection {
                        ProgressView()
                    } else {
                        Text("Test Connection")
                    }
                }
                .disabled(isTestingConnection || RelayInstallSettings.baseURL == nil)
            }

            if let statusMessage {
                Section {
                    Text(statusMessage).font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        .navigationTitle("Installation")
        .navigationBarTitleDisplayMode(.inline)
        .task { await loadStoredSecretState() }
    }

    private func loadStoredSecretState() async {
        guard let dependencies else { return }
        hasStoredSecret = (try? await dependencies.credentialStore.retrieveString(forKey: RelayInstallSettings.sharedSecretCredentialKey))?.isEmpty == false
    }

    private func saveSecret() async {
        guard let dependencies else { return }
        try? await dependencies.credentialStore.store(secret, forKey: RelayInstallSettings.sharedSecretCredentialKey)
        secret = ""
        statusMessage = "Secret saved."
        await loadStoredSecretState()
    }

    private func removeSecret() async {
        guard let dependencies else { return }
        try? await dependencies.credentialStore.delete(forKey: RelayInstallSettings.sharedSecretCredentialKey)
        statusMessage = "Secret removed."
        await loadStoredSecretState()
    }

    private func testConnection() async {
        guard let baseURL = RelayInstallSettings.baseURL else { return }
        isTestingConnection = true
        defer { isTestingConnection = false }
        do {
            let (_, response) = try await URLSession.shared.data(from: baseURL.appendingPathComponent("health"))
            let statusCode = (response as? HTTPURLResponse)?.statusCode
            statusMessage = statusCode == 200 ? "Reachable." : "Reached the server, but it returned an unexpected response (HTTP \(statusCode.map(String.init) ?? "?"))."
        } catch {
            statusMessage = "Couldn't reach the relay server: \(error.localizedDescription)"
        }
    }
}
