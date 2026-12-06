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
    @State private var sourceNotice: String?
    @State private var setup: SetupStatus?
    @State private var searchText = ""
    /// `apps` with each source's builds of one app collapsed into a single row.
    @State private var groups: [CatalogAppGroup] = []
    @State private var groupsByAppID: [String: CatalogAppGroup] = [:]
    @State private var searchIndex = CatalogSearchIndex()
    @State private var searchResults: [CatalogAppGroup] = []
    /// The query `searchResults` belongs to — "no matches" is only claimed once it's current.
    @State private var resultsQuery = ""
    @State private var libraryEntries: [LibraryEntry] = []
    /// Tab switches re-run `.task`; without this, every visit to Discover refetched every source.
    /// Pull-to-refresh, and any change to the saved source list, still reload.
    @State private var hasLoadedOnce = false

    private static let ipaContentType = UTType(filenameExtension: "ipa") ?? .data

    /// Thousands of apps are possible once a few large feeds are added, so results are computed
    /// off the keystroke (see the `.task(id:)` below) rather than on every redraw.
    private var filteredGroups: [CatalogAppGroup] {
        isShowingResults ? searchResults : groups
    }

    private var isShowingResults: Bool {
        !searchText.isEmpty && !resultsQuery.isEmpty
    }

    private var catalogList: some View {
        List {
            // Out of the way while searching, so results start at the top.
            if searchText.isEmpty {
                if isLoadingCatalog && !apps.isEmpty {
                    Section {
                        HStack(spacing: 10) {
                            ProgressView()
                            Text("Updating sources…").font(.subheadline).foregroundStyle(.secondary)
                        }
                    }
                }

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
            }

            Section {
                ForEach(filteredGroups) { group in
                    NavigationLink(value: group) {
                        CatalogAppRow(
                            app: group.latest,
                            versionCount: group.versions.count,
                            status: CatalogLibraryMatcher.status(for: group.latest, in: libraryEntries)
                        )
                    }
                }
            } header: {
                CatalogListHeader(groups: filteredGroups, isSearching: isShowingResults)
            }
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
                    // A new List for each new set of results, so they open at the top: reusing
                    // one kept the old scroll position and hid the best matches above it. The
                    // search modifiers sit on the wrapper so the field keeps focus across that.
                    ZStack {
                        catalogList.id(isShowingResults ? resultsQuery : "")
                    }
                    .safeAreaInset(edge: .top) { SourceAddBanner(message: $sourceNotice.animation()) }
                    // Pinned under the title: the default placement hides the field once the
                    // list scrolls, which with thousands of apps made search look missing.
                    .searchable(
                        text: $searchText,
                        placement: .navigationBarDrawer(displayMode: .always),
                        prompt: "Search \(groups.count) apps"
                    )
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                    .task(id: searchText) {
                        guard !searchText.isEmpty else {
                            searchResults = []
                            resultsQuery = ""
                            return
                        }
                        // Wait for a pause in typing before filtering a large catalog.
                        try? await Task.sleep(for: .milliseconds(150))
                        guard !Task.isCancelled else { return }
                        searchResults = groupedResults(for: searchText)
                        resultsQuery = searchText
                    }
                    .refreshable { await loadCatalog() }
                    .overlay {
                        if isShowingResults && resultsQuery == searchText && searchResults.isEmpty && !isLoadingCatalog {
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
                                Task { await addRecommendedSources() }
                            } label: {
                                Label("Add Recommended Sources", systemImage: "star")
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
            .navigationDestination(for: CatalogAppGroup.self) { group in
                CatalogAppDetailView(app: group.latest, versions: group.versions)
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

    /// The one way `apps` changes, so the grouped rows and search index never lag behind it.
    private func show(_ newApps: [CatalogApp]) {
        apps = newApps
        groups = CatalogAppGroup.grouping(newApps)
        groupsByAppID = Dictionary(
            groups.flatMap { group in group.versions.map { ($0.id, group) } },
            uniquingKeysWith: { first, _ in first }
        )
        searchIndex = CatalogSearchIndex(apps: newApps)
        if !searchText.isEmpty {
            searchResults = groupedResults(for: searchText)
        }
    }

    /// Searches every build, so a match on an older one still finds its app, then lists each app
    /// once at the position of its best match.
    private func groupedResults(for query: String) -> [CatalogAppGroup] {
        var seen: Set<String> = []
        return searchIndex.results(for: query).compactMap { app in
            guard let group = groupsByAppID[app.id], seen.insert(group.id).inserted else { return nil }
            return group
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
            show(loadedSources.flatMap { cache.apps(forSourceID: $0.id) ?? [] })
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
        show(aggregatedApps)
        sourceErrorMessages = errors
    }

    private func addRecommendedSources() async {
        guard let dependencies else { return }
        let added = await RecommendedSources.add(RecommendedSources.all, to: dependencies.sourceRepository)
        sourceNotice = RecommendedSources.notice(added: added, of: RecommendedSources.all.count)
        await loadCatalog()
    }

    private func addAppdbRepos() async {
        guard let dependencies else { return }
        let added = await RecommendedSources.add(RecommendedSources.appdbPublic, to: dependencies.sourceRepository)
        sourceNotice = RecommendedSources.notice(added: added, of: RecommendedSources.appdbPublic.count)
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

/// Heads Discover's list: the result count while searching, and — whenever builds have been
/// collapsed — a line saying so, so a shorter list is never a silent one.
private struct CatalogListHeader: View {
    let groups: [CatalogAppGroup]
    let isSearching: Bool

    var body: some View {
        let hidden = groups.reduce(0) { $0 + $1.olderCount }
        if isSearching || hidden > 0 {
            VStack(alignment: .leading, spacing: 4) {
                if isSearching {
                    Text("\(groups.count) result\(groups.count == 1 ? "" : "s")")
                }
                if hidden > 0 {
                    // Not a `Label`: inside a `List` it reserves a wide icon column.
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Image(systemName: "square.stack.3d.up.fill")
                        Text("Versions grouped: showing the newest, with \(hidden) older one\(hidden == 1 ? "" : "s") inside")
                    }
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.tint)
                    .accessibilityElement(children: .combine)
                }
            }
            .textCase(nil)
        }
    }
}

/// One Discover row: icon, name, developer · version, the source it came from (coloured by trust),
/// how many versions are grouped behind it, and — when the app is already in the Library —
/// whether the catalog has an update.
private struct CatalogAppRow: View {
    let app: CatalogApp
    let versionCount: Int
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
                if versionCount > 1 {
                    HStack(spacing: 4) {
                        Image(systemName: "square.stack.3d.up.fill")
                        Text("\(versionCount) versions grouped")
                    }
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.tint)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(.tint.opacity(0.12), in: Capsule())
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
