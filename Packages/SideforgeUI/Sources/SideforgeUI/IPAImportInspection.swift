import Foundation
import GuardKit
import SideforgeCore

/// Copies a local IPA file into `Originals/`, extracts it, and runs Guard's structural
/// inspection — the shared second half of both `DiscoverView`'s local-file-import path (Files
/// app picker) and `CatalogAppDetailView`'s download path, so neither duplicates this logic.
/// Callers handle security-scoped resource access themselves before calling this — a file
/// that's already inside Sideforge's own sandbox (a fresh download) doesn't need it, but one
/// handed over by the Files picker does.
enum IPAImportInspection {
    /// `@MainActor`, matching `SideforgeDependencies`' own doc comment: it isn't `Sendable` and
    /// is only ever constructed at the composition root and read from SwiftUI view bodies, both
    /// already main-actor-isolated. Without this, passing it across the `async` call from a
    /// nonisolated `static func` is a real data-race risk the compiler correctly flags.
    @MainActor
    static func inspect(sourceFileURL: URL, iconURL: URL? = nil, dependencies: SideforgeDependencies) async throws -> ImportedAppState {
        let destinationURL = dependencies.storage.url(for: .originals).appendingPathComponent(sourceFileURL.lastPathComponent)
        // Re-signing an app already in the Library inspects the copy that's *already* in
        // `Originals/`. Treating that as an import would delete the destination and then try to
        // copy from the file it just deleted — losing the only copy of the original.
        let didCopy = sourceFileURL.standardizedFileURL != destinationURL.standardizedFileURL
        if didCopy {
            try await copyOriginal(from: sourceFileURL, to: destinationURL)
        }
        // A cancelled import (Discover's Cancel button) must not leave the half-imported copy
        // behind in `Originals/` — nothing in the Library references it, so it would just sit there.
        func discardCopyIfCancelled() throws {
            guard Task.isCancelled else { return }
            if didCopy { try? FileManager.default.removeItem(at: destinationURL) }
            throw CancellationError()
        }
        try discardCopyIfCancelled()

        let workspace = try dependencies.storage.makeTemporaryWorkspace()
        // Nothing downstream references the extraction workspace after `StructuralInspector
        // .inspect` returns below — `ImportedAppState` only carries `originalIPAURL` (in
        // `Originals/`, untouched by this), the parsed manifest, and the Guard report. Signing
        // later does its own separate extraction into its own separate workspace via
        // `SigningPipeline`, which already cleans up after itself the same way. This one didn't,
        // until Phase 8's storage review caught it — every app a user imported or even just
        // browsed-and-downloaded left a full extracted copy here forever.
        defer { try? FileManager.default.removeItem(at: workspace) }

        // Loaded fresh from disk on every inspection rather than cached anywhere — `Rules/` is
        // the single source of truth, so a rule file the user just imported in Settings takes
        // effect on the very next scan without needing any cache-invalidation machinery.
        let ruleLoadResult = RuleFileLoader.loadRules(from: dependencies.storage.url(for: .rules))
        let ruleScanner = RuleBasedMalwareRuleScanner(rules: ruleLoadResult.rules)

        let result = try await StructuralInspector.inspect(
            ipaAt: destinationURL,
            extractingTo: workspace,
            ruleScanner: ruleScanner,
            loadedRuleCount: ruleLoadResult.rules.count
        )
        try discardCopyIfCancelled()
        let report = RuleBasedRiskEngine().evaluate(findings: result.findings, isIncomplete: result.isIncomplete)

        return ImportedAppState(
            originalIPAURL: destinationURL,
            manifest: result.manifest,
            originalSHA256: result.originalSHA256,
            report: report,
            permissions: result.permissions,
            frameworks: result.frameworks,
            networkIndicators: result.networkIndicators,
            entitlements: result.entitlements,
            iconURL: iconURL
        )
    }

    /// Copying a large IPA is real disk I/O. Declared `nonisolated` + `async` so it runs on the
    /// cooperative pool rather than blocking the main actor the caller is on — before this, a
    /// big import froze the UI for the length of the copy.
    private nonisolated static func copyOriginal(from source: URL, to destination: URL) async throws {
        if FileManager.default.fileExists(atPath: destination.path) {
            try FileManager.default.removeItem(at: destination)
        }
        try FileManager.default.copyItem(at: source, to: destination)
    }
}
