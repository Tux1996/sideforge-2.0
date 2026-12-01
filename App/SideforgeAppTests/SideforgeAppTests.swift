import CatalogKit
import Foundation
import GuardKit
import InstallKit
import SideforgeCore
import SideforgeUI
import SigningKit
import Testing
import VaultKit

@testable import Sideforge

/// A single end-to-end smoke test: build the same composition root the real app uses and
/// exercise a couple of its dependencies' happy-and-sad paths together. Each package already has
/// its own thorough test suite (`swift test` in `Packages/*`) — this exists to catch the one
/// class of bug those can't: the pieces failing to link or wire together at the app-target
/// level, which is exactly what "first working milestone" (ROADMAP.md) needs to keep proving as
/// Phase 2 fills these in.
@MainActor
struct SideforgeAppTests {
    @Test func compositionRootConstructsWithoutCrashing() {
        let dependencies = AppDependencies()

        #expect(dependencies.activityStore.records.isEmpty)
        // Install is relay-based and only exists once the user configures a relay server — a
        // fresh composition root has none, so nothing should be handed out yet.
        #expect(dependencies.uiDependencies.currentInstaller() == nil || RelayInstallSettings.baseURL != nil)
    }

    @Test func riskEngineAndSigningEngineAgreeOnAnUnsignedApp() async throws {
        let dependencies = AppDependencies()

        let report = dependencies.riskEngine.evaluate(findings: [], isIncomplete: false)
        #expect(report.classification == .lowRisk)

        await #expect(throws: ZsignSigningEngine.Failure.self) {
            _ = try await dependencies.signingEngine.sign(
                application: URL(filePath: "/tmp/does-not-exist.app"),
                configuration: SigningConfiguration() // no signing identity configured
            )
        }
    }

    @Test func catalogRegistryRoutesDirectIPASource() async throws {
        let dependencies = AppDependencies()
        let source = CatalogSource(
            id: "direct.test",
            name: "Test Direct Source",
            kind: .directIPA,
            feedURL: URL(string: "https://example.com/Apollo.ipa"),
            trust: .unverified
        )

        let apps = try await dependencies.catalogRegistry.apps(for: source)
        #expect(apps.count == 1)
        #expect(apps[0].name == "Apollo")
    }
}
