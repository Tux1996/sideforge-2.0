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
    @State private var importTask: Task<Void, Never>?
    @State private var importedApp: ImportedAppState?
    @State private var importErrorMessage: String?

    @State private var sources: [CatalogSource] = []
    @State private var apps: [CatalogApp] = []
    @State private var sourceErrorMessages: [String: String] = [:]
    @State private var isLoadingCatalog = false
    @State private var isPresentingAddSource = false
    @State private var isConfirmingAppdbRepos = false
    @State private var setup: SetupStatus?
    @State private var searchText = ""
    @State private var libraryEntries: [LibraryEntry] = []
    /// Tab switches re-run `.task`; without this, every visit to Discover refetched every source.
    /// Pull-to-refresh, and any change to the saved source list, still reload.
    @State private var hasLoadedOnce = false

    private static let ipaContentType = UTType(filenameExtension: "ipa") ?? .data

    private var filteredApps: [CatalogApp] {
        guard !searchText.isEmpty else { return apps }
        return apps.filter {
            $0.name.localizedCaseInsensitiveContains(searchText)
                || ($0.developerName?.localizedCaseInsensitiveContains(searchText) ?? false)
                || $0.source.name.localizedCaseInsensitiveContains(searchText)
        }
    }

    var body: some View {
        NavigationStack {
            Group {
                if sources.isEmpty && !isLoadingCatalog {
                    // A List rather than a bare ContentUnavailableView so the "Get Ready"
                    // checklist can sit beneath it — a first-time user lands here, and it's the
                    // one screen that explains what signing and installing still need.
                    List {
                        Section {
                            ContentUnavailableView {
                                Label("No Sources Added", systemImage: "safari")
                            } description: {
                                Text("Add a source or import an IPA directly to start browsing apps.")
                            } actions: {
                                Button("Add Recommended Sources") { Task { await addRecommendedSources() } }
                                    .buttonStyle(.borderedProminent)
                                Button("Add Source") { isPresentingAddSource = true }
                                Button("Import IPA") { isImporting = true }
                                    .disabled(isProcessingImport)
                            }
                            .listRowBackground(Color.clear)
                        }
                        if let setup, !setup.isComplete {
                            SetupChecklistSection(status: setup)
                        }
                    }
                } else {
                    List {
                        // Importing your own .ipa is a first-class action, not something that only
                        // exists in an empty state or behind an unlabeled toolbar icon — once any
                        // source was added, the empty-state button was gone and the toolbar icon
                        // was the only way left to find it.
                        Section {
                            Button {
                                isImporting = true
                            } label: {
                                Label("Import an IPA from Files", systemImage: "square.and.arrow.down")
                            }
                            .disabled(isProcessingImport)
                        }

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
                                CatalogAppRow(app: app, status: CatalogLibraryMatcher.status(for: app, in: libraryEntries))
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
                    VStack(spacing: 14) {
                        ProgressView("Inspecting…")
                        Button("Cancel", role: .cancel) { importTask?.cancel() }
                            .buttonStyle(.bordered)
                    }
                    .padding(24)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                } else if isLoadingCatalog && apps.isEmpty {
                    ProgressView("Loading…")
                }
            }
            .navigationTitle("Discover")
            .toolbar {
                if !sources.isEmpty {
                    ToolbarItem {
                        Menu {
                            Button {
                                isImporting = true
                            } label: {
                                Label("Import IPA…", systemImage: "square.and.arrow.down")
                            }
                            .disabled(isProcessingImport)
                            Button {
                                isPresentingAddSource = true
                            } label: {
                                Label("Add Source…", systemImage: "tray.and.arrow.down")
                            }
                            Button {
                                isConfirmingAppdbRepos = true
                            } label: {
                                Label("Add appdb Public Repos…", systemImage: "square.stack.3d.up")
                            }
                        } label: {
                            Label("Add", systemImage: "plus")
                        }
                    }
                }
            }
            .fileImporter(isPresented: $isImporting, allowedContentTypes: [Self.ipaContentType], onCompletion: handleImportResult)
            .confirmationDialog(
                "Add \(RecommendedSources.appdbPublic.count) appdb repos?",
                isPresented: $isConfirmingAppdbRepos,
                titleVisibility: .visible
            ) {
                Button("Add All \(RecommendedSources.appdbPublic.count)") { Task { await addAppdbRepos() } }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text(RecommendedSources.appdbWarning)
            }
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
            .task {
                // Sources are managed in Settings, so on every visit compare what's saved with
                // what's loaded: unchanged → keep the instant cached view; added or removed →
                // reload now instead of waiting for a pull-to-refresh.
                if let dependencies { setup = await SetupStatus.load(dependencies: dependencies) }
                let saved = (try? await dependencies?.sourceRepository.sources()) ?? []
                guard !hasLoadedOnce || Set(saved.map(\.id)) != Set(sources.map(\.id)) else { return }
                hasLoadedOnce = true
                await loadCatalog()
            }
        }
    }

    /// Stale-while-revalidate: whatever each source returned last time shows immediately, every
    /// source is then refreshed *concurrently* (one slow or dead feed no longer holds up the rest),
    /// and a source that fails keeps showing its cached apps next to its error note instead of
    /// vanishing from the list.
    private func loadCatalog() async {
        guard let dependencies else { return }
        let cache = CatalogCache(storage: dependencies.storage)
        let registry = dependencies.catalogRegistry

        let loadedSources = (try? await dependencies.sourceRepository.sources()) ?? []
        sources = loadedSources
        libraryEntries = (try? dependencies.libraryRepository.fetchAll()) ?? []

        if apps.isEmpty {
            apps = loadedSources.flatMap { cache.apps(forSourceID: $0.id) ?? [] }
        }

        isLoadingCatalog = true
        defer { isLoadingCatalog = false }

        let results: [(index: Int, apps: [CatalogApp]?, errorMessage: String?)] = await withTaskGroup(
            of: (Int, [CatalogApp]?, String?).self
        ) { group in
            for (index, source) in loadedSources.enumerated() {
                group.addTask {
                    do {
                        return (index, try await registry.apps(for: source), nil)
                    } catch {
                        return (index, nil, (error as? any SideforgeError)?.userFacingMessage ?? error.localizedDescription)
                    }
                }
            }
            var collected: [(index: Int, apps: [CatalogApp]?, errorMessage: String?)] = []
            for await result in group { collected.append((result.0, result.1, result.2)) }
            return collected.sorted { $0.index < $1.index }
        }

        var aggregatedApps: [CatalogApp] = []
        var errors: [String: String] = [:]
        for result in results {
            let source = loadedSources[result.index]
            if let fetched = result.apps {
                aggregatedApps.append(contentsOf: fetched)
                cache.store(fetched, forSourceID: source.id)
            } else {
                aggregatedApps.append(contentsOf: cache.apps(forSourceID: source.id) ?? [])
                errors[source.id] = result.errorMessage ?? "Couldn't load this source."
            }
        }
        apps = aggregatedApps
        sourceErrorMessages = errors
    }

    private func addRecommendedSources() async {
        guard let dependencies else { return }
        for source in RecommendedSources.all {
            try? await dependencies.sourceRepository.addSource(source)
        }
        await loadCatalog()
    }

    private func addAppdbRepos() async {
        guard let dependencies else { return }
        for source in RecommendedSources.appdbPublic {
            try? await dependencies.sourceRepository.addSource(source)
        }
        await loadCatalog()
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
            importTask = Task {
                defer {
                    isProcessingImport = false
                    importTask = nil
                }
                do {
                    importedApp = try await importIPA(from: pickedURL, dependencies: dependencies)
                } catch is CancellationError {
                    // The user tapped Cancel — nothing to report.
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

/// One Discover row: icon, name, developer · version, the source it came from (coloured by trust),
/// and — when the app is already in the Library — whether the catalog has an update.
private struct CatalogAppRow: View {
    let app: CatalogApp
    let status: CatalogLibraryStatus

    var body: some View {
        HStack(spacing: 12) {
            AppIconView(name: app.name, size: 48, iconURL: app.iconURL)
            VStack(alignment: .leading, spacing: 3) {
                Text(app.name).font(.headline)
                Text(subtitle).font(.caption).foregroundStyle(.secondary)
                HStack(spacing: 8) {
                    TrustLabel(trust: app.source.trust, text: app.source.name)
                    statusBadge
                }
            }
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }

    private var subtitle: String {
        [app.developerName, app.version.map { "v\($0)" }].compactMap { $0 }.joined(separator: " · ")
    }

    @ViewBuilder
    private var statusBadge: some View {
        switch status {
        case .notInLibrary:
            EmptyView()
        case .inLibrary:
            Text("In Library")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(.quaternary, in: Capsule())
        case .updateAvailable:
            Text("Update")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.orange)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(Color.orange.opacity(0.15), in: Capsule())
        }
    }
}

#Preview {
    DiscoverView()
}
