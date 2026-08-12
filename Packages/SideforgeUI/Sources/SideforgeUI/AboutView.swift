import SwiftUI

/// Real, static content — version/build read from the actual bundle, not hardcoded, and the
/// security policy line quotes SECURITY.md's own stated rule rather than paraphrasing loosely.
struct AboutView: View {
    private var versionString: String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "—"
        let build = info?["CFBundleVersion"] as? String ?? "—"
        return "\(version) (\(build))"
    }

    var body: some View {
        List {
            Section {
                VStack(spacing: 12) {
                    AppIconView(name: "Sideforge", size: 72)
                    Text("Sideforge").font(.title2.bold())
                    Text("Inspect it. Sign it. Trust it. Install it.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 16)
            }
            .listRowBackground(Color.clear)

            Section {
                LabeledContent("Version", value: versionString)
            }

            Section {
                Text("Sideforge never says \"This app is safe.\" A clean Guard report means no known threats were identified by the enabled static-analysis checks — static analysis has real limits and can't prove an app is benign.")
            } header: {
                Text("Security Policy")
            } footer: {
                Text("See SECURITY.md in the repository for the full policy and threat model.")
            }

            Section {
                Text("Sideforge borrows ideas from Feather, AltStore, SideStore, LiveContainer, and MobSF-style static analysis, but is its own architecture, identity, and interface.")
            } header: {
                Text("About")
            }
        }
        .navigationTitle("About")
        .navigationBarTitleDisplayMode(.inline)
    }
}
