import SideforgeCore
import SwiftUI

/// The builds behind one grouped Discover row. Several can share a version number (re-uploads,
/// differently modified builds), so each row also carries its size and description to tell them
/// apart.
struct CatalogVersionsView: View {
    /// Newest first.
    let versions: [CatalogApp]

    var body: some View {
        List(versions) { app in
            NavigationLink {
                CatalogAppDetailView(app: app, versions: versions)
            } label: {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 8) {
                        Text(app.version.map { "Version \($0)" } ?? "Unnumbered version")
                            .font(.headline)
                        if app.id == versions.first?.id {
                            Text("Newest")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(.tint)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(.tint.opacity(0.12), in: Capsule())
                        }
                    }
                    if let size = app.declaredSizeInBytes, size > 0 {
                        Text(ByteCountFormatter.string(fromByteCount: size, countStyle: .file))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    if let summary = app.summary, !summary.isEmpty {
                        Text(summary)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                    }
                }
                .padding(.vertical, 2)
                .accessibilityElement(children: .combine)
            }
        }
        .navigationTitle("\(versions.count) Versions")
        .navigationBarTitleDisplayMode(.inline)
    }
}
