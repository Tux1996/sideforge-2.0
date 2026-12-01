import GuardKit
import InstallKit
import SideforgeCore
import SwiftUI
import UIKit

/// Downloaded, signed, and installed apps — spec item 27. Reads real `LibraryEntry` records via
/// `SideforgeCore.LibraryRepository`; entries appear once `SignSheet` successfully signs
/// something. Rich actions (Re-sign, Update, Export, security report) are Phase 6 UI work.
struct LibraryView: View {
    @Environment(\.sideforgeDependencies) private var dependencies
    @Environment(ActivityStore.self) private var activityStore
    @State private var entries: [LibraryEntry] = []
    @State private var installingEntryID: String?
    @State private var errorMessage: String?
    @State private var entryPendingDeletion: LibraryEntry?
    @State private var resignState: ImportedAppState?
    @State private var isPreparingResign = false
    @State private var resignSuccessMessage: String?
    @State private var setup: SetupStatus?
    /// Bumped when iOS's installer has been opened, to drive a success haptic.
    @State private var handoffCount = 0

    var body: some View {
        NavigationStack {
            List {
                if let setup, !setup.isComplete {
                    SetupChecklistSection(status: setup)
                }
                if entries.isEmpty {
                    Section {
                        ContentUnavailableView {
                            Label("Your Library Is Empty", systemImage: "square.stack")
                        } description: {
                            Text("Apps you sign or install with Sideforge will show up here.")
                        }
                        .listRowBackground(Color.clear)
                    }
                } else {
                    Section {
                        ForEach(entries) { entry in
                            row(for: entry)
                                .swipeActions(edge: .trailing) {
                                    Button("Delete", role: .destructive) {
                                        entryPendingDeletion = entry
                                    }
                                    if entry.signedIPAPath != nil {
                                        Button("Install") {
                                            Task { await install(entry) }
                                        }
                                        .tint(.blue)
                                        .disabled(installingEntryID == entry.id)
                                    }
                                }
                                .swipeActions(edge: .leading) {
                                    if entry.originalIPAPath != nil {
                                        Button("Re-sign") {
                                            Task { await resign(entry) }
                                        }
                                        .tint(.orange)
                                    }
                                }
                                .contextMenu {
                                    if entry.signedIPAPath != nil {
                                        Button("Install", systemImage: "arrow.down.app") {
                                            Task { await install(entry) }
                                        }
                                        .disabled(installingEntryID == entry.id)
                                    }
                                    if entry.originalIPAPath != nil {
                                        Button("Re-sign", systemImage: "signature") {
                                            Task { await resign(entry) }
                                        }
                                    }
                                    Button("Delete", systemImage: "trash", role: .destructive) {
                                        entryPendingDeletion = entry
                                    }
                                }
                        }
                    }
                }
            }
            .navigationTitle("Library")
            .sensoryFeedback(.success, trigger: handoffCount)
            .sensoryFeedback(.error, trigger: errorMessage) { _, new in new != nil }
            .onAppear(perform: reload)
            .overlay {
                if isPreparingResign {
                    ProgressView("Inspecting…")
                }
            }
            .sheet(item: $resignState) { state in
                if let dependencies {
                    SignSheet(state: state, dependencies: dependencies) { message in
                        resignSuccessMessage = message
                        reload()
                    }
                }
            }
            .alert(
                "Something Went Wrong",
                isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })
            ) {
                Button("OK") { errorMessage = nil }
            } message: {
                Text(errorMessage ?? "")
            }
            .alert(
                "Signed",
                isPresented: Binding(get: { resignSuccessMessage != nil }, set: { if !$0 { resignSuccessMessage = nil } })
            ) {
                Button("OK") { resignSuccessMessage = nil }
            } message: {
                Text(resignSuccessMessage ?? "")
            }
            .confirmationDialog(
                "Delete app?",
                isPresented: Binding(get: { entryPendingDeletion != nil }, set: { if !$0 { entryPendingDeletion = nil } }),
                titleVisibility: .visible,
                presenting: entryPendingDeletion
            ) { entry in
                Button("Delete \(entry.name)", role: .destructive) { delete(entry) }
            } message: { _ in
                Text("Removes it from your Library and deletes its imported and signed files from this device. An already-installed copy on your phone isn't affected.")
            }
        }
    }

    private func row(for entry: LibraryEntry) -> some View {
        HStack(spacing: 12) {
            AppIconView(name: entry.name, size: 44, iconURL: entry.iconURL)
            VStack(alignment: .leading, spacing: 2) {
                Text(entry.name).font(.headline)
                Text(entry.bundleIdentifier).font(.caption).foregroundStyle(.secondary)
                if let expiresAt = entry.signingExpiresAt {
                    let urgency = SigningExpiry.urgency(expiresAt: expiresAt)
                    Label(SigningExpiry.description(expiresAt: expiresAt), systemImage: urgency.systemImage)
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(urgency.color)
                } else if let signingIdentityName = entry.signingIdentityName {
                    Text("Signed with \(signingIdentityName)").font(.caption2).foregroundStyle(.secondary)
                }
                if let classification = entry.lastGuardClassification.flatMap(RiskClassification.init(rawValue:)) {
                    Label(classification.displayName, systemImage: classification.systemImage)
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(classification.color)
                }
            }
        }
        .padding(.vertical, 4)
    }

    private func reload() {
        guard let dependencies else { return }
        entries = (try? dependencies.libraryRepository.fetchAll()) ?? []
        Task { setup = await SetupStatus.load(dependencies: dependencies) }
    }

    /// Re-inspects the original IPA still on disk and opens the Sign sheet on it — the one-tap
    /// answer to "this app is about to expire", without going back through Discover. The
    /// original is the right input (not the signed copy): signing already-signed bundles layers
    /// signatures instead of replacing them.
    private func resign(_ entry: LibraryEntry) async {
        guard let dependencies, let path = entry.originalIPAPath else { return }
        let url = dependencies.storage.url(for: .originals).appendingPathComponent((path as NSString).lastPathComponent)
        guard FileManager.default.fileExists(atPath: url.path) else {
            errorMessage = "The original IPA for \(entry.name) is no longer on this device, so it can't be re-signed. Import it again from Discover."
            return
        }
        isPreparingResign = true
        defer { isPreparingResign = false }
        do {
            resignState = try await IPAImportInspection.inspect(sourceFileURL: url, iconURL: entry.iconURL, dependencies: dependencies)
        } catch {
            errorMessage = (error as? any SideforgeError)?.userFacingMessage ?? error.localizedDescription
        }
    }

    /// Removes the Library row first and only then its files — if the database delete fails the
    /// files are still there and the entry still works, rather than a row pointing at nothing.
    private func delete(_ entry: LibraryEntry) {
        guard let dependencies else { return }
        do {
            try dependencies.libraryRepository.delete(entry)
        } catch {
            errorMessage = "Couldn't remove \(entry.name): \(error.localizedDescription)"
            return
        }
        LibraryFiles.deleteFiles(for: entry, in: dependencies.storage)
        ExpiryReminders.shared.cancel(bundleIdentifier: entry.bundleIdentifier)
        reload()
    }

    /// Uploads the signed IPA to the user's configured relay server (see
    /// `RelayInstallSettingsView`/`InstallKit.RelayInstaller` for why Install needs one at all),
    /// then hands the real `itms-services://` link it returns off to the system via
    /// `UIApplication.open`. Tapping this only works on a real device: the iOS Simulator has no
    /// OS-level installer daemon to receive the handoff at all.
    ///
    /// The Activity record this posts deliberately never reaches `.installed` — once handed off,
    /// Sideforge has no way to learn whether the OS installer actually completed. It's left at
    /// `.installing` rather than guessed at, honestly reflecting what Sideforge does and doesn't
    /// know.
    private func install(_ entry: LibraryEntry) async {
        guard let dependencies, let signedIPAPath = entry.signedIPAPath else { return }
        guard let installer = dependencies.currentInstaller() else {
            errorMessage = "Configure a relay server in Settings → Installation before installing."
            return
        }
        installingEntryID = entry.id
        defer { installingEntryID = nil }

        let recordID = activityStore.begin(
            ActivityRecord(appName: entry.name, kind: .installation, state: .installing, statusDescription: "Uploading to relay server…")
        )

        do {
            // `.lastPathComponent` handles both the current (filename-only) and legacy
            // (absolute-path) forms of `signedIPAPath` correctly — a bare filename is its own
            // last path component, so this isn't a version-specific branch, just a more robust
            // read of whatever's stored.
            let ipaURL = dependencies.storage.url(for: .signed).appendingPathComponent((signedIPAPath as NSString).lastPathComponent)
            let package = SignedPackage(
                ipaURL: ipaURL,
                sha256: entry.signedSHA256 ?? "",
                bundleIdentifier: entry.bundleIdentifier,
                version: entry.availableVersion ?? entry.installedVersion ?? "",
                displayName: entry.name
            )
            let handoff = try await installer.install(package) { fraction in
                // Called from URLSession's delegate queue — hop to the main actor, where
                // `ActivityStore` lives, to publish it.
                Task { @MainActor in
                    activityStore.update(id: recordID) {
                        $0.fractionCompleted = fraction
                        $0.statusDescription = "Uploading to relay… \(Int(fraction * 100))%"
                    }
                }
            }
            guard case .openURL(let url) = handoff else { return }
            activityStore.update(id: recordID) {
                $0.state = .installing
                $0.statusDescription = "Opening the iOS installer…"
            }
            // SwiftUI's `openURL` environment action — a fire-and-forget call with no completion
            // handler — is unreliable for special URL schemes like `itms-services://` on recent
            // iOS versions (confirmed via developer reports: `UIApplication.shared.open` without
            // an explicit completion handler silently no-ops in the same way). Calling the UIKit
            // API directly, with a completion handler, is the documented workaround.
            let didOpen = await withCheckedContinuation { (continuation: CheckedContinuation<Bool, Never>) in
                UIApplication.shared.open(url, options: [:]) { success in
                    continuation.resume(returning: success)
                }
            }
            // Sideforge can't observe whether the user confirms iOS's own install prompt or
            // whether it then completes, so this stops at "handed off" rather than guessing
            // "installed" — see `PipelineState.handedOff`.
            activityStore.update(id: recordID) {
                if didOpen {
                    handoffCount += 1
                    $0.state = .handedOff
                    $0.fractionCompleted = 1
                    $0.statusDescription = "Handed off to iOS — confirm the install prompt."
                } else {
                    $0.state = .failed
                    $0.statusDescription = "iOS couldn't open the install link."
                    $0.failureReason = "iOS refused to open the install link. Check that your relay server's address is correct and reachable."
                }
            }
        } catch {
            let message = (error as? any SideforgeError)?.userFacingMessage ?? error.localizedDescription
            activityStore.update(id: recordID) {
                $0.state = .failed
                $0.statusDescription = "Couldn't start the install."
                $0.failureReason = message
            }
            errorMessage = message
        }
    }
}

#Preview {
    LibraryView()
}

private extension SigningExpiry.Urgency {
    var color: Color {
        switch self {
        case .expired, .critical: .red
        case .warning: .orange
        case .ok: .secondary
        }
    }

    var systemImage: String {
        switch self {
        case .expired, .critical: "exclamationmark.triangle.fill"
        case .warning: "clock.badge.exclamationmark"
        case .ok: "clock"
        }
    }
}
