import CatalogKit
import DownloadKit
import GuardKit
import InstallKit
import SideforgeCore
import SideforgeUI
import SigningKit
import SwiftData
import SwiftUI
import VaultKit

/// The composition root. This is the only place in Sideforge that constructs concrete
/// implementations of the protocols every other module depends on — everything downstream
/// receives them already assembled. See ARCHITECTURE.md.
@main
struct SideforgeAppApp: App {
    /// Owns the concrete dependency graph for this process's lifetime. A struct `App` can't
    /// hold this directly (its properties must be stable across re-evaluation without becoming
    /// observable state themselves), so it's built once into a plain container.
    private let dependencies = AppDependencies()

    var body: some Scene {
        WindowGroup {
            SideforgeRootView(
                activityStore: dependencies.activityStore,
                dependencies: dependencies.uiDependencies
            )
        }
    }
}

/// Concrete instances of every protocol Sideforge's modules define, wired together once.
@MainActor
final class AppDependencies {
    let activityStore = ActivityStore()
    let storage: SideforgeStorage

    let credentialStore: SecureCredentialStore = KeychainCredentialStore()
    let biometricAuthenticator: BiometricAuthenticating = LocalAuthenticationBiometricAuthenticator()

    let riskEngine: RiskEngine = RuleBasedRiskEngine()
    let malwareRuleScanner: MalwareRuleScanner = NullMalwareRuleScanner()

    let certificateVault: CertificateVault
    let certificateManager: CertificateManager
    let provisioningManager: ProvisioningManager

    let signingEngine: AppSigningEngine = ZsignSigningEngine()
    let entitlementManager: EntitlementManager = DefaultEntitlementManager()
    let signingPipeline: SigningPipeline

    let installer = ManifestInstaller()

    let modelContainer: ModelContainer
    let libraryRepository: LibraryRepository

    let catalogRegistry = CatalogRegistry(providers: [
        DirectIPASourceProvider(),
        AltSourceProvider(),
        GitHubReleasesSourceProvider(),
        SideforgeSourceProvider(),
    ])
    let sourceRepository: SourceRepository
    let downloadManager: URLSessionDownloadManager
    let guardReportStore: GuardReportStore

    let uiDependencies: SideforgeDependencies

    init() {
        // Sideforge can't function without its own storage root — Application Support is
        // expected to always be available to a sandboxed app; a failure here means something is
        // fundamentally wrong with the device/install, not a recoverable runtime condition.
        storage = try! SideforgeStorage.standard()

        let vault = KeychainCertificateVault(storage: storage, credentialStore: credentialStore)
        certificateVault = vault
        certificateManager = DefaultCertificateManager(vault: vault)
        provisioningManager = DefaultProvisioningManager(vault: vault)

        signingPipeline = SigningPipeline(
            signingEngine: signingEngine,
            entitlementManager: entitlementManager,
            storage: storage,
            activityStore: activityStore
        )

        modelContainer = try! ModelContainer(for: LibraryEntry.self)
        libraryRepository = SwiftDataLibraryRepository(modelContext: modelContainer.mainContext)

        sourceRepository = JSONSourceRepository(storage: storage)

        // `DownloadSettings.maxConcurrentDownloads` (Settings → Downloads) only takes effect
        // here, at launch — `URLSessionDownloadManager` owns one `URLSession` for its lifetime,
        // so there's no live-reconfiguration path once it's built.
        let downloadConfiguration = URLSessionConfiguration.default
        downloadConfiguration.httpMaximumConnectionsPerHost = DownloadSettings.maxConcurrentDownloads
        downloadManager = URLSessionDownloadManager(activityStore: activityStore, configuration: downloadConfiguration)
        guardReportStore = GuardReportStore(storage: storage)

        // Bundled starter rules (see `BundledMalwareRules`) are seeded as an ordinary file the
        // first time `Rules/` is empty — visible, editable, and deletable by the user exactly
        // like any rule file they add themselves, not invisibly baked into the binary. Never
        // overwrites: once the directory has anything in it (including if the user deleted the
        // starter file on purpose), Sideforge leaves it alone.
        let rulesDirectory = storage.url(for: .rules)
        if (try? FileManager.default.contentsOfDirectory(atPath: rulesDirectory.path))?.isEmpty == true {
            let starterFileURL = rulesDirectory.appendingPathComponent(BundledMalwareRules.fileName)
            try? Data(BundledMalwareRules.json.utf8).write(to: starterFileURL)
        }

        uiDependencies = SideforgeDependencies(
            storage: storage,
            credentialStore: credentialStore,
            certificateVault: certificateVault,
            certificateManager: certificateManager,
            provisioningManager: provisioningManager,
            signingPipeline: signingPipeline,
            libraryRepository: libraryRepository,
            catalogRegistry: catalogRegistry,
            installer: installer,
            sourceRepository: sourceRepository,
            downloadManager: downloadManager,
            guardReportStore: guardReportStore
        )
    }
}
