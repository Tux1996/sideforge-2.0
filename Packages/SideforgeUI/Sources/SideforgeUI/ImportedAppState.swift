import Foundation
import GuardKit
import SideforgeCore

/// What Discover's import flow has learned about a picked IPA once `StructuralInspector` has
/// run — enough to show the user something real and offer signing, per spec item 46's first
/// working milestone and, since Phase 3, the full Guard report (spec item 32): permissions,
/// entitlements, frameworks/dylibs, and network indicators alongside the manifest and score.
struct ImportedAppState: Hashable, Identifiable {
    let id = UUID()
    let originalIPAURL: URL
    let manifest: IPAManifest
    let originalSHA256: String
    let report: GuardReport
    let permissions: [PermissionUsage]
    let frameworks: [FrameworkInfo]
    let networkIndicators: [NetworkIndicator]
    let entitlements: [String: String]?
    /// The catalog's icon, when this IPA came from a source that provides one (local imports have
    /// none) — saved on the `LibraryEntry` so the Library can show it instead of initials.
    var iconURL: URL? = nil
}
