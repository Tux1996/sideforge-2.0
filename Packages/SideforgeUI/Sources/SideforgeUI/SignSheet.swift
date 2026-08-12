import GuardKit
import SideforgeCore
import SigningKit
import SwiftUI
import VaultKit

/// Spec item 23's Basic Signing Mode, in Phase 2's minimal form: ad-hoc by default (needs no
/// certificate at all — real and fully working, see `SigningPipelineTests`), or pick an
/// imported certificate/profile. Advanced Mode's extra knobs (items 24) land with Phase 6's UI.
struct SignSheet: View {
    let state: ImportedAppState
    let dependencies: SideforgeDependencies
    var onSuccess: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var isAdHoc = true
    @State private var certificates: [SigningCertificate] = []
    @State private var profiles: [ProvisioningProfileInfo] = []
    @State private var selectedCertificateID: String?
    @State private var selectedProfileID: String?
    @State private var isSigning = false
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Toggle("Ad-Hoc Signing", isOn: $isAdHoc)
                } footer: {
                    Text("Ad-hoc signing needs no certificate but only works on devices already provisioned for development, or after a real certificate-based signing pass.")
                }

                if !isAdHoc {
                    Section("Certificate") {
                        if certificates.isEmpty {
                            Text("No certificates imported yet. Add one in Settings → Certificates.")
                                .foregroundStyle(.secondary)
                        } else {
                            Picker("Certificate", selection: $selectedCertificateID) {
                                ForEach(certificates) { certificate in
                                    Text(certificate.displayName).tag(Optional(certificate.id))
                                }
                            }
                        }
                    }
                    Section("Provisioning Profile") {
                        if profiles.isEmpty {
                            Text("No provisioning profiles imported yet. Add one in Settings → Provisioning Profiles.")
                                .foregroundStyle(.secondary)
                        } else {
                            Picker("Profile", selection: $selectedProfileID) {
                                ForEach(profiles) { profile in
                                    Text(profile.name).tag(Optional(profile.id))
                                }
                            }
                        }
                    }
                }

                if let errorMessage {
                    Section {
                        Text(errorMessage).foregroundStyle(.red)
                    }
                }
            }
            .navigationTitle("Sign \(state.manifest.displayName)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Sign") { Task { await sign() } }
                        .disabled(isSigning || (!isAdHoc && selectedCertificateID == nil))
                }
            }
            .disabled(isSigning)
            .overlay {
                if isSigning {
                    ProgressView("Signing…")
                }
            }
            .task { await loadDefaults() }
        }
    }

    private func loadDefaults() async {
        certificates = (try? await dependencies.certificateVault.certificates()) ?? []
        profiles = (try? await dependencies.certificateVault.provisioningProfiles()) ?? []
        selectedCertificateID = try? await dependencies.certificateManager.defaultCertificate()?.id
        selectedProfileID = try? await dependencies.provisioningManager.defaultProfile(
            forBundleIdentifier: state.manifest.bundleIdentifier,
            teamIdentifier: nil
        )?.id
        if !certificates.isEmpty { isAdHoc = false }
    }

    private func sign() async {
        isSigning = true
        defer { isSigning = false }

        do {
            let configuration = try await buildConfiguration()
            let output = try await dependencies.signingPipeline.sign(
                originalIPAAt: state.originalIPAURL,
                outputName: state.manifest.displayName,
                configuration: configuration
            )

            let selectedCertificate = certificates.first { $0.id == selectedCertificateID }
            let selectedProfile = profiles.first { $0.id == selectedProfileID }
            let entry = LibraryEntry(
                id: state.manifest.bundleIdentifier,
                name: state.manifest.displayName,
                bundleIdentifier: state.manifest.bundleIdentifier,
                availableVersion: state.manifest.version,
                originalIPAPath: state.originalIPAURL.path,
                originalSHA256: state.originalSHA256,
                signedIPAPath: output.signedIPAURL.path,
                signedSHA256: output.signedSHA256,
                signingIdentityName: isAdHoc ? "Ad-Hoc" : selectedCertificate?.displayName,
                provisioningProfileName: selectedProfile?.name,
                signedAt: .now
            )
            try dependencies.libraryRepository.insert(entry)

            dismiss()
            onSuccess(successMessage(displayName: state.manifest.displayName, entitlementDiff: output.entitlementDiff))
        } catch {
            errorMessage = (error as? any SideforgeError)?.userFacingMessage ?? error.localizedDescription
        }
    }

    /// Summarizes the entitlement diff (spec item 10) rather than just saying "Signed" — added/
    /// removed/changed counts, when there's a diff to report at all.
    private func successMessage(displayName: String, entitlementDiff: EntitlementDiff?) -> String {
        var message = "Signed \(displayName). Installing isn't available yet — see Settings → Installation."
        guard let entitlementDiff else { return message }

        let changed = entitlementDiff.entries.filter { $0.changeKind != .unchanged }
        guard !changed.isEmpty else { return message }

        let added = changed.filter { $0.changeKind == .added }.count
        let removed = changed.filter { $0.changeKind == .removed }.count
        let modified = changed.filter { $0.changeKind == .changed }.count

        var parts: [String] = []
        if added > 0 { parts.append("\(added) added") }
        if removed > 0 { parts.append("\(removed) removed") }
        if modified > 0 { parts.append("\(modified) changed") }

        message += "\n\nEntitlements: " + parts.joined(separator: ", ") + "."
        return message
    }

    private func buildConfiguration() async throws -> SigningConfiguration {
        guard !isAdHoc else {
            return SigningConfiguration(isAdHoc: true)
        }

        guard let certificateID = selectedCertificateID, let certificate = certificates.first(where: { $0.id == certificateID }) else {
            throw SignSheetError(userFacingMessage: "Choose a certificate before signing.", technicalDetail: nil)
        }
        guard let password = try await dependencies.credentialStore.retrieveString(forKey: certificate.passwordCredentialKey) else {
            throw SignSheetError(userFacingMessage: "Couldn't read this certificate's password from the Keychain.", technicalDetail: nil)
        }

        let p12URL = dependencies.storage.url(for: .vault).appendingPathComponent(certificate.p12RelativePath)
        // Provisioning profile files are named "<id>.mobileprovision" by KeychainCertificateVault
        // — reconstructed here rather than exposed as its own stored field. A resolved-file-URL
        // accessor on CertificateVault would remove this duplication; worth doing before Phase 6.
        let profileURL = selectedProfileID.map {
            dependencies.storage.url(for: .vault).appendingPathComponent("\($0).mobileprovision")
        }

        return SigningConfiguration(
            p12Path: p12URL.path,
            p12Password: password,
            provisioningProfilePath: profileURL?.path
        )
    }
}

private struct SignSheetError: SideforgeError {
    let userFacingMessage: String
    let technicalDetail: String?
}
