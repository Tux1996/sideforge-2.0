import SideforgeCore
import SwiftUI

/// Real, on-device storage usage — every subdirectory `SideforgeStorage` has reserved since
/// Phase 1. Only `Cache/` and `Temporary/` are ever clearable from here, matching
/// `ARCHITECTURE.md`'s own storage-layout doc comments ("re-derivable data" / "extraction
/// workspaces, cleaned aggressively") — `Originals/Signed/Vault/Rules` hold real user data (or
/// are already user-managed via the Security screen) and are never touched by this screen.
struct StorageView: View {
    @Environment(\.sideforgeDependencies) private var dependencies
    @State private var sizesByDirectory: [SideforgeCore.SideforgeStorage.Directory: Int64] = [:]
    @State private var isClearingCache = false
    @State private var isClearingTemporary = false
    @State private var isPresentingClearCacheConfirmation = false
    @State private var isPresentingClearTemporaryConfirmation = false
    @State private var isPresentingOrphanConfirmation = false
    @State private var orphanStatus: String?

    private static let byteFormatter: ByteCountFormatter = {
        let formatter = ByteCountFormatter()
        formatter.countStyle = .file
        return formatter
    }()

    var body: some View {
        Form {
            Section("On-Device Storage") {
                ForEach(SideforgeCore.SideforgeStorage.Directory.allCases, id: \.self) { directory in
                    LabeledContent(directory.rawValue, value: Self.byteFormatter.string(fromByteCount: sizesByDirectory[directory] ?? 0))
                }
            }

            Section {
                Button("Clear Cache") { isPresentingClearCacheConfirmation = true }
                    .disabled(isClearingCache)
                Button("Clear Temporary Files") { isPresentingClearTemporaryConfirmation = true }
                    .disabled(isClearingTemporary)
            } footer: {
                Text("Both are safe to clear — Cache holds re-fetchable data like downloaded catalog listings (your added sources are kept), Temporary holds extraction workspaces from in-progress or finished operations. Neither affects your imported/signed IPAs, certificates, or rule files.")
            }

            Section {
                Button("Remove Orphaned Files") { isPresentingOrphanConfirmation = true }
                if let orphanStatus {
                    Text(orphanStatus).font(.caption).foregroundStyle(.secondary)
                }
            } footer: {
                Text("Deletes imported and signed IPAs and Guard reports that no app in your Library uses any more — for example, apps you imported but never signed. Anything touched in the last 24 hours is kept, so an app you're in the middle of signing is never removed.")
            }
        }
        .navigationTitle("Storage")
        .task { await reload() }
        .confirmationDialog("Clear Cache?", isPresented: $isPresentingClearCacheConfirmation, titleVisibility: .visible) {
            Button("Clear Cache", role: .destructive) { Task { await clear(.cache) } }
        }
        .confirmationDialog("Clear Temporary Files?", isPresented: $isPresentingClearTemporaryConfirmation, titleVisibility: .visible) {
            Button("Clear Temporary Files", role: .destructive) { Task { await clear(.temporary) } }
        }
        .confirmationDialog("Remove orphaned files?", isPresented: $isPresentingOrphanConfirmation, titleVisibility: .visible) {
            Button("Remove Orphaned Files", role: .destructive) { Task { await removeOrphans() } }
        }
    }

    private func removeOrphans() async {
        guard let dependencies else { return }
        let entries = (try? dependencies.libraryRepository.fetchAll()) ?? []
        let freed = LibraryFiles.deleteOrphans(referencedBy: entries, in: dependencies.storage)
        orphanStatus = freed > 0
            ? "Freed \(Self.byteFormatter.string(fromByteCount: freed))."
            : "Nothing to remove."
        await reload()
    }

    private func reload() async {
        guard let storage = dependencies?.storage else { return }
        var sizes: [SideforgeCore.SideforgeStorage.Directory: Int64] = [:]
        for directory in SideforgeCore.SideforgeStorage.Directory.allCases {
            sizes[directory] = Self.directorySize(at: storage.url(for: directory))
        }
        sizesByDirectory = sizes
    }

    private func clear(_ directory: SideforgeCore.SideforgeStorage.Directory) async {
        guard let storage = dependencies?.storage else { return }
        if directory == .cache { isClearingCache = true }
        if directory == .temporary { isClearingTemporary = true }
        defer {
            isClearingCache = false
            isClearingTemporary = false
        }

        if directory == .cache {
            // Keeps the user's added sources and the privacy log, which live in `Cache/` but
            // aren't re-derivable — wiping the whole folder used to delete every source.
            storage.clearDisposableCache()
        } else {
            let url = storage.url(for: directory)
            if let contents = try? FileManager.default.contentsOfDirectory(at: url, includingPropertiesForKeys: nil) {
                for item in contents {
                    try? FileManager.default.removeItem(at: item)
                }
            }
        }
        await reload()
    }

    private static func directorySize(at url: URL) -> Int64 {
        guard let enumerator = FileManager.default.enumerator(
            at: url,
            includingPropertiesForKeys: [.fileSizeKey, .isDirectoryKey],
            options: [.skipsHiddenFiles]
        ) else { return 0 }

        var total: Int64 = 0
        for case let fileURL as URL in enumerator {
            guard let values = try? fileURL.resourceValues(forKeys: [.fileSizeKey, .isDirectoryKey]), values.isDirectory != true else { continue }
            total += Int64(values.fileSize ?? 0)
        }
        return total
    }
}
