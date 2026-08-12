import SideforgeCore
import SwiftUI

/// Adding a source is just "give Sideforge a URL and a kind" — spec item 20's source management
/// UI in minimal/functional form (Phase 6 owns polish). Kind defaults from a URL heuristic
/// (`github.com` → GitHub Releases, else AltSource) but stays a real picker, since Sideforge
/// Source can't be auto-detected from the URL alone.
struct AddSourceSheet: View {
    var onAdd: (CatalogSource) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var urlString = ""
    @State private var kind: CatalogSource.Kind = .altSource
    @State private var publisherPublicKeyBase64 = ""
    @State private var errorMessage: String?

    private static let pickableKinds: [CatalogSource.Kind] = [.altSource, .gitHubReleases, .sideforgeSource]

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Name", text: $name)
                    TextField("Feed URL", text: $urlString)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.URL)
                        .onChange(of: urlString) { _, newValue in
                            if let url = URL(string: newValue), url.host == "github.com" || url.host == "www.github.com" {
                                kind = .gitHubReleases
                            }
                        }
                    Picker("Kind", selection: $kind) {
                        ForEach(Self.pickableKinds, id: \.self) { kind in
                            Text(kind.displayName).tag(kind)
                        }
                    }
                } footer: {
                    Text("Sideforge guesses AltSource vs. GitHub Releases from the URL — pick Sideforge Source explicitly if that's what this is.")
                }

                if kind == .sideforgeSource {
                    Section {
                        TextField("Publisher Public Key (optional)", text: $publisherPublicKeyBase64, axis: .vertical)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .font(.system(.caption, design: .monospaced))
                    } footer: {
                        Text("Paste the base64 Ed25519 public key from this source's publisher, the same way you'd add a new host to known_hosts, to enable signature verification. Leave blank to add the source unverified.")
                    }
                }

                if let errorMessage {
                    Section {
                        Text(errorMessage).foregroundStyle(.red)
                    }
                }
            }
            .navigationTitle("Add Source")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add", action: addTapped).disabled(urlString.isEmpty)
                }
            }
        }
    }

    private func addTapped() {
        guard let url = URL(string: urlString), url.scheme == "https" else {
            errorMessage = "Enter a valid HTTPS URL."
            return
        }
        let displayName = name.trimmingCharacters(in: .whitespaces).isEmpty ? (url.host ?? url.absoluteString) : name
        let trimmedKey = publisherPublicKeyBase64.trimmingCharacters(in: .whitespacesAndNewlines)
        let source = CatalogSource(
            id: UUID().uuidString,
            name: displayName,
            kind: kind,
            feedURL: url,
            trust: .unverified,
            publisherPublicKeyBase64: kind == .sideforgeSource && !trimmedKey.isEmpty ? trimmedKey : nil
        )
        onAdd(source)
        dismiss()
    }
}
