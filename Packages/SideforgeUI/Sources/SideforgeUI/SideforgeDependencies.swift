import CatalogKit
import DownloadKit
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
        downloadManager: URLSessionDownloadManager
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
