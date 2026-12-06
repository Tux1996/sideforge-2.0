import CatalogKit
import SideforgeCore
import SwiftUI

/// Real source management — spec item 20. Add/list/remove `CatalogSource`s, same shape as
/// `CertificatesView.swift` (list + toolbar "+" + sheet). `DiscoverView` is what actually fetches
/// and browses each source's apps; this screen only owns the list of sources itself.
struct SourcesView: View {
    @Environment(\.sideforgeDependencies) private var dependencies
    @State private var sources: [CatalogSource] = []
    @State private var isPresentingAddSheet = false
    @State private var errorMessage: String?
    @State private var isConfirmingAppdbRepos = false
    @State private var sourceNotice: String?
    /// Populated lazily, only when the user taps "Verify" — checking a signature means a real
    /// network call (fetching the feed + its `.sig`), so this never runs unsolicited just from
    /// opening this screen.
    @State private var verificationStatuses: [String: SourceVerificationStatus] = [:]
    private let sourceProvider = SideforgeSourceProvider()

    var body: some View {
        List {
            if sources.isEmpty {
                ContentUnavailableView {
                    Label("No Sources", systemImage: "tray.full")
                } description: {
                    Text("Add an AltSource, a GitHub Releases repository, or a Sideforge Source to browse apps in Discover.")
                }
            } else {
                ForEach(sources) { source in
                    HStack(spacing: 12) {
                        Image(systemName: source.kind.systemImage)
                            .font(.title3)
                            .foregroundStyle(.white)
                            .frame(width: 32, height: 32)
                            .background(Color.accentColor.gradient, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                            .accessibilityHidden(true) // redundant with the Label(source.kind.displayName) below
                        VStack(alignment: .leading, spacing: 2) {
                            Text(source.name).font(.headline)
                            TrustLabel(trust: source.trust, text: source.kind.displayName, font: .caption)
                            if let status = verificationStatuses[source.id] {
                                Text(status.displayName)
                                    .font(.caption2)
                                    .foregroundStyle(status == .signatureMismatch ? .red : .secondary)
                            }
                        }
                    }
                    .padding(.vertical, 2)
                    .swipeActions {
                        Button("Delete", role: .destructive) {
                            Task { await remove(source) }
                        }
                        if source.kind == .sideforgeSource {
                            Button("Verify") { Task { await verify(source) } }
                                .tint(.blue)
                        }
                    }
                }
            }
        }
        .navigationTitle("Sources")
        .safeAreaInset(edge: .top) { SourceAddBanner(message: $sourceNotice.animation()) }
        .toolbar {
            Menu {
                Button("Add a Source…", systemImage: "plus") { isPresentingAddSheet = true }
                Button("Add Recommended Sources", systemImage: "star") { Task { await addRecommendedSources() } }
                Button("Add appdb Public Repos…", systemImage: "square.stack.3d.up") { isConfirmingAppdbRepos = true }
            } label: {
                Label("Add", systemImage: "plus")
            }
        }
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
        .sheet(isPresented: $isPresentingAddSheet) {
            AddSourceSheet { source in
                Task { await add(source) }
            }
        }
        .task { await reload() }
        .alert(
            "Couldn't Add Source",
            isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })
        ) {
            Button("OK") { errorMessage = nil }
        } message: {
            Text(errorMessage ?? "")
        }
    }

    private func reload() async {
        guard let dependencies else { return }
        sources = (try? await dependencies.sourceRepository.sources()) ?? []
    }

    private func add(_ source: CatalogSource) async {
        guard let dependencies else { return }
        do {
            try await dependencies.sourceRepository.addSource(source)
            await reload()
        } catch {
            errorMessage = (error as? any SideforgeError)?.userFacingMessage ?? error.localizedDescription
        }
    }

    private func addRecommendedSources() async {
        guard let dependencies else { return }
        let added = await RecommendedSources.add(RecommendedSources.all, to: dependencies.sourceRepository)
        sourceNotice = RecommendedSources.notice(added: added, of: RecommendedSources.all.count)
        await reload()
    }

    private func addAppdbRepos() async {
        guard let dependencies else { return }
        let added = await RecommendedSources.add(RecommendedSources.appdbPublic, to: dependencies.sourceRepository)
        sourceNotice = RecommendedSources.notice(added: added, of: RecommendedSources.appdbPublic.count)
        await reload()
    }

    private func remove(_ source: CatalogSource) async {
        guard let dependencies else { return }
        try? await dependencies.sourceRepository.removeSource(id: source.id)
        CatalogCache(storage: dependencies.storage).remove(sourceID: source.id)
        await reload()
    }

    /// A verified signature can raise `trust` up to `.verifiedCommunity` — never past it, and
    /// never automatically to `.official` (that stays a Sideforge-curated allowlist, not
    /// something a source can grant itself by publishing a valid signature). A mismatch or
    /// missing signature never downgrades whatever trust the source already had; it only shows
    /// the status badge above.
    private func verify(_ source: CatalogSource) async {
        guard let dependencies else { return }
        let status = await sourceProvider.verifySource(source)
        verificationStatuses[source.id] = status

        guard status == .verified, source.trust == .unverified else { return }
        var elevated = source
        elevated.trust = .verifiedCommunity
        try? await dependencies.sourceRepository.addSource(elevated)
        await reload()
    }
}
