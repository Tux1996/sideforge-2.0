import SwiftUI

/// Downloaded, signed, and installed apps — spec item 27. Phase 1 ships the destination and its
/// empty state; reading real `LibraryEntry` records (via `SideforgeCore.LibraryRepository`)
/// lands once SigningPipeline (Phase 2) actually produces some.
struct LibraryView: View {
    var body: some View {
        NavigationStack {
            ContentUnavailableView {
                Label("Your Library Is Empty", systemImage: "square.stack")
            } description: {
                Text("Apps you sign or install with Sideforge will show up here.")
            }
            .navigationTitle("Library")
        }
    }
}

#Preview {
    LibraryView()
}
