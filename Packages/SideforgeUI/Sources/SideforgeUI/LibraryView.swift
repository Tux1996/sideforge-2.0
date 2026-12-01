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

    var body: some View {
        NavigationStack {
            Group {
                if entries.isEmpty {
                    ContentUnavailableView {
                        Label("Your Library Is Empty", systemImage: "square.stack")
                    } description: {
                        Text("Apps you sign or install with Sideforge will show up here.")
                    }
                } else {
                    List(entries) { entry in
                        HStack(spacing: 12) {
                            AppIconView(name: entry.name, size: 44)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(entry.name).font(.headline)
                                Text(entry.bundleIdentifier).font(.caption).foregroundStyle(.secondary)
                                if let signingIdentityName = entry.signingIdentityName {
                                    Text("Signed with \(signingIdentityName)").font(.caption2).foregroundStyle(.secondary)
                                }
                            }
                        }
                        .padding(.vertical, 4)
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
                        .contextMenu {
                            if entry.signedIPAPath != nil {
                                Button("Install", systemImage: "arrow.down.app") {
                                    Task { await install(entry) }
                                }
                                .disabled(installingEntryID == entry.id)
                            }
                            Button("Delete", systemImage: "trash", role: .destructive) {
                                entryPendingDeletion = entry
                            }
                        }
                    }
                }
            }
            .navigationTitle("Library")
            .onAppear(perform: reload)
            .alert(
                "Couldn't Start Install",
                isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })
            ) {
                Button("OK") { errorMessage = nil }
            } message: {
                Text(errorMessage ?? "")
            }
            .confirmationDialog(
                "Delete \(entryPendingDeletion?.name ?? "this app")?",
                isPresented: Binding(get: { entryPendingDeletion != nil }, set: { if !$0 { entryPendingDeletion = nil } }),
                titleVisibility: .visible
            ) {
                Button("Delete", role: .destructive) {
                    if let entry = entryPendingDeletion { delete(entry) }
                    entryPendingDeletion = nil
                }
            } message: {
                Text("Removes it from your Library and deletes its imported and signed files from this device. An already-installed copy on your phone isn't affected.")
            }
        }
    }

    private func reload() {
        guard let dependencies else { return }
        entries = (try? dependencies.libraryRepository.fetchAll()) ?? []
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
            let handoff = try await installer.install(package)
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
