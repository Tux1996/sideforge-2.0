import Foundation
import SideforgeCore
import VaultKit

/// What's still missing before Sideforge can sign and install an app. Pure over its inputs (and
/// the clock) so the rules are testable; `load(dependencies:)` is the only part that touches the
/// vault/Keychain.
///
/// "Ready to sign" needs a non-expired certificate *and* a non-expired provisioning profile —
/// an expired one fails at signing time with an unhelpful error, so it's reported here as missing.
/// "Ready to install" needs the relay server's URL and shared secret (see `RelayInstallSettings`).
struct SetupStatus: Equatable {
    var validCertificateCount: Int
    var validProfileCount: Int
    var isRelayURLSet: Bool
    var isRelaySecretSet: Bool

    var canSign: Bool { validCertificateCount > 0 && validProfileCount > 0 }
    var canInstall: Bool { isRelayURLSet && isRelaySecretSet }
    var isComplete: Bool { canSign && canInstall }

    static func make(
        certificates: [SigningCertificate],
        profiles: [ProvisioningProfileInfo],
        relayURL: URL?,
        hasRelaySecret: Bool
    ) -> SetupStatus {
        SetupStatus(
            validCertificateCount: certificates.filter { !$0.isExpired }.count,
            validProfileCount: profiles.filter { !$0.isExpired }.count,
            isRelayURLSet: relayURL != nil,
            isRelaySecretSet: hasRelaySecret
        )
    }

    @MainActor
    static func load(dependencies: SideforgeDependencies) async -> SetupStatus {
        let certificates = (try? await dependencies.certificateVault.certificates()) ?? []
        let profiles = (try? await dependencies.certificateVault.provisioningProfiles()) ?? []
        let secret = try? await dependencies.credentialStore.retrieveString(forKey: RelayInstallSettings.sharedSecretCredentialKey)
        return make(
            certificates: certificates,
            profiles: profiles,
            relayURL: RelayInstallSettings.baseURL,
            hasRelaySecret: secret?.isEmpty == false
        )
    }
}
