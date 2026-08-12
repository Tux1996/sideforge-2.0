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
                    Label(section.rawValue, systemImage: section.systemImage)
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
                    InstallationSettingsView()
                case .sources:
                    SourcesView()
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
