import GuardKit
import SideforgeCore
import SwiftUI

/// What was learned about a freshly imported IPA — spec item 31's app detail screen / item 32's
/// Guard report. `DisclosureGroup`s for Permissions/Frameworks/Network Indicators mean a clean
/// app doesn't force a long scroll through mostly-empty sections; the hero header and
/// `GuardScoreGauge`/`RiskBadge` are Phase 6's concrete "Guard report" visual-quality pass —
/// backed by the same real `GuardReport` `RiskEngine` already computes, no new scoring logic.
struct ImportedAppView: View {
    let state: ImportedAppState

    @Environment(\.sideforgeDependencies) private var dependencies
    @State private var isPresentingSignSheet = false
    @State private var signSuccessMessage: String?
    @State private var isShowingHighRiskConfirmation = false
    @State private var reputationFinding: GuardFinding?
    @State private var isCheckingReputation = false
    @State private var reputationErrorMessage: String?

    var body: some View {
        List {
            Section {
                HStack(spacing: 16) {
                    AppIconView(name: state.manifest.displayName, size: 64)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(state.manifest.displayName).font(.title3.bold())
                        Text(state.manifest.bundleIdentifier)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Text("\(state.manifest.version) (\(state.manifest.buildNumber))")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    GuardScoreGauge(score: state.report.score, classification: state.report.classification, size: 60)
                }
                .padding(.vertical, 8)

                RiskBadge(classification: state.report.classification)
            }

            Section("Application") {
                LabeledContent("Minimum OS", value: state.manifest.minimumOSVersion)
                if !state.manifest.supportedArchitectures.isEmpty {
                    LabeledContent("Architecture", value: state.manifest.supportedArchitectures.joined(separator: ", "))
                }
            }

            Section("Integrity") {
                LabeledContent("SHA-256", value: state.originalSHA256)
                    .font(.system(.caption, design: .monospaced))
            }

            Section("Sideforge Guard Findings") {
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

            Section("Reputation") {
                if let reputationFinding {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(reputationFinding.title).font(.subheadline.bold())
                        Text(reputationFinding.explanation).font(.caption).foregroundStyle(.secondary)
                        if let evidence = reputationFinding.evidence, !evidence.isEmpty {
                            Text(evidence).font(.caption2).foregroundStyle(.tertiary)
                        }
                    }
                    .padding(.vertical, 2)
                } else if dependencies?.currentReputationProvider() != nil {
                    Button {
                        Task { await checkReputation() }
                    } label: {
                        if isCheckingReputation {
                            ProgressView()
                        } else {
                            Text("Check Reputation")
                        }
                    }
                    .disabled(isCheckingReputation)
                    if let reputationErrorMessage {
                        Text(reputationErrorMessage).font(.caption).foregroundStyle(.red)
                    }
                } else {
                    Text("No reputation provider configured. Enable one in Settings → Reputation Providers — Sideforge only ever sends a SHA-256 hash, never the file itself.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            if !state.permissions.isEmpty {
                DisclosureGroup("Permissions (\(state.permissions.count))") {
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
                DisclosureGroup("Entitlements (\(entitlements.count))") {
                    ForEach(entitlements.keys.sorted(), id: \.self) { key in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(key).font(.system(.subheadline, design: .monospaced))
                            Text(entitlements[key] ?? "").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
            }

            if !state.frameworks.isEmpty {
                DisclosureGroup("Frameworks & Dynamic Libraries (\(state.frameworks.count))") {
                    ForEach(state.frameworks, id: \.relativePath) { framework in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(framework.name).font(.subheadline)
                                if framework.isKnownTweakFramework {
                                    Text("Known tweak/injection framework").font(.caption).foregroundStyle(.orange)
                                }
                            }
                            Spacer()
                            // Real accessibility gap, not just decoration: signed/unsigned here
                            // is conveyed only by icon shape + color, with no text equivalent
                            // anywhere in the row — a VoiceOver user got "checkmark seal, image"
                            // and a user who can't distinguish the color got nothing at all.
                            Image(systemName: framework.isSigned ? "checkmark.seal" : "xmark.seal")
                                .foregroundStyle(framework.isSigned ? .green : .secondary)
                                .accessibilityLabel(framework.isSigned ? "Signed" : "Not signed")
                        }
                    }
                }
            }

            if !state.networkIndicators.isEmpty {
                DisclosureGroup("Network Indicators (\(state.networkIndicators.count))") {
                    Text("Strings that look like URLs, hostnames, or IP addresses — not proof the app contacts them.")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    ForEach(state.networkIndicators) { indicator in
                        HStack {
                            Text(indicator.value).font(.system(.caption, design: .monospaced))
                            Spacer()
                            if indicator.occurrenceCount > 1 {
                                Text("×\(indicator.occurrenceCount)").font(.caption2).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }

            Section {
                Button("Sign…") { signButtonTapped() }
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
        .confirmationDialog(
            "\(state.report.classification.displayName): Sign Anyway?",
            isPresented: $isShowingHighRiskConfirmation,
            titleVisibility: .visible
        ) {
            Button("Sign Anyway", role: .destructive) { isPresentingSignSheet = true }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Sideforge Guard classified this app \(state.report.classification.displayName) — review the findings above before proceeding. Turn this confirmation off in Settings → Sideforge Guard.")
        }
    }

    private var isHighRiskOrKnownThreat: Bool {
        state.report.classification == .highRisk || state.report.classification == .knownThreat
    }

    private func signButtonTapped() {
        if GuardSettings.requireConfirmationForHighRisk, isHighRiskOrKnownThreat {
            isShowingHighRiskConfirmation = true
        } else {
            isPresentingSignSheet = true
        }
    }

    private func checkReputation() async {
        guard let dependencies, let provider = dependencies.currentReputationProvider() else { return }
        isCheckingReputation = true
        reputationErrorMessage = nil
        defer { isCheckingReputation = false }

        do {
            guard let result = try await provider.lookupReputation(sha256: state.originalSHA256) else {
                reputationFinding = GuardFinding(
                    id: "reputation.no-data",
                    polarity: .informational,
                    severity: .informational,
                    title: "No reputation data",
                    explanation: "\(provider.name) has no record of this file's hash.",
                    scoreImpact: 0
                )
                return
            }
            reputationFinding = ReputationThresholdPolicy().finding(for: result)
            PrivacyActivityLog.record(providerName: provider.name, sha256: state.originalSHA256, dependencies: dependencies)
        } catch {
            reputationErrorMessage = (error as? any SideforgeError)?.userFacingMessage ?? error.localizedDescription
        }
    }
}
