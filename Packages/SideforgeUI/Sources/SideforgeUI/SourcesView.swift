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
                        VStack(alignment: .leading, spacing: 2) {
                            Text(source.name).font(.headline)
                            Label(source.kind.displayName, systemImage: source.trust.systemImage)
                                .font(.caption)
                                .foregroundStyle(source.trust.color)
                        }
                    }
                    .padding(.vertical, 2)
                    .swipeActions {
                        Button("Delete", role: .destructive) {
                            Task { await remove(source) }
                        }
                    }
                }
            }
        }
        .navigationTitle("Sources")
        .toolbar {
            Button {
                isPresentingAddSheet = true
            } label: {
                Label("Add", systemImage: "plus")
            }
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

    private func remove(_ source: CatalogSource) async {
        guard let dependencies else { return }
        try? await dependencies.sourceRepository.removeSource(id: source.id)
        await reload()
    }
}
