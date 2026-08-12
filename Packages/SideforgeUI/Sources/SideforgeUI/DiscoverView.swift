import GuardKit
import SideforgeCore
import SwiftUI
import UniformTypeIdentifiers

/// The unified application catalog — spec item 30/20. Featured/Recently Updated/Popular/Sources
/// sections land in Phase 6 once `CatalogKit`'s providers actually fetch something (Phase 5).
/// "Import IPA" is real, though — spec item 46's first working milestone starts here: pick a
/// file, hash it, run Phase 2's structural Guard inspection, and offer to sign it.
struct DiscoverView: View {
    @Environment(\.sideforgeDependencies) private var dependencies
    @State private var isImporting = false
    @State private var isProcessingImport = false
    @State private var importedApp: ImportedAppState?
    @State private var importErrorMessage: String?

    private static let ipaContentType = UTType(filenameExtension: "ipa") ?? .data

    var body: some View {
        NavigationStack {
            ContentUnavailableView {
                Label("No Sources Added", systemImage: "safari")
            } description: {
                Text("Add a source or import an IPA directly to start browsing apps.")
            } actions: {
                Button("Add Source") {
                    // Source management UI lands in Phase 5 (CatalogKit) / Phase 6 (UI).
                }
                Button("Import IPA") {
                    isImporting = true
                }
                .disabled(isProcessingImport)
            }
            .overlay {
                if isProcessingImport {
                    ProgressView("Inspecting…")
                }
            }
            .navigationTitle("Discover")
            .fileImporter(isPresented: $isImporting, allowedContentTypes: [Self.ipaContentType], onCompletion: handleImportResult)
            .navigationDestination(item: $importedApp) { state in
                ImportedAppView(state: state)
            }
            .alert(
                "Import Failed",
                isPresented: Binding(
                    get: { importErrorMessage != nil },
                    set: { if !$0 { importErrorMessage = nil } }
                )
            ) {
                Button("OK") { importErrorMessage = nil }
            } message: {
                Text(importErrorMessage ?? "")
            }
        }
    }

    private func handleImportResult(_ result: Result<URL, Error>) {
        guard let dependencies else { return }
        switch result {
        case .failure(let error):
            importErrorMessage = error.localizedDescription
        case .success(let pickedURL):
            isProcessingImport = true
            Task {
                defer { isProcessingImport = false }
                do {
                    importedApp = try importIPA(from: pickedURL, dependencies: dependencies)
                } catch {
                    importErrorMessage = (error as? any SideforgeError)?.userFacingMessage ?? error.localizedDescription
                }
            }
        }
    }

    /// Runs synchronously on the calling (main-actor) task — acceptable for Phase 2's modestly
    /// sized test IPAs; moving extraction/inspection off the main thread properly (the way
    /// `ZsignSigningEngine` already hops signing work to a background task) is a real follow-up
    /// once this needs to handle multi-gigabyte archives without hitching the UI.
    private func importIPA(from pickedURL: URL, dependencies: SideforgeDependencies) throws -> ImportedAppState {
        let didAccess = pickedURL.startAccessingSecurityScopedResource()
        defer { if didAccess { pickedURL.stopAccessingSecurityScopedResource() } }

        let destinationURL = dependencies.storage.url(for: .originals).appendingPathComponent(pickedURL.lastPathComponent)
        if FileManager.default.fileExists(atPath: destinationURL.path) {
            try FileManager.default.removeItem(at: destinationURL)
        }
        try FileManager.default.copyItem(at: pickedURL, to: destinationURL)

        let workspace = try dependencies.storage.makeTemporaryWorkspace()
        let result = try StructuralInspector.inspect(ipaAt: destinationURL, extractingTo: workspace)
        let report = RuleBasedRiskEngine().evaluate(findings: result.findings, isIncomplete: result.isIncomplete)

        return ImportedAppState(
            originalIPAURL: destinationURL,
            manifest: result.manifest,
            originalSHA256: result.originalSHA256,
            report: report,
            permissions: result.permissions,
            frameworks: result.frameworks,
            networkIndicators: result.networkIndicators,
            entitlements: result.entitlements
        )
    }
}

#Preview {
    DiscoverView()
}
