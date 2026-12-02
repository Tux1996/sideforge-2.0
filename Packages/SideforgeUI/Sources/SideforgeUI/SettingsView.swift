import SwiftUI

/// Spec item 30's Settings section list. Every row navigates to a real, working screen — a
/// section that isn't built yet is left out rather than shown as a dead end. (Devices is read-only:
/// it shows what the provisioning profiles say, since registering devices would need real Apple
/// Developer API access.)
struct SettingsView: View {
    @Environment(\.sideforgeDependencies) private var dependencies
    @State private var setup: SetupStatus?
    @State private var devicesSubtitle: String?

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
            case .devices: "iphone.gen3"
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
            case .installation: .cyan
            case .devices: .green
            case .sources, .downloads: .orange
            case .guardSettings, .reputationProviders: .teal
            case .storage: .gray
            case .privacy, .security: .blue
            case .appearance: .pink
            case .advanced: .gray
            case .openSourceLicenses, .about: .brown
            }
        }
    }

    var body: some View {
        NavigationStack {
            List(Section.allCases) { section in
                NavigationLink(value: section) {
                    Label {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(section.rawValue)
                            if let subtitle = subtitle(for: section) {
                                Text(subtitle)
                                    .font(.caption)
                                    .foregroundStyle(subtitle.hasPrefix("Not ") || subtitle.hasPrefix("None") ? Color.orange : Color.secondary)
                            }
                        }
                    } icon: {
                        Image(systemName: section.systemImage)
                            .foregroundStyle(.white)
                            .frame(width: 28, height: 28)
                            .background(section.iconTint.gradient, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                    }
                }
            }
            .navigationTitle("Settings")
            .task { await refreshSetup() }
            .navigationDestination(for: Section.self) { section in
                switch section {
                case .certificates:
                    CertificatesView()
                case .provisioningProfiles:
                    ProvisioningProfilesView()
                case .devices:
                    DevicesView()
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
                }
            }
        }
    }
}

extension SettingsView {
    private func refreshSetup() async {
        guard let dependencies else { return }
        setup = await SetupStatus.load(dependencies: dependencies)
        let profiles = (try? await dependencies.certificateVault.provisioningProfiles()) ?? []
        if let udid = DeviceSettings.thisDeviceUDID {
            switch DeviceCoverage.verdict(forUDID: udid, in: profiles) {
            case .covered: devicesSubtitle = "This phone is covered"
            case .onlyExpired: devicesSubtitle = "Not covered — profile expired"
            case .notCovered: devicesSubtitle = "Not covered — this phone isn't in your profiles"
            case .noProfiles: devicesSubtitle = nil
            }
        } else {
            let count = DeviceCoverage.devices(in: profiles).count
            devicesSubtitle = count > 0 ? "\(count) in your profiles" : nil
        }
    }

    /// One line of live status under the rows where "is this set up?" is the first thing you'd
    /// want to know — nothing for the rest, rather than filler text on every row.
    private func subtitle(for section: Section) -> String? {
        guard let setup else { return nil }
        switch section {
        case .certificates:
            return setup.validCertificateCount > 0 ? "\(setup.validCertificateCount) valid" : "None valid — import one"
        case .provisioningProfiles:
            return setup.validProfileCount > 0 ? "\(setup.validProfileCount) valid" : "None valid — import one"
        case .devices:
            return devicesSubtitle
        case .installation:
            return setup.canInstall ? "Relay configured" : "Not set up"
        default:
            return nil
        }
    }
}

#Preview {
    SettingsView()
}
