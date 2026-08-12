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
    static func inspect(sourceFileURL: URL, dependencies: SideforgeDependencies) throws -> ImportedAppState {
        let destinationURL = dependencies.storage.url(for: .originals).appendingPathComponent(sourceFileURL.lastPathComponent)
        if FileManager.default.fileExists(atPath: destinationURL.path) {
            try FileManager.default.removeItem(at: destinationURL)
        }
        try FileManager.default.copyItem(at: sourceFileURL, to: destinationURL)

        let workspace = try dependencies.storage.makeTemporaryWorkspace()
        let result = try StructuralInspector.inspect(ipaAt: destinationURL, extractingTo: workspace)
        let report = RuleBasedRiskEngine().evaluate(findings: result.findings, isIncomplete: result.isIncomplete)

        return ImportedAppState(
            originalIPAURL: destinationURL,
            manifest: result.manifest,
            originalSHA256: result.originalSHA256,
            report: report,
            permissions: result.permissions,
            frameworks: result.frameworks,
            networkIndicators: result.networkIndicators,
            entitlements: result.entitlements
        )
    }
}
