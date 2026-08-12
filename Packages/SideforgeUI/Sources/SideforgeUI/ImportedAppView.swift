import GuardKit
import SwiftUI

/// What was learned about a freshly imported IPA — spec item 31's app detail screen / item 32's
/// Guard report, in Phase 2/3's minimal/functional form. Premium layout is Phase 6 work; this
/// exists to prove the pipeline and show real analysis results, not to look finished.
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
                        if let evidence = finding.evidence, !evidence.isEmpty {
                            Text(evidence).font(.caption2).foregroundStyle(.tertiary)
                        }
                    }
                    .padding(.vertical, 2)
                }
            }

            if !state.permissions.isEmpty {
                Section("Permissions") {
                    ForEach(state.permissions) { permission in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(permission.displayName).font(.subheadline)
                            if let usageDescription = permission.usageDescription {
                                Text(usageDescription).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }

            if let entitlements = state.entitlements, !entitlements.isEmpty {
                Section("Entitlements") {
                    ForEach(entitlements.keys.sorted(), id: \.self) { key in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(key).font(.system(.subheadline, design: .monospaced))
                            Text(entitlements[key] ?? "").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
            }

            if !state.frameworks.isEmpty {
                Section("Frameworks & Dynamic Libraries") {
                    ForEach(state.frameworks, id: \.relativePath) { framework in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(framework.name).font(.subheadline)
                                if framework.isKnownTweakFramework {
                                    Text("Known tweak/injection framework").font(.caption).foregroundStyle(.orange)
                                }
                            }
                            Spacer()
                            Image(systemName: framework.isSigned ? "checkmark.seal" : "xmark.seal")
                                .foregroundStyle(framework.isSigned ? .green : .secondary)
                        }
                    }
                }
            }

            if !state.networkIndicators.isEmpty {
                Section {
                    ForEach(state.networkIndicators) { indicator in
                        HStack {
                            Text(indicator.value).font(.system(.caption, design: .monospaced))
                            Spacer()
                            if indicator.occurrenceCount > 1 {
                                Text("×\(indicator.occurrenceCount)").font(.caption2).foregroundStyle(.secondary)
                            }
                        }
                    }
                } header: {
                    Text("Network Indicators")
                } footer: {
                    Text("These are strings that look like URLs, hostnames, or IP addresses — not proof the app contacts them.")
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
