import CatalogKit
import SideforgeCore
import SwiftUI
import UniformTypeIdentifiers

/// The unified application catalog — spec item 30/20. Real as of Phase 5: loads the sources the
/// user added (Settings → Sources), fetches each via `CatalogRegistry`, and shows one searchable,
/// aggregated list. A source that fails to fetch (bad feed, network error) shows an inline note
/// rather than blanking the whole screen — one broken source shouldn't hide every other app.
/// "Import IPA" is still real too — spec item 46's first working milestone.
struct DiscoverView: View {
    @Environment(\.sideforgeDependencies) private var dependencies
    @State private var isImporting = false
    @State private var isProcessingImport = false
    @State private var importedApp: ImportedAppState?
    @State private var importErrorMessage: String?

    @State private var sources: [CatalogSource] = []
    @State private var apps: [CatalogApp] = []
    @State private var sourceErrorMessages: [String: String] = [:]
    @State private var isLoadingCatalog = false
    @State private var isPresentingAddSource = false
    @State private var searchText = ""

    private static let ipaContentType = UTType(filenameExtension: "ipa") ?? .data

    private var filteredApps: [CatalogApp] {
        guard !searchText.isEmpty else { return apps }
        return apps.filter {
            $0.name.localizedCaseInsensitiveContains(searchText)
                || ($0.developerName?.localizedCaseInsensitiveContains(searchText) ?? false)
        }
    }

    var body: some View {
        NavigationStack {
            Group {
                if sources.isEmpty && !isLoadingCatalog {
                    ContentUnavailableView {
                        Label("No Sources Added", systemImage: "safari")
                    } description: {
                        Text("Add a source or import an IPA directly to start browsing apps.")
                    } actions: {
                        Button("Add Source") { isPresentingAddSource = true }
                        Button("Import IPA") { isImporting = true }
                            .disabled(isProcessingImport)
                    }
                } else {
                    List {
                        if !sourceErrorMessages.isEmpty {
                            Section {
                                ForEach(sources.filter { sourceErrorMessages[$0.id] != nil }) { source in
                                    Label("\(source.name): \(sourceErrorMessages[source.id] ?? "")", systemImage: "exclamationmark.triangle")
                                        .font(.caption)
                                        .foregroundStyle(.orange)
                                }
                            }
                        }
                        ForEach(filteredApps) { app in
                            NavigationLink(value: app) {
                                HStack(spacing: 12) {
                                    AppIconView(name: app.name, size: 44, iconURL: app.iconURL)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(app.name).font(.headline)
                                        if let developerName = app.developerName {
                                            Text(developerName).font(.caption).foregroundStyle(.secondary)
                                        }
                                    }
                                }
                                .padding(.vertical, 4)
                            }
                        }
                    }
                    .searchable(text: $searchText)
                    .refreshable { await loadCatalog() }
                    .overlay {
                        if filteredApps.isEmpty && !isLoadingCatalog {
                            ContentUnavailableView.search(text: searchText)
                        }
                    }
                }
            }
            .overlay {
                if isProcessingImport {
                    ProgressView("Inspecting…")
                } else if isLoadingCatalog && apps.isEmpty {
                    ProgressView("Loading…")
                }
            }
            .navigationTitle("Discover")
            .toolbar {
                if !sources.isEmpty {
                    ToolbarItem {
                        Button {
                            isPresentingAddSource = true
                        } label: {
                            Label("Add Source", systemImage: "plus")
                        }
                    }
                    ToolbarItem {
                        Button {
                            isImporting = true
                        } label: {
                            Label("Import IPA", systemImage: "square.and.arrow.down")
                        }
                        .disabled(isProcessingImport)
                    }
                }
            }
            .fileImporter(isPresented: $isImporting, allowedContentTypes: [Self.ipaContentType], onCompletion: handleImportResult)
            .sheet(isPresented: $isPresentingAddSource) {
                AddSourceSheet { source in
                    Task { await addSource(source) }
                }
            }
            .navigationDestination(item: $importedApp) { state in
                ImportedAppView(state: state)
            }
            .navigationDestination(for: CatalogApp.self) { app in
                CatalogAppDetailView(app: app)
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
            .task { await loadCatalog() }
        }
    }

    private func loadCatalog() async {
        guard let dependencies else { return }
        isLoadingCatalog = true
        defer { isLoadingCatalog = false }

        let loadedSources = (try? await dependencies.sourceRepository.sources()) ?? []
        sources = loadedSources

        var aggregatedApps: [CatalogApp] = []
        var errors: [String: String] = [:]
        for source in loadedSources {
            do {
                aggregatedApps.append(contentsOf: try await dependencies.catalogRegistry.apps(for: source))
            } catch {
                errors[source.id] = (error as? any SideforgeError)?.userFacingMessage ?? error.localizedDescription
            }
        }
        apps = aggregatedApps
        sourceErrorMessages = errors
    }

    private func addSource(_ source: CatalogSource) async {
        guard let dependencies else { return }
        try? await dependencies.sourceRepository.addSource(source)
        await loadCatalog()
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
                    importedApp = try await importIPA(from: pickedURL, dependencies: dependencies)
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
    private func importIPA(from pickedURL: URL, dependencies: SideforgeDependencies) async throws -> ImportedAppState {
        let didAccess = pickedURL.startAccessingSecurityScopedResource()
        defer { if didAccess { pickedURL.stopAccessingSecurityScopedResource() } }
        return try await IPAImportInspection.inspect(sourceFileURL: pickedURL, dependencies: dependencies)
    }
}

#Preview {
    DiscoverView()
}
