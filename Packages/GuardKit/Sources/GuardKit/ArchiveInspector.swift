import Foundation
import SideforgeCore

/// Extracts an IPA and locates its `Payload/*.app` — the first step every downstream inspector
/// (this file's siblings, and later Mach-O/entitlement analysis) and the signing pipeline both
/// need. Extraction itself — ZIP parsing, size/entry-count limits, path-traversal rejection —
/// is `SideforgeCore.ZIPReader`'s job (spec item 7); this owns the IPA-specific "exactly one
/// `Payload/*.app`" contract on top of it.
public enum ArchiveInspector {
    public struct Failure: SideforgeError {
        public let userFacingMessage: String
        public let technicalDetail: String?
    }

    public struct ExtractionResult: Sendable {
        public let appBundleURL: URL
        public let entries: [ZIPEntry]
    }

    public static func extractApplicationBundle(
        fromIPAAt ipaURL: URL,
        to destinationDirectory: URL,
        limits: ZIPExtractionLimits = .default
    ) throws -> ExtractionResult {
        let entries = try ZIPReader.extract(at: ipaURL, to: destinationDirectory, limits: limits)

        let payloadURL = destinationDirectory.appendingPathComponent("Payload")
        var isDirectory: ObjCBool = false
        guard
            FileManager.default.fileExists(atPath: payloadURL.path, isDirectory: &isDirectory),
            isDirectory.boolValue
        else {
            throw Failure(
                userFacingMessage: "This doesn't look like a valid IPA — no Payload/ directory found.",
                technicalDetail: "Missing \(payloadURL.path)"
            )
        }

        let contents = try FileManager.default.contentsOfDirectory(
            at: payloadURL,
            includingPropertiesForKeys: [.isDirectoryKey]
        )
        let appBundles = contents.filter { $0.pathExtension == "app" }

        guard !appBundles.isEmpty else {
            throw Failure(
                userFacingMessage: "This doesn't look like a valid IPA — no application bundle found inside Payload/.",
                technicalDetail: "No *.app directory under \(payloadURL.path)"
            )
        }
        guard appBundles.count == 1 else {
            throw Failure(
                userFacingMessage: "This IPA contains more than one application bundle, which Sideforge doesn't support.",
                technicalDetail: "Found \(appBundles.count) *.app bundles: \(appBundles.map(\.lastPathComponent))"
            )
        }

        return ExtractionResult(appBundleURL: appBundles[0], entries: entries)
    }
}
