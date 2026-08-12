import SideforgeCore
import SwiftUI

/// The central pipeline status feed — spec item 33. Unlike Discover/Library, this reads real,
/// live state from `ActivityStore`: it's empty in Phase 1 only because nothing posts to the
/// store yet (DownloadKit/GuardKit/SigningKit/InstallKit start doing that from Phase 2 on), not
/// because this view is a placeholder.
struct ActivityView: View {
    @Environment(ActivityStore.self) private var activityStore

    var body: some View {
        NavigationStack {
            Group {
                if activityStore.records.isEmpty {
                    ContentUnavailableView {
                        Label("No Activity Yet", systemImage: "arrow.triangle.2.circlepath")
                    } description: {
                        Text("Downloads, security scans, signing, and installs will show up here as they happen.")
                    }
                } else {
                    List(activityStore.records) { record in
                        ActivityRow(record: record)
                    }
                }
            }
            .navigationTitle("Activity")
        }
    }
}

private struct ActivityRow: View {
    let record: ActivityRecord

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(record.appName)
                .font(.headline)
            Text(record.statusDescription)
                .font(.subheadline)
                .foregroundStyle(.secondary)
            if let fractionCompleted = record.fractionCompleted {
                ProgressView(value: fractionCompleted)
            }
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }
}

#Preview {
    ActivityView()
        .environment(ActivityStore())
}
