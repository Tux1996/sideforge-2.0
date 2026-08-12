import CatalogKit
import DownloadKit
import GuardKit
import InstallKit
import SideforgeCore
import SigningKit
import SwiftUI
import VaultKit

/// The service dependencies Sideforge's views need, injected once at the composition root and
/// read via `@Environment(\.sideforgeDependencies)`. Bundled into one type rather than one
/// `EnvironmentKey` per service — these always travel together, and none of them are
/// `@Observable` UI state (that's what `ActivityStore` uses the modern per-type
/// `.environment(_:)` mechanism for instead), so a custom key is the right tool here.
public struct SideforgeDependencies {
    public let storage: SideforgeStorage
    public let credentialStore: SecureCredentialStore
    public let certificateVault: CertificateVault
    public let certificateManager: CertificateManager
    public let provisioningManager: ProvisioningManager
    public let signingPipeline: SigningPipeline
    public let libraryRepository: LibraryRepository
    public let catalogRegistry: CatalogRegistry
    /// Concrete, not the `AppInstaller` existential — Settings' trust-status check and profile
    /// preview need `ManifestInstaller`-specific API (`currentTrustAnchor()`,
    /// `checkTrustStatus()`) that isn't part of the general `AppInstaller` protocol. There's only
    /// one production install mechanism today, so this is the same "expose the concrete type"
    /// choice already made for `signingPipeline` above. It's also load-bearing for correctness:
    /// exactly one `ManifestInstaller` must exist app-wide, since two independent instances would
    /// each generate their own leaf certificate under the *same* default Keychain tags and
    /// invalidate each other's.
    public let installer: ManifestInstaller
    public let sourceRepository: SourceRepository
    /// Concrete, same "expose the concrete type when the protocol doesn't cover what the UI
    /// needs" reasoning as `installer` above — `DownloadManager`'s protocol stays source-
    /// agnostic, but `CatalogAppDetailView` needs the checksum-verifying overload that's only on
    /// `URLSessionDownloadManager` itself.
    public let downloadManager: URLSessionDownloadManager
    /// Persists/loads Guard reports for the Security Diff feature — see `GuardReportStore`.
    public let guardReportStore: GuardReportStore

    public init(
        storage: SideforgeStorage,
        credentialStore: SecureCredentialStore,
        certificateVault: CertificateVault,
        certificateManager: CertificateManager,
        provisioningManager: ProvisioningManager,
        signingPipeline: SigningPipeline,
        libraryRepository: LibraryRepository,
        catalogRegistry: CatalogRegistry,
        installer: ManifestInstaller,
        sourceRepository: SourceRepository,
        downloadManager: URLSessionDownloadManager,
        guardReportStore: GuardReportStore
    ) {
        self.storage = storage
        self.credentialStore = credentialStore
        self.certificateVault = certificateVault
        self.certificateManager = certificateManager
        self.provisioningManager = provisioningManager
        self.signingPipeline = signingPipeline
        self.libraryRepository = libraryRepository
        self.catalogRegistry = catalogRegistry
        self.installer = installer
        self.sourceRepository = sourceRepository
        self.downloadManager = downloadManager
        self.guardReportStore = guardReportStore
    }
}

/// Where rule-file-based malware scanning and reputation-provider selection persist across
/// launches — `@AppStorage`-backed, not part of `SideforgeDependencies`, because both are mutable
/// user settings a screen deep in Settings needs to change and have every other screen see
/// immediately. `SideforgeDependencies` is a plain struct snapshotted once at the composition
/// root (see its own doc comment) — genuinely dynamic, cross-screen-visible settings like these
/// belong in persisted storage that every reader re-reads fresh, not in a cached copy that could
/// silently go stale the moment one screen changes it. `ActivityStore` solves the analogous
/// problem for *observable* state via `@Observable`; these are simpler "read fresh each time"
/// settings that don't need live view updates mid-screen.
extension SideforgeDependencies {
    /// Constructs a `ReputationProvider` from whatever's currently selected in Settings, reading
    /// `ReputationSettings`/Keychain fresh each call rather than caching a constructed instance —
    /// there's no live-update mechanism for a plain struct sitting in the SwiftUI environment
    /// (see `SideforgeDependencies`' own doc comment above), so every call site that needs a
    /// provider asks for one at the moment it's actually needed. Returns `nil` — never
    /// `NullReputationProvider` — when nothing is configured, so callers can distinguish "no
    /// provider" from "a provider that always returns no data."
    public func currentReputationProvider() -> (any ReputationProvider)? {
        switch ReputationSettings.providerKind {
        case .none:
            return nil
        case .virusTotal:
            return VirusTotalReputationProvider(apiKeyProvider: { [credentialStore] in
                guard let key = try await credentialStore.retrieveString(forKey: ReputationSettings.virusTotalAPIKeyCredentialKey) else {
                    throw ReputationProviderConfigurationError(userFacingMessage: "No VirusTotal API key is configured — add one in Settings.")
                }
                return key
            })
        case .privateServer:
            guard let baseURL = ReputationSettings.privateServerURL else { return nil }
            return PrivateServerAnalysisProvider(baseURL: baseURL)
        }
    }
}

private struct ReputationProviderConfigurationError: SideforgeError {
    let userFacingMessage: String
}

public enum ReputationSettings {
    public enum ProviderKind: String {
        case none
        case virusTotal
        case privateServer
    }

    private static let providerKindKey = "reputationProviderKind"
    private static let privateServerURLKey = "reputationPrivateServerURL"
    public static let virusTotalAPIKeyCredentialKey = "reputation.virusTotal.apiKey"

    public static var providerKind: ProviderKind {
        get { ProviderKind(rawValue: UserDefaults.standard.string(forKey: providerKindKey) ?? "") ?? .none }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: providerKindKey) }
    }

    public static var privateServerURL: URL? {
        get { UserDefaults.standard.string(forKey: privateServerURLKey).flatMap(URL.init(string:)) }
        set { UserDefaults.standard.set(newValue?.absoluteString, forKey: privateServerURLKey) }
    }
}

private struct SideforgeDependenciesKey: EnvironmentKey {
    // `SideforgeDependencies` isn't `Sendable` (it carries `LibraryRepository`, a `@MainActor`
    // protocol) and never needs to be — it's only ever constructed at the composition root and
    // read from SwiftUI view bodies, both already main-actor-isolated. The default is always
    // `nil`, so there's no actual shared mutable state to race on.
    nonisolated(unsafe) static let defaultValue: SideforgeDependencies? = nil
}

extension EnvironmentValues {
    public var sideforgeDependencies: SideforgeDependencies? {
        get { self[SideforgeDependenciesKey.self] }
        set { self[SideforgeDependenciesKey.self] = newValue }
    }
}
