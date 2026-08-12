import SwiftUI

/// The unified application catalog — spec item 30/20. Phase 1 ships the destination and its
/// empty state; Featured/Recently Updated/Popular/Sources sections land in Phase 6 once
/// CatalogKit's providers actually fetch something (Phase 5).
struct DiscoverView: View {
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
                    // File-import flow lands in Phase 2 (Core IPA Pipeline).
                }
            }
            .navigationTitle("Discover")
        }
    }
}

#Preview {
    DiscoverView()
}
