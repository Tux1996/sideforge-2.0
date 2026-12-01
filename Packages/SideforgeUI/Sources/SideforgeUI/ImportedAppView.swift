import GuardKit
import SideforgeCore
import SwiftUI
import UIKit

/// What was learned about a freshly imported IPA — spec item 31's app detail screen / item 32's
/// Guard report. `DisclosureGroup`s for Permissions/Frameworks/Network Indicators mean a clean
/// app doesn't force a long scroll through mostly-empty sections; the hero header and
/// `GuardScoreGauge`/`RiskBadge` are Phase 6's concrete "Guard report" visual-quality pass —
/// backed by the same real `GuardReport` `RiskEngine` already computes, no new scoring logic.
struct ImportedAppView: View {
    let state: ImportedAppState
    /// Set when the user arrived via an "Update" button: the Sign sheet opens on its own (after
    /// the normal high-risk confirmation, and the Security Diff inside it) so an update is
    /// download → review → sign rather than a hunt for the Sign button. Guard still runs first.
    var autoPresentSign = false

    @Environment(\.sideforgeDependencies) private var dependencies
    @State private var isPresentingSignSheet = false
    @State private var signSuccessMessage: String?
    @State private var isShowingHighRiskConfirmation = false
    @State private var reputationFinding: GuardFinding?
    @State private var isCheckingReputation = false
    @State private var reputationErrorMessage: String?
    @State private var expandedGroups: Set<DetailGroup> = []
    @State private var didAutoPresentSign = false

    /// The collapsible detail sections the count chips jump to.
    private enum DetailGroup: String, Hashable {
        case permissions, entitlements, frameworks, network
    }

    var body: some View {
        ScrollViewReader { proxy in
            list(proxy: proxy)
        }
        .navigationTitle(state.manifest.displayName)
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) { signBar }
        .task {
            guard autoPresentSign, !didAutoPresentSign else { return }
            didAutoPresentSign = true
            signButtonTapped()
        }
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

    /// Always visible, not the last row of a long list: the whole point of the screen is the
    /// decision to sign, and it shouldn't take a scroll past every finding to find the button.
    private var signBar: some View {
        Button {
            signButtonTapped()
        } label: {
            Label("Sign…", systemImage: "signature")
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.borderedProminent)
        .controlSize(.large)
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(.bar)
    }

    /// A soft forge-glow wash behind the hero so the screen reads as Sideforge's, not stock.
    private static var heroBackground: some View {
        LinearGradient(
            colors: [Color.forgeGlow.opacity(0.07), Color.moltenHighlight.opacity(0.02)],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
        .background(Color(uiColor: .secondarySystemGroupedBackground))
    }

    private func binding(for group: DetailGroup) -> Binding<Bool> {
        Binding(
            get: { expandedGroups.contains(group) },
            set: { isExpanded in
                if isExpanded { expandedGroups.insert(group) } else { expandedGroups.remove(group) }
            }
        )
    }

    private func jump(to group: DetailGroup, proxy: ScrollViewProxy) {
        withAnimation {
            expandedGroups.insert(group)
            proxy.scrollTo(group, anchor: .top)
        }
    }

    private func list(proxy: ScrollViewProxy) -> some View {
        List {
            Section {
                HStack(spacing: 16) {
                    AppIconView(name: state.manifest.displayName, size: 64, iconURL: state.iconURL)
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

                chips(proxy: proxy)
            }
            .listRowBackground(Self.heroBackground)

            Section("Application") {
                LabeledContent("Minimum OS", value: state.manifest.minimumOSVersion)
                if !state.manifest.supportedArchitectures.isEmpty {
                    LabeledContent("Architecture", value: state.manifest.supportedArchitectures.joined(separator: ", "))
                }
            }

            Section("Integrity") {
                VStack(alignment: .leading, spacing: 4) {
                    Text("SHA-256").font(.subheadline)
                    Text(state.originalSHA256)
                        .font(.system(.caption, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                }
                .contextMenu {
                    Button("Copy SHA-256", systemImage: "doc.on.doc") {
                        UIPasteboard.general.string = state.originalSHA256
                    }
                }
            }

            Section {
                ForEach(FindingOrdering.sorted(state.report.findings), id: \.id) { finding in
                    FindingRow(finding: finding)
                }
            } header: {
                Text("Sideforge Guard Findings")
            } footer: {
                if dependencies?.currentReputationProvider() == nil, reputationFinding == nil {
                    Text("Optional: check this file's hash against a reputation provider in Settings → Reputation Providers. Only the hash is ever sent.")
                }
            }

            if reputationFinding != nil || dependencies?.currentReputationProvider() != nil {
                Section("Reputation") {
                    if let reputationFinding {
                        FindingRow(finding: reputationFinding)
                    } else {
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
                    }
                }
            }

            if !state.permissions.isEmpty {
                DisclosureGroup("Permissions (\(state.permissions.count))", isExpanded: binding(for: .permissions)) {
                    ForEach(state.permissions) { permission in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(permission.displayName).font(.subheadline)
                            if let usageDescription = permission.usageDescription {
                                Text(usageDescription).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
                .id(DetailGroup.permissions)
            }

            if let entitlements = state.entitlements, !entitlements.isEmpty {
                DisclosureGroup("Entitlements (\(entitlements.count))", isExpanded: binding(for: .entitlements)) {
                    ForEach(entitlements.keys.sorted(), id: \.self) { key in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(key).font(.system(.subheadline, design: .monospaced))
                            Text(entitlements[key] ?? "").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
                .id(DetailGroup.entitlements)
            }

            if !state.frameworks.isEmpty {
                DisclosureGroup("Frameworks & Dynamic Libraries (\(state.frameworks.count))", isExpanded: binding(for: .frameworks)) {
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
                .id(DetailGroup.frameworks)
            }

            if !state.networkIndicators.isEmpty {
                DisclosureGroup("Network Indicators (\(state.networkIndicators.count))", isExpanded: binding(for: .network)) {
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
                .id(DetailGroup.network)
            }

        }
    }

    /// Counts of what's in each collapsible section — tap one to expand it and scroll there. A
    /// clean app has small numbers across the board; an alarming one is obvious from the hero
    /// before reading a single row.
    private func chips(proxy: ScrollViewProxy) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                chip("Permissions", count: state.permissions.count, group: .permissions, proxy: proxy)
                chip("Entitlements", count: state.entitlements?.count ?? 0, group: .entitlements, proxy: proxy)
                chip("Frameworks", count: state.frameworks.count, group: .frameworks, proxy: proxy)
                chip("Network", count: state.networkIndicators.count, group: .network, proxy: proxy)
            }
        }
        .scrollClipDisabled()
        .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 16))
    }

    @ViewBuilder
    private func chip(_ title: String, count: Int, group: DetailGroup, proxy: ScrollViewProxy) -> some View {
        Button {
            jump(to: group, proxy: proxy)
        } label: {
            Text("\(title) \(count)")
                .font(.caption.weight(.medium))
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(.quaternary, in: Capsule())
        }
        .buttonStyle(.plain)
        .disabled(count == 0)
        .opacity(count == 0 ? 0.5 : 1)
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

/// One Guard finding with a glyph that says what kind it is without reading the title: a coloured
/// warning for negatives (by severity), a neutral "i" for informational, a check for positive.
/// Evidence stays `.secondary` — `.tertiary` at caption size was too faint to read comfortably.
private struct FindingRow: View {
    let finding: GuardFinding

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: symbol)
                .foregroundStyle(tint)
                .frame(width: 20)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(finding.title).font(.subheadline.bold())
                Text(finding.explanation).font(.caption).foregroundStyle(.secondary)
                if let evidence = finding.evidence, !evidence.isEmpty {
                    Text(evidence).font(.caption).foregroundStyle(.secondary).italic()
                }
            }
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(accessibilityPrefix + finding.title)
    }

    private var accessibilityPrefix: String {
        switch finding.polarity {
        case .negative: "\(finding.severity.rawValue.capitalized) severity: "
        case .informational: "Note: "
        case .positive: "Good: "
        }
    }

    private var symbol: String {
        switch finding.polarity {
        case .negative: finding.severity >= .high ? "exclamationmark.triangle.fill" : "exclamationmark.circle.fill"
        case .informational: "info.circle"
        case .positive: "checkmark.circle.fill"
        }
    }

    private var tint: Color {
        switch finding.polarity {
        case .negative:
            switch finding.severity {
            case .critical, .high: .red
            case .medium: .orange
            case .low, .informational: .yellow
            }
        case .informational: .secondary
        case .positive: .green
        }
    }
}
