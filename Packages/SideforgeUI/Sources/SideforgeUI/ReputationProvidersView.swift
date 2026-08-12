import GuardKit
import SwiftUI

/// "Reputation providers (hash-only by default, opt-in deep upload, never silent)" —
/// ROADMAP.md's Phase 7 wording. Off (`.none`) until the user explicitly picks one; VirusTotal
/// needs the user's own free API key (never bundled — see `VirusTotalReputationProvider`'s doc
/// comment), stored through `VaultKit.SecureCredentialStore` exactly like a P12 password, never
/// in `UserDefaults`/plaintext. Deliberately has no "upload the file" action anywhere in this
/// screen or elsewhere this phase — see ROADMAP.md's Phase 7 notes on what's cut.
struct ReputationProvidersView: View {
    @Environment(\.sideforgeDependencies) private var dependencies
    @State private var providerKind: ReputationSettings.ProviderKind = ReputationSettings.providerKind
    @State private var apiKey = ""
    @State private var hasStoredAPIKey = false
    @State private var privateServerURLText = ReputationSettings.privateServerURL?.absoluteString ?? ""
    @State private var statusMessage: String?

    var body: some View {
        Form {
            Section {
                Picker("Provider", selection: $providerKind) {
                    Text("None").tag(ReputationSettings.ProviderKind.none)
                    Text("VirusTotal").tag(ReputationSettings.ProviderKind.virusTotal)
                    Text("Private Server").tag(ReputationSettings.ProviderKind.privateServer)
                }
                .onChange(of: providerKind) { _, newValue in
                    ReputationSettings.providerKind = newValue
                }
            } footer: {
                Text("Sideforge only ever sends a file's SHA-256 hash to look up its reputation — never the file itself. Nothing is sent until you choose a provider here.")
            }

            switch providerKind {
            case .none:
                EmptyView()
            case .virusTotal:
                Section {
                    SecureField(hasStoredAPIKey ? "API key saved — enter a new one to replace it" : "VirusTotal API Key", text: $apiKey)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    Button("Save API Key") { Task { await saveAPIKey() } }
                        .disabled(apiKey.isEmpty)
                    if hasStoredAPIKey {
                        Button("Remove API Key", role: .destructive) { Task { await removeAPIKey() } }
                    }
                } footer: {
                    Text("Get a free API key at virustotal.com. Sideforge ships no key of its own.")
                }
            case .privateServer:
                Section {
                    TextField("https://your-server.example", text: $privateServerURLText)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.URL)
                        .onChange(of: privateServerURLText) { _, newValue in
                            ReputationSettings.privateServerURL = URL(string: newValue)
                        }
                } header: {
                    Text("Server URL")
                } footer: {
                    Text("Must implement Sideforge's minimal reputation contract: GET {url}/reputation/{sha256}. See ARCHITECTURE.md.")
                }
            }

            if let statusMessage {
                Section {
                    Text(statusMessage).font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        .navigationTitle("Reputation Providers")
        .task { await loadStoredKeyState() }
    }

    private func loadStoredKeyState() async {
        guard let dependencies else { return }
        hasStoredAPIKey = (try? await dependencies.credentialStore.retrieveString(forKey: ReputationSettings.virusTotalAPIKeyCredentialKey))?.isEmpty == false
    }

    private func saveAPIKey() async {
        guard let dependencies else { return }
        try? await dependencies.credentialStore.store(apiKey, forKey: ReputationSettings.virusTotalAPIKeyCredentialKey)
        apiKey = ""
        statusMessage = "API key saved."
        await loadStoredKeyState()
    }

    private func removeAPIKey() async {
        guard let dependencies else { return }
        try? await dependencies.credentialStore.delete(forKey: ReputationSettings.virusTotalAPIKeyCredentialKey)
        statusMessage = "API key removed."
        await loadStoredKeyState()
    }
}
