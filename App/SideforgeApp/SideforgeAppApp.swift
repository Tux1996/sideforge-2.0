import CatalogKit
import DownloadKit
import GuardKit
import InstallKit
import SideforgeCore
import SideforgeUI
import SigningKit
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
            SideforgeRootView(activityStore: dependencies.activityStore)
        }
    }
}

/// Concrete instances of every protocol Sideforge's modules define, wired together once. Phase
/// 1 only has enough real work to construct the foundational pieces (Vault, Guard, Signing,
/// Install, Activity) — CatalogKit/DownloadKit's concrete managers are added once Phase 2/5 give
/// them something real to do.
@MainActor
final class AppDependencies {
    let activityStore = ActivityStore()

    let credentialStore: SecureCredentialStore = KeychainCredentialStore()
    let biometricAuthenticator: BiometricAuthenticating = LocalAuthenticationBiometricAuthenticator()

    let riskEngine: RiskEngine = RuleBasedRiskEngine()
    let malwareRuleScanner: MalwareRuleScanner = NullMalwareRuleScanner()

    let signingEngine: AppSigningEngine = ZsignSigningEngine()
    let entitlementManager: EntitlementManager = DefaultEntitlementManager()

    let installer: AppInstaller = UnimplementedInstaller()

    let catalogRegistry = CatalogRegistry(providers: [
        DirectIPASourceProvider(),
        UnimplementedSourceProvider(sourceKind: .altSource),
        UnimplementedSourceProvider(sourceKind: .gitHubReleases),
        UnimplementedSourceProvider(sourceKind: .sideforgeSource),
    ])
}
