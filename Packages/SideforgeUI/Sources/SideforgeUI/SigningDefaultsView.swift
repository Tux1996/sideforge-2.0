import SwiftUI
import VaultKit

/// Lets the user pin a specific certificate/provisioning profile as `SignSheet`'s default,
/// overriding `SigningKit`'s built-in "newest non-expired" heuristic — see
/// `SigningDefaultsSettings`'s doc comment for why nothing here changes that heuristic itself.
struct SigningDefaultsView: View {
    @Environment(\.sideforgeDependencies) private var dependencies
    @State private var certificates: [SigningCertificate] = []
    @State private var profiles: [ProvisioningProfileInfo] = []
    @State private var preferredCertificateID: String?
    @State private var preferredProfileID: String?
    @State private var alwaysUseAdHoc = SigningDefaultsSettings.alwaysUseAdHoc
    @State private var defaultToAdvancedMode = SigningDefaultsSettings.defaultToAdvancedMode

    var body: some View {
        Form {
            Section {
                Toggle("Always Use Ad-Hoc Signing", isOn: $alwaysUseAdHoc)
                    .onChange(of: alwaysUseAdHoc) { _, newValue in SigningDefaultsSettings.alwaysUseAdHoc = newValue }
            } footer: {
                Text("Skips the certificate/profile picker entirely and always ad-hoc signs. Turn this off to use a pinned certificate below, or Sideforge's own newest-valid-certificate default.")
            }

            if !alwaysUseAdHoc {
                Section("Certificate") {
                    if certificates.isEmpty {
                        Text("No certificates imported yet. Add one in Settings → Certificates.")
                            .foregroundStyle(.secondary)
                    } else {
                        Picker("Preferred Certificate", selection: $preferredCertificateID) {
                            Text("Automatic (newest valid)").tag(String?.none)
                            ForEach(certificates) { certificate in
                                Text(certificate.displayName).tag(Optional(certificate.id))
                            }
                        }
                        .onChange(of: preferredCertificateID) { _, newValue in SigningDefaultsSettings.preferredCertificateID = newValue }
                    }
                }

                Section("Provisioning Profile") {
                    if profiles.isEmpty {
                        Text("No provisioning profiles imported yet. Add one in Settings → Provisioning Profiles.")
                            .foregroundStyle(.secondary)
                    } else {
                        Picker("Preferred Profile", selection: $preferredProfileID) {
                            Text("Automatic (best match)").tag(String?.none)
                            ForEach(profiles) { profile in
                                Text(profile.name).tag(Optional(profile.id))
                            }
                        }
                        .onChange(of: preferredProfileID) { _, newValue in SigningDefaultsSettings.preferredProvisioningProfileID = newValue }
                    }
                }
            }

            Section {
                Toggle("Default to Advanced Mode", isOn: $defaultToAdvancedMode)
                    .onChange(of: defaultToAdvancedMode) { _, newValue in SigningDefaultsSettings.defaultToAdvancedMode = newValue }
            } footer: {
                Text("Opens the Sign sheet with Advanced Mode selected instead of Basic.")
            }
        }
        .navigationTitle("Signing Defaults")
        .task { await loadCertificatesAndProfiles() }
    }

    private func loadCertificatesAndProfiles() async {
        guard let dependencies else { return }
        certificates = (try? await dependencies.certificateVault.certificates()) ?? []
        profiles = (try? await dependencies.certificateVault.provisioningProfiles()) ?? []
        preferredCertificateID = SigningDefaultsSettings.preferredCertificateID
        preferredProfileID = SigningDefaultsSettings.preferredProvisioningProfileID
    }
}
