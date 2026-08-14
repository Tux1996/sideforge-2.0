import SwiftUI

/// Spec item 30's full Settings section list. Each row already navigates somewhere real (a
/// placeholder detail screen naming which phase implements it) rather than doing nothing when
/// tapped — the navigation structure itself is real, even though most destinations aren't built
/// out yet.
struct SettingsView: View {
    private enum Section: String, Identifiable, CaseIterable {
        case certificates = "Certificates"
        case provisioningProfiles = "Provisioning Profiles"
        case devices = "Devices"
        case sources = "Sources"
        case guardSettings = "Sideforge Guard"
        case reputationProviders = "Reputation Providers"
        case signingDefaults = "Signing Defaults"
        case installation = "Installation"
        case downloads = "Downloads"
        case storage = "Storage"
        case privacy = "Privacy"
        case security = "Security"
        case appearance = "Appearance"
        case advanced = "Advanced"
        case openSourceLicenses = "Open Source Licenses"
        case about = "About"

        var id: String { rawValue }

        var systemImage: String {
            switch self {
            case .certificates: "checkmark.seal"
            case .provisioningProfiles: "doc.badge.gearshape"
            case .devices: "iphone"
            case .sources: "tray.full"
            case .guardSettings: "shield"
            case .reputationProviders: "network"
            case .signingDefaults: "signature"
            case .installation: "arrow.down.app"
            case .downloads: "arrow.down.circle"
            case .storage: "internaldrive"
            case .privacy: "hand.raised"
            case .security: "lock"
            case .appearance: "paintbrush"
            case .advanced: "wrench.and.screwdriver"
            case .openSourceLicenses: "doc.text"
            case .about: "info.circle"
            }
        }

        /// The colored square behind each row's icon, iOS Settings-app style — purely a visual
        /// grouping cue, chosen for variety and legibility, not semantically tied to risk colors
        /// (which stay reserved for actual Guard verdicts, never decoration). Deliberately a
        /// varied system-color rainbow scoped to just this screen, not the Sideforge Orange
        /// brand palette (`ForgePalette.swift`) everything else in the app draws from — Settings'
        /// icon chips are the one place distinguishing many rows at a glance wins over brand
        /// consistency.
        var iconTint: Color {
            switch self {
            case .certificates, .provisioningProfiles, .signingDefaults: .indigo
            case .devices, .installation: .cyan
            case .sources, .downloads: .orange
            case .guardSettings, .reputationProviders: .teal
            case .storage: .gray
            case .privacy, .security: .blue
            case .appearance: .pink
            case .advanced: .gray
            case .openSourceLicenses, .about: .brown
            }
        }

        /// Which phase (ROADMAP.md) actually implements this section — shown on its placeholder
        /// detail screen so it's clear this is a real navigation target, not a dead end.
        var implementingPhase: String {
            switch self {
            case .certificates, .provisioningProfiles: "Phase 2 — Core IPA Pipeline"
            case .devices: "Phase 4 — Installation"
            case .sources: "Phase 5 — Catalog"
            case .guardSettings: "Phase 3 — Guard"
            case .reputationProviders: "Phase 7 — Advanced Security"
            case .signingDefaults: "Phase 2 — Core IPA Pipeline"
            case .installation: "Phase 4 — Installation"
            case .downloads, .storage: "Phase 2 — Core IPA Pipeline"
            case .privacy, .security: "Phase 7 — Advanced Security"
            case .appearance, .advanced: "Phase 6 — Premium UI"
            case .openSourceLicenses, .about: "Phase 6 — Premium UI"
            }
        }
    }

    var body: some View {
        NavigationStack {
            List(Section.allCases) { section in
                NavigationLink(value: section) {
                    Label {
                        Text(section.rawValue)
                    } icon: {
                        Image(systemName: section.systemImage)
                            .foregroundStyle(.white)
                            .frame(width: 28, height: 28)
                            .background(section.iconTint.gradient, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                    }
                }
            }
            .navigationTitle("Settings")
            .navigationDestination(for: Section.self) { section in
                switch section {
                case .certificates:
                    CertificatesView()
                case .provisioningProfiles:
                    ProvisioningProfilesView()
                case .installation:
                    RelayInstallSettingsView()
                case .sources:
                    SourcesView()
                case .reputationProviders:
                    ReputationProvidersView()
                case .signingDefaults:
                    SigningDefaultsView()
                case .guardSettings:
                    SideforgeGuardSettingsView()
                case .downloads:
                    DownloadsView()
                case .storage:
                    StorageView()
                case .privacy:
                    PrivacyView()
                case .security:
                    SecurityRulesView()
                case .appearance:
                    AppearanceView()
                case .advanced:
                    AdvancedView()
                case .about:
                    AboutView()
                case .openSourceLicenses:
                    OpenSourceLicensesView()
                default:
                    SettingsSectionPlaceholder(section: section.rawValue, implementingPhase: section.implementingPhase)
                }
            }
        }
    }
}

private struct SettingsSectionPlaceholder: View {
    let section: String
    let implementingPhase: String

    var body: some View {
        ContentUnavailableView {
            Label(section, systemImage: "hammer")
        } description: {
            Text("\(section) isn't built yet. It's planned for \(implementingPhase) — see ROADMAP.md.")
        }
        .navigationTitle(section)
        .navigationBarTitleDisplayMode(.inline)
    }
}

#Preview {
    SettingsView()
}
