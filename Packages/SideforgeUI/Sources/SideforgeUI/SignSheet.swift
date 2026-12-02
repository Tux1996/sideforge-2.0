import GuardKit
import SideforgeCore
import SigningKit
import SwiftUI
import UniformTypeIdentifiers
import VaultKit

/// Spec items 23/24's Basic and Advanced Signing Modes. `SigningConfiguration` (`SigningKit`)
/// has carried every field below since Phase 1, but only the ad-hoc/certificate/profile picker
/// was ever exposed in the UI — Phase 6 closes that gap for real, wiring the genuinely-already-
/// forwarded (`ZsignSigningEngine.swift`) `bundleIdentifierOverride`/`displayNameOverride`
/// (Basic) and `versionOverride`/`entitlementsFilePath`/`removeExistingProvisioning`/dylib
/// inject-remove lists (Advanced) straight through. `buildNumberOverride` is the one field that
/// needed a real backend fix first (`SigningPipeline.applyBuildNumberOverride`) rather than just
/// UI — see its doc comment.
struct SignSheet: View {
    let state: ImportedAppState
    let dependencies: SideforgeDependencies
    var onSuccess: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var mode: Mode = .basic
    @State private var isAdHoc = true
    @State private var certificates: [SigningCertificate] = []
    @State private var profiles: [ProvisioningProfileInfo] = []
    @State private var selectedCertificateID: String?
    @State private var selectedProfileID: String?
    @State private var isSigning = false
    @State private var errorMessage: String?
    @State private var didSignSuccessfully = false
    @State private var existingEntry: LibraryEntry?
    @State private var pendingSecurityDiff: GuardReportDiff?
    @State private var isShowingSecurityDiff = false

    // Basic overrides (spec item 23)
    @State private var bundleIdentifierOverride = ""
    @State private var displayNameOverride = ""

    // Advanced overrides (spec item 24)
    @State private var versionOverride = ""
    @State private var buildNumberOverride = ""
    @State private var entitlementsFilePath = ""
    @State private var removeExistingProvisioning = false
    @State private var dylibPathsToInject = ""
    @State private var dylibIdentifiersToRemove = ""
    @State private var isPickingEntitlements = false
    @State private var isPickingDylibs = false
    /// Where files picked for this signing run were copied (security-scoped picker URLs can't be
    /// handed to the signing engine as plain paths). Removed once signing finishes or the sheet closes.
    @State private var pickedAssetsWorkspace: URL?

    private enum Mode: String, CaseIterable {
        case basic = "Basic"
        case advanced = "Advanced"
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Mode", selection: $mode) {
                        ForEach(Mode.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .listRowInsets(EdgeInsets())
                    .padding(.vertical, 4)
                }
                .listRowBackground(Color.clear)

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
                            if certificates.first(where: { $0.id == selectedCertificateID })?.isExpired == true {
                                Label("This certificate has expired — apps signed with it won't install.", systemImage: "exclamationmark.triangle.fill")
                                    .font(.caption)
                                    .foregroundStyle(.orange)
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
                            if profiles.first(where: { $0.id == selectedProfileID })?.isExpired == true {
                                Label("This provisioning profile has expired — apps signed with it won't install.", systemImage: "exclamationmark.triangle.fill")
                                    .font(.caption)
                                    .foregroundStyle(.orange)
                            }
                            // The "profile cannot be installed on this device" error, caught before
                            // signing rather than after a failed install. Only possible once the user
                            // has told Sideforge this phone's UDID (Settings → Devices).
                            if let profile = profiles.first(where: { $0.id == selectedProfileID }),
                               let udid = DeviceSettings.thisDeviceUDID,
                               DeviceCoverage.profile(profile, coversUDID: udid) == false {
                                Label("This profile doesn't list this phone, so apps signed with it won't install here. Pick another profile, or add this device in your Apple Developer account and re-import.", systemImage: "xmark.octagon.fill")
                                    .font(.caption)
                                    .foregroundStyle(.red)
                            }
                        }
                    }
                }

                Section {
                    TextField("Bundle Identifier Override", text: $bundleIdentifierOverride)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    TextField("Display Name Override", text: $displayNameOverride)
                } header: {
                    Text("Customize")
                } footer: {
                    if isBundleIdentifierOverrideInvalid {
                        Text("That isn't a valid bundle identifier — use letters, digits, and hyphens separated by dots, like com.example.app.")
                            .foregroundStyle(.red)
                    } else {
                        Text("Leave blank to keep the app's own bundle identifier and name.")
                    }
                }

                if mode == .advanced {
                    Section("Version") {
                        TextField("Version Override (e.g. 1.2.3)", text: $versionOverride)
                        TextField("Build Number Override", text: $buildNumberOverride)
                            .keyboardType(.numbersAndPunctuation)
                    }

                    Section {
                        LabeledContent("Entitlements File") {
                            Text(entitlementsFilePath.isEmpty ? "None" : (entitlementsFilePath as NSString).lastPathComponent)
                                .foregroundStyle(.secondary)
                        }
                        Button("Choose Entitlements File…") { isPickingEntitlements = true }
                        if !entitlementsFilePath.isEmpty {
                            Button("Remove Entitlements File", role: .destructive) { entitlementsFilePath = "" }
                        }
                        Toggle("Remove Existing Provisioning", isOn: $removeExistingProvisioning)
                    } header: {
                        Text("Entitlements & Provisioning")
                    }

                    Section {
                        ForEach(injectedDylibPaths, id: \.self) { path in
                            Text((path as NSString).lastPathComponent)
                        }
                        .onDelete { offsets in
                            var paths = injectedDylibPaths
                            paths.remove(atOffsets: offsets)
                            dylibPathsToInject = paths.joined(separator: "\n")
                        }
                        Button("Add Dylib to Inject…") { isPickingDylibs = true }
                        TextField("Identifiers to remove, one per line", text: $dylibIdentifiersToRemove, axis: .vertical)
                    } header: {
                        Text("Dynamic Libraries")
                    } footer: {
                        Text("Rarely needed. Injecting or removing dylibs changes the app's runtime behavior directly.")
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
                        .disabled(isSigning || (!isAdHoc && selectedCertificateID == nil) || isBundleIdentifierOverrideInvalid)
                }
            }
            .disabled(isSigning)
            .overlay {
                if isSigning {
                    ProgressView("Signing…")
                }
            }
            .task { await loadDefaults() }
            .onDisappear { cleanUpPickedAssets() }
            .fileImporter(isPresented: $isPickingEntitlements, allowedContentTypes: [.propertyList, .xml]) { result in
                if case .success(let url) = result { importEntitlements(url) }
            }
            .fileImporter(
                isPresented: $isPickingDylibs,
                allowedContentTypes: [UTType(filenameExtension: "dylib") ?? .data],
                allowsMultipleSelection: true
            ) { result in
                if case .success(let urls) = result { importDylibs(urls) }
            }
            .sensoryFeedback(.success, trigger: didSignSuccessfully)
            .sheet(isPresented: $isShowingSecurityDiff) {
                if let pendingSecurityDiff {
                    SecurityDiffView(
                        appDisplayName: state.manifest.displayName,
                        diff: pendingSecurityDiff,
                        onContinue: {
                            isShowingSecurityDiff = false
                            Task { await performSign() }
                        },
                        onCancel: { isShowingSecurityDiff = false }
                    )
                }
            }
        }
    }

    private var isBundleIdentifierOverrideInvalid: Bool {
        let trimmed = bundleIdentifierOverride.trimmingCharacters(in: .whitespaces)
        return !trimmed.isEmpty && !BundleIdentifierValidator.isValid(trimmed)
    }

    private var injectedDylibPaths: [String] {
        dylibPathsToInject.split(separator: "\n").map { String($0) }.filter { !$0.isEmpty }
    }

    /// Copies a picked file somewhere the signing engine can read it by plain path — a
    /// security-scoped picker URL is only valid while access is held, and the engine takes paths.
    private func copyIntoPickedAssets(_ url: URL) throws -> URL {
        let didAccess = url.startAccessingSecurityScopedResource()
        defer { if didAccess { url.stopAccessingSecurityScopedResource() } }
        let workspace = try pickedAssetsWorkspace ?? dependencies.storage.makeTemporaryWorkspace()
        pickedAssetsWorkspace = workspace
        let destination = workspace.appendingPathComponent(url.lastPathComponent)
        if FileManager.default.fileExists(atPath: destination.path) {
            try FileManager.default.removeItem(at: destination)
        }
        try FileManager.default.copyItem(at: url, to: destination)
        return destination
    }

    private func importEntitlements(_ url: URL) {
        do {
            entitlementsFilePath = try copyIntoPickedAssets(url).path
        } catch {
            errorMessage = "Couldn't read that entitlements file: \(error.localizedDescription)"
        }
    }

    private func importDylibs(_ urls: [URL]) {
        do {
            let copied = try urls.map { try copyIntoPickedAssets($0).path }
            dylibPathsToInject = (injectedDylibPaths + copied).joined(separator: "\n")
        } catch {
            errorMessage = "Couldn't read that dylib: \(error.localizedDescription)"
        }
    }

    private func cleanUpPickedAssets() {
        guard let pickedAssetsWorkspace else { return }
        try? FileManager.default.removeItem(at: pickedAssetsWorkspace)
        self.pickedAssetsWorkspace = nil
    }

    private func loadDefaults() async {
        certificates = (try? await dependencies.certificateVault.certificates()) ?? []
        profiles = (try? await dependencies.certificateVault.provisioningProfiles()) ?? []

        // A pinned Signing Defaults preference wins when it still points at something real;
        // otherwise fall back to SigningKit's own "newest non-expired" heuristic exactly as
        // before — pinning a since-deleted certificate/profile should never produce a dead end.
        if let pinnedCertificateID = SigningDefaultsSettings.preferredCertificateID,
           certificates.contains(where: { $0.id == pinnedCertificateID }) {
            selectedCertificateID = pinnedCertificateID
        } else {
            selectedCertificateID = try? await dependencies.certificateManager.defaultCertificate()?.id
        }

        if let pinnedProfileID = SigningDefaultsSettings.preferredProvisioningProfileID,
           profiles.contains(where: { $0.id == pinnedProfileID }) {
            selectedProfileID = pinnedProfileID
        } else {
            selectedProfileID = try? await dependencies.provisioningManager.defaultProfile(
                forBundleIdentifier: state.manifest.bundleIdentifier,
                teamIdentifier: nil
            )?.id
        }

        if SigningDefaultsSettings.alwaysUseAdHoc {
            isAdHoc = true
        } else if !certificates.isEmpty {
            isAdHoc = false
        }

        if SigningDefaultsSettings.defaultToAdvancedMode {
            mode = .advanced
        }
    }

    /// Entry point for the "Sign" button. Checks whether this app is already in the Library
    /// (i.e. this is signing an *update*, not a first install) and, if the fresh Guard scan
    /// differs from the report saved for whatever's currently installed, shows the Security Diff
    /// interstitial before committing to signing — `performSign()` only runs directly when
    /// there's nothing new to review.
    private func sign() async {
        existingEntry = try? dependencies.libraryRepository.fetch(bundleIdentifier: state.manifest.bundleIdentifier)

        if let existingEntry, let priorPath = existingEntry.installedGuardReportPath,
           let priorReport = dependencies.guardReportStore.load(relativePath: priorPath) {
            let diff = GuardReportDiff.compute(previous: priorReport, current: state.report)
            if !diff.isEmpty {
                pendingSecurityDiff = diff
                isShowingSecurityDiff = true
                return
            }
        }

        await performSign()
    }

    private func performSign() async {
        isSigning = true
        defer { isSigning = false }

        do {
            // Settings → Advanced's "Require Face ID/Touch ID Before Signing" — an *optional*
            // gate (spec item 5), so it only ever adds friction when biometrics are actually
            // available; it never blocks signing on a device without Face ID/Touch ID enrolled.
            if AdvancedSettings.requireBiometricsBeforeSigning, dependencies.biometricAuthenticator.canAuthenticate() {
                try await dependencies.biometricAuthenticator.authenticate(reason: "Authenticate to sign \(state.manifest.displayName)")
            }

            let configuration = try await buildConfiguration()
            let output = try await dependencies.signingPipeline.sign(
                originalIPAAt: state.originalIPAURL,
                outputName: state.manifest.displayName,
                configuration: configuration
            )

            let selectedCertificate = certificates.first { $0.id == selectedCertificateID }
            let selectedProfile = profiles.first { $0.id == selectedProfileID }

            // Re-signing an app already in the Library must update that same row, not insert a
            // second one — `LibraryEntry.id` is unique-constrained on the bundle identifier, so
            // constructing a brand-new instance here would conflict with the existing row rather
            // than replacing it. `existingEntry` is the same SwiftData-managed reference `sign()`
            // already fetched; mutating it in place and re-inserting the same object is a legal,
            // idempotent no-op against `modelContext.insert` and simply persists the mutations.
            let entry = existingEntry ?? LibraryEntry(id: state.manifest.bundleIdentifier, name: state.manifest.displayName, bundleIdentifier: state.manifest.bundleIdentifier)
            // Each signing run writes a brand-new, uniquely-named IPA — remember the one this
            // replaces so it can be deleted once the new one is safely recorded, instead of
            // orphaning a full copy of the app in `Signed/` on every re-sign.
            let previousSignedFileName = entry.signedIPAPath.map { ($0 as NSString).lastPathComponent }
            entry.name = state.manifest.displayName
            entry.availableVersion = state.manifest.version
            entry.originalIPAPath = state.originalIPAURL.lastPathComponent
            entry.originalSHA256 = state.originalSHA256
            entry.signedIPAPath = output.signedIPAURL.lastPathComponent
            entry.signedSHA256 = output.signedSHA256
            entry.signingIdentityName = isAdHoc ? "Ad-Hoc" : selectedCertificate?.displayName
            entry.provisioningProfileName = selectedProfile?.name
            entry.signedAt = .now
            entry.installedGuardReportPath = try? dependencies.guardReportStore.save(state.report, forSHA256: output.signedSHA256)
            // Ad-hoc signing has no certificate or profile to lapse, so nothing to track.
            entry.signingExpiresAt = isAdHoc
                ? nil
                : SigningExpiry.earliest(selectedProfile?.expirationDate, selectedCertificate?.expirationDate)
            entry.iconURL = state.iconURL ?? entry.iconURL
            entry.lastGuardScore = state.report.score
            entry.lastGuardClassification = state.report.classification.rawValue
            try dependencies.libraryRepository.insert(entry)

            await ExpiryReminders.shared.schedule(
                appName: entry.name,
                bundleIdentifier: entry.bundleIdentifier,
                expiresAt: entry.signingExpiresAt
            )

            if let previousSignedFileName, previousSignedFileName != output.signedIPAURL.lastPathComponent {
                try? FileManager.default.removeItem(
                    at: dependencies.storage.url(for: .signed).appendingPathComponent(previousSignedFileName)
                )
            }

            didSignSuccessfully = true
            dismiss()
            onSuccess(successMessage(displayName: state.manifest.displayName, entitlementDiff: output.entitlementDiff))
        } catch {
            errorMessage = (error as? any SideforgeError)?.userFacingMessage ?? error.localizedDescription
        }
    }

    /// Summarizes the entitlement diff (spec item 10) rather than just saying "Signed" — added/
    /// removed/changed counts, when there's a diff to report at all.
    private func successMessage(displayName: String, entitlementDiff: EntitlementDiff?) -> String {
        var message = "Signed \(displayName). Swipe left on it in Library to install."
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
        var configuration: SigningConfiguration
        if isAdHoc {
            configuration = SigningConfiguration(isAdHoc: true)
        } else {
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

            configuration = SigningConfiguration(
                p12Path: p12URL.path,
                p12Password: password,
                provisioningProfilePath: profileURL?.path
            )
        }

        applyOverrides(to: &configuration)
        return configuration
    }

    private func applyOverrides(to configuration: inout SigningConfiguration) {
        let trimmedBundleID = bundleIdentifierOverride.trimmingCharacters(in: .whitespaces)
        let trimmedDisplayName = displayNameOverride.trimmingCharacters(in: .whitespaces)
        configuration.bundleIdentifierOverride = trimmedBundleID.isEmpty ? nil : trimmedBundleID
        configuration.displayNameOverride = trimmedDisplayName.isEmpty ? nil : trimmedDisplayName

        guard mode == .advanced else { return }

        let trimmedVersion = versionOverride.trimmingCharacters(in: .whitespaces)
        let trimmedBuildNumber = buildNumberOverride.trimmingCharacters(in: .whitespaces)
        let trimmedEntitlementsPath = entitlementsFilePath.trimmingCharacters(in: .whitespaces)
        configuration.versionOverride = trimmedVersion.isEmpty ? nil : trimmedVersion
        configuration.buildNumberOverride = trimmedBuildNumber.isEmpty ? nil : trimmedBuildNumber
        configuration.entitlementsFilePath = trimmedEntitlementsPath.isEmpty ? nil : trimmedEntitlementsPath
        configuration.removeExistingProvisioning = removeExistingProvisioning
        configuration.dylibPathsToInject = Self.lines(from: dylibPathsToInject)
        configuration.dylibIdentifiersToRemove = Self.lines(from: dylibIdentifiersToRemove)
    }

    private static func lines(from text: String) -> [String] {
        text.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }
}

private struct SignSheetError: SideforgeError {
    let userFacingMessage: String
    let technicalDetail: String?
}
