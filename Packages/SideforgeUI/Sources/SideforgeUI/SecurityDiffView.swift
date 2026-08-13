import GuardKit
import SwiftUI

/// The Security Diff feature — shown as an interstitial before `SignSheet` actually signs an
/// update, when a prior Guard report exists for the currently-installed version and the fresh
/// scan differs from it in a way that's more than just informational-text noise (see
/// `GuardReportDiff.isEmpty`). Minimal/functional presentation reusing Phase 6's `RiskBadge`/
/// `.cardStyle()` rather than introducing new visual language.
///
/// Ordering follows what's actually actionable: newly-`added` negative findings first (this is
/// the "what did this update newly introduce" signal a user is here to see), then `removed`
/// negative findings (resolved — good news, lower priority), then `changed` entries. `unchanged`
/// findings aren't listed individually — they persisted untouched, which isn't news.
struct SecurityDiffView: View {
    let appDisplayName: String
    let diff: GuardReportDiff
    var onContinue: () -> Void
    var onCancel: () -> Void

    var body: some View {
        NavigationStack {
            List {
                Section {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            VStack(alignment: .leading) {
                                Text("Previous").font(.caption).foregroundStyle(.secondary)
                                RiskBadge(classification: diff.previousClassification)
                            }
                            Spacer()
                            Image(systemName: "arrow.right")
                                .foregroundStyle(.secondary)
                                .accessibilityHidden(true)
                            Spacer()
                            VStack(alignment: .trailing) {
                                Text("This Update").font(.caption).foregroundStyle(.secondary)
                                RiskBadge(classification: diff.currentClassification)
                            }
                        }
                        // Grouped into one VoiceOver stop with a single clear sentence — the
                        // ungrouped default would read "Previous, Moderate Risk, arrow right
                        // image, This Update, Elevated Risk" as five separate, disconnected
                        // announcements for what's really one comparison.
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(
                            "Previous: \(diff.previousClassification.displayName). This update: \(diff.currentClassification.displayName)."
                        )
                        Text(scoreDeltaSummary)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(diff.scoreDelta < 0 ? .red : .secondary)
                    }
                    .padding(.vertical, 8)
                }

                if !addedNegativeEntries.isEmpty {
                    Section("New Findings In This Update") {
                        ForEach(addedNegativeEntries) { entry in
                            findingRow(entry.current)
                        }
                    }
                }

                if !removedNegativeEntries.isEmpty {
                    Section("Resolved Since Previous Version") {
                        ForEach(removedNegativeEntries) { entry in
                            findingRow(entry.previous)
                        }
                    }
                }

                if !changedEntries.isEmpty {
                    Section("Changed") {
                        ForEach(changedEntries) { entry in
                            VStack(alignment: .leading, spacing: 4) {
                                findingRow(entry.current ?? entry.previous)
                                if let previous = entry.previous, let current = entry.current {
                                    Text("Was: \(previous.severity.rawValue) (\(previous.scoreImpact)) → Now: \(current.severity.rawValue) (\(current.scoreImpact))")
                                        .font(.caption2)
                                        .foregroundStyle(.tertiary)
                                }
                            }
                        }
                    }
                }

                if unchangedCount > 0 {
                    Section {
                        Text("\(unchangedCount) other finding\(unchangedCount == 1 ? "" : "s") unchanged since the previous version.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .navigationTitle("Security Diff")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", action: onCancel)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Continue and Sign", action: onContinue)
                }
            }
        }
    }

    private var scoreDeltaSummary: String {
        let delta = diff.scoreDelta
        if delta == 0 { return "Guard score unchanged (\(diff.currentScore)/100)." }
        let arrow = delta > 0 ? "+" : ""
        return "Guard score: \(diff.previousScore) → \(diff.currentScore) (\(arrow)\(delta))"
    }

    private var addedNegativeEntries: [GuardReportDiff.Entry] {
        diff.entries.filter { $0.changeKind == .added && $0.current?.polarity == .negative }
    }

    private var removedNegativeEntries: [GuardReportDiff.Entry] {
        diff.entries.filter { $0.changeKind == .removed && $0.previous?.polarity == .negative }
    }

    private var changedEntries: [GuardReportDiff.Entry] {
        diff.entries.filter { $0.changeKind == .changed }
    }

    private var unchangedCount: Int {
        diff.entries.filter { $0.changeKind == .unchanged }.count
    }

    @ViewBuilder
    private func findingRow(_ finding: GuardFinding?) -> some View {
        if let finding {
            VStack(alignment: .leading, spacing: 2) {
                Text(finding.title).font(.subheadline.bold())
                Text(finding.explanation).font(.caption).foregroundStyle(.secondary)
            }
            .padding(.vertical, 2)
        }
    }
}
