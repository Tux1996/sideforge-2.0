import SideforgeCore
import SwiftUI

/// Downloaded, signed, and installed apps — spec item 27. Reads real `LibraryEntry` records via
/// `SideforgeCore.LibraryRepository`; entries appear once `SignSheet` successfully signs
/// something. Rich actions (Re-sign, Update, Export, security report) are Phase 6 UI work.
struct LibraryView: View {
    @Environment(\.sideforgeDependencies) private var dependencies
    @State private var entries: [LibraryEntry] = []

    var body: some View {
        NavigationStack {
            Group {
                if entries.isEmpty {
                    ContentUnavailableView {
                        Label("Your Library Is Empty", systemImage: "square.stack")
                    } description: {
                        Text("Apps you sign or install with Sideforge will show up here.")
                    }
                } else {
                    List(entries) { entry in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(entry.name).font(.headline)
                            Text(entry.bundleIdentifier).font(.caption).foregroundStyle(.secondary)
                            if let signingIdentityName = entry.signingIdentityName {
                                Text("Signed with \(signingIdentityName)").font(.caption2).foregroundStyle(.secondary)
                            }
                        }
                        .padding(.vertical, 2)
                    }
                }
            }
            .navigationTitle("Library")
            .onAppear(perform: reload)
        }
    }

    private func reload() {
        guard let dependencies else { return }
        entries = (try? dependencies.libraryRepository.fetchAll()) ?? []
    }
}

#Preview {
    LibraryView()
}
