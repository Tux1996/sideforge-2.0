import Foundation
import VaultKit

/// The signing-flow view onto `VaultKit.CertificateVault`'s provisioning profiles — picking a
/// sensible default profile for a given team/bundle identifier (spec item 23).
public protocol ProvisioningManager: Sendable {
    func availableProfiles() async throws -> [ProvisioningProfileInfo]
    /// The best profile match for a team, preferring one whose `applicationIdentifier` matches
    /// the target bundle identifier (including wildcard app IDs, e.g. `TEAMID.*`), falling back
    /// to any non-expired profile for that team.
    func defaultProfile(forBundleIdentifier bundleIdentifier: String, teamIdentifier: String?) async throws -> ProvisioningProfileInfo?
}

public struct DefaultProvisioningManager: ProvisioningManager {
    private let vault: CertificateVault

    public init(vault: CertificateVault) {
        self.vault = vault
    }

    public func availableProfiles() async throws -> [ProvisioningProfileInfo] {
        try await vault.provisioningProfiles()
    }

    public func defaultProfile(
        forBundleIdentifier bundleIdentifier: String,
        teamIdentifier: String?
    ) async throws -> ProvisioningProfileInfo? {
        var candidates = try await vault.provisioningProfiles().filter { !$0.isExpired }
        if let teamIdentifier {
            candidates = candidates.filter { $0.teamIdentifiers.contains(teamIdentifier) }
        }

        if let exactMatch = candidates.first(where: { $0.applicationIdentifier == applicationIdentifier(teamIdentifier: teamIdentifier, bundleIdentifier: bundleIdentifier) }) {
            return exactMatch
        }
        if let wildcardMatch = candidates.first(where: { Self.isWildcardApplicationIdentifier($0.applicationIdentifier) }) {
            return wildcardMatch
        }
        return candidates.first
    }

    private func applicationIdentifier(teamIdentifier: String?, bundleIdentifier: String) -> String? {
        guard let teamIdentifier else { return nil }
        return "\(teamIdentifier).\(bundleIdentifier)"
    }

    /// A wildcard app ID (e.g. `"TEAMID.*"`) matches any bundle identifier under that team. Team
    /// membership itself is already enforced by the caller's `teamIdentifiers` filter, so this
    /// only needs to recognize the wildcard suffix.
    static func isWildcardApplicationIdentifier(_ applicationIdentifier: String?) -> Bool {
        applicationIdentifier?.hasSuffix(".*") ?? false
    }
}
