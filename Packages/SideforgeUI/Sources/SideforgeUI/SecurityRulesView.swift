import GuardKit
import SwiftUI
import UniformTypeIdentifiers

/// Manages the rule files `RuleBasedMalwareRuleScanner` loads from `SideforgeStorage.Directory
/// .rules` — bundled starter rules (honestly labeled illustrative, not a real malware database —
/// see `BundledMalwareRules`) plus anything the user imports. Always reloads straight from disk
/// (`RuleFileLoader.loadRules(from:)`) rather than caching anything, so this screen and the next
/// IPA import always agree about what's actually loaded.
struct SecurityRulesView: View {
    @Environment(\.sideforgeDependencies) private var dependencies
    @State private var fileNames: [String] = []
    @State private var loadResult: RuleFileLoader.LoadResult?
    @State private var isImporting = false
    @State private var errorMessage: String?

    private static let jsonContentType = UTType(filenameExtension: "json") ?? .data

    var body: some View {
        List {
            Section {
                if let loadResult {
                    Label("\(loadResult.rules.count) rule\(loadResult.rules.count == 1 ? "" : "s") loaded", systemImage: "checkmark.shield")
                        .foregroundStyle(.secondary)
                }
            } footer: {
                Text("Sideforge's rule engine is YARA-inspired, not YARA-compatible — it can't load .yar files. Its bundled rules are illustrative only, not a real malware database. See SECURITY.md.")
            }

            if let loadResult, !loadResult.diagnostics.isEmpty {
                Section("Skipped While Loading") {
                    ForEach(loadResult.diagnostics, id: \.self) { diagnostic in
                        Text(diagnostic).font(.caption).foregroundStyle(.orange)
                    }
                }
            }

            Section("Rule Files") {
                if fileNames.isEmpty {
                    ContentUnavailableView {
                        Label("No Rule Files", systemImage: "doc.text.magnifyingglass")
                    } description: {
                        Text("Import a rule file to enable malware rule matching.")
                    }
                } else {
                    ForEach(fileNames, id: \.self) { fileName in
                        Text(fileName).font(.system(.body, design: .monospaced))
                            .swipeActions {
                                Button("Delete", role: .destructive) { Task { await remove(fileName) } }
                            }
                    }
                }
            }
        }
        .navigationTitle("Security")
        .toolbar {
            Button { isImporting = true } label: {
                Label("Import Rule File", systemImage: "plus")
            }
        }
        .fileImporter(isPresented: $isImporting, allowedContentTypes: [Self.jsonContentType]) { result in
            if case let .success(url) = result {
                Task { await importRuleFile(from: url) }
            }
        }
        .task { await reload() }
        .alert(
            "Import Failed",
            isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })
        ) {
            Button("OK") { errorMessage = nil }
        } message: {
            Text(errorMessage ?? "")
        }
    }

    private func reload() async {
        guard let dependencies else { return }
        let directory = dependencies.storage.url(for: .rules)
        fileNames = ((try? FileManager.default.contentsOfDirectory(atPath: directory.path)) ?? []).filter { $0.hasSuffix(".json") }.sorted()
        loadResult = RuleFileLoader.loadRules(from: directory)
    }

    private func importRuleFile(from url: URL) async {
        guard let dependencies else { return }
        let didAccess = url.startAccessingSecurityScopedResource()
        defer { if didAccess { url.stopAccessingSecurityScopedResource() } }

        let destination = dependencies.storage.url(for: .rules).appendingPathComponent(url.lastPathComponent)
        do {
            if FileManager.default.fileExists(atPath: destination.path) {
                try FileManager.default.removeItem(at: destination)
            }
            try FileManager.default.copyItem(at: url, to: destination)
            await reload()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func remove(_ fileName: String) async {
        guard let dependencies else { return }
        let url = dependencies.storage.url(for: .rules).appendingPathComponent(fileName)
        try? FileManager.default.removeItem(at: url)
        await reload()
    }
}
