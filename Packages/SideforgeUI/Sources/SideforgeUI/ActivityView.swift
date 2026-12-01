import SideforgeCore
import SwiftUI

/// The central pipeline status feed — spec item 33. Reads real, live state from
/// `ActivityStore`: downloads, Guard scans, signing, and installs all post into it.
struct ActivityView: View {
    @Environment(ActivityStore.self) private var activityStore
    @State private var isConfirmingClear = false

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
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Clear") { isConfirmingClear = true }
                        .disabled(!activityStore.records.contains { $0.isFinished })
                }
            }
            .confirmationDialog("Clear finished activity?", isPresented: $isConfirmingClear, titleVisibility: .visible) {
                Button("Clear Finished", role: .destructive) { activityStore.clearCompleted() }
            } message: {
                Text("Removes completed and failed entries. In-progress operations stay.")
            }
        }
    }
}

private struct ActivityRow: View {
    let record: ActivityRecord

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: record.kind.systemImage)
                .font(.title3)
                .foregroundStyle(record.state.accentColor)
                .frame(width: 28)
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline) {
                    Text(record.appName)
                        .font(.headline)
                    Spacer()
                    Text(record.updatedAt, style: .relative)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                Text(record.statusDescription)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                if let failureReason = record.failureReason, record.state == .failed {
                    Text(failureReason)
                        .font(.caption)
                        .foregroundStyle(.red)
                }
                if let fractionCompleted = record.fractionCompleted, !record.isFinished {
                    ProgressView(value: fractionCompleted)
                        .tint(record.state.accentColor)
                }
            }
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }
}

private extension ActivityKind {
    var systemImage: String {
        switch self {
        case .download: "arrow.down.circle.fill"
        case .guardScan: "shield.fill"
        case .signing: "signature"
        case .installation: "arrow.down.app.fill"
        }
    }
}

private extension PipelineState {
    var accentColor: Color {
        switch self {
        case .failed: .red
        case .installed, .handedOff, .signed, .downloaded, .scanComplete: .green
        default: .accentColor
        }
    }
}

#Preview {
    ActivityView()
        .environment(ActivityStore())
}
