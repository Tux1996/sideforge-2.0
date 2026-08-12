import GuardKit
import SwiftUI

/// What was learned about a freshly imported IPA — spec item 31's app detail screen, in
/// Phase 2's minimal/functional form. Premium layout is Phase 6 work; this exists to prove the
/// pipeline, not to look finished.
struct ImportedAppView: View {
    let state: ImportedAppState

    @Environment(\.sideforgeDependencies) private var dependencies
    @State private var isPresentingSignSheet = false
    @State private var signSuccessMessage: String?

    var body: some View {
        List {
            Section("Application") {
                LabeledContent("Name", value: state.manifest.displayName)
                LabeledContent("Bundle Identifier", value: state.manifest.bundleIdentifier)
                LabeledContent("Version", value: "\(state.manifest.version) (\(state.manifest.buildNumber))")
                LabeledContent("Minimum OS", value: state.manifest.minimumOSVersion)
                if !state.manifest.supportedArchitectures.isEmpty {
                    LabeledContent("Architecture", value: state.manifest.supportedArchitectures.joined(separator: ", "))
                }
            }

            Section("Integrity") {
                LabeledContent("SHA-256", value: state.originalSHA256)
                    .font(.system(.caption, design: .monospaced))
            }

            Section("Sideforge Guard") {
                LabeledContent("Score", value: "\(state.report.score) / 100")
                Label(state.report.classification.displayName, systemImage: "shield")
                    .foregroundStyle(color(for: state.report.classification))
                ForEach(state.report.findings, id: \.id) { finding in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(finding.title).font(.subheadline.bold())
                        Text(finding.explanation).font(.caption).foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 2)
                }
            }

            Section {
                Button("Sign…") { isPresentingSignSheet = true }
            }
        }
        .navigationTitle(state.manifest.displayName)
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $isPresentingSignSheet) {
            if let dependencies {
                SignSheet(state: state, dependencies: dependencies) { message in
                    signSuccessMessage = message
                }
            }
        }
        .alert(
            "Signed",
            isPresented: Binding(
                get: { signSuccessMessage != nil },
                set: { if !$0 { signSuccessMessage = nil } }
            )
        ) {
            Button("OK") { signSuccessMessage = nil }
        } message: {
            Text(signSuccessMessage ?? "")
        }
    }

    private func color(for classification: RiskClassification) -> Color {
        switch classification {
        case .lowRisk: .green
        case .moderateRisk: .yellow
        case .elevatedRisk: .orange
        case .highRisk, .knownThreat: .red
        case .analysisIncomplete: .gray
        }
    }
}
