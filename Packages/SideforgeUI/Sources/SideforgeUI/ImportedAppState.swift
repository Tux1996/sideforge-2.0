import Foundation
import GuardKit
import SideforgeCore

/// What Discover's import flow has learned about a picked IPA once `StructuralInspector` has
/// run — enough to show the user something real and offer signing, per spec item 46's first
/// working milestone.
struct ImportedAppState: Hashable {
    let id = UUID()
    let originalIPAURL: URL
    let manifest: IPAManifest
    let originalSHA256: String
    let report: GuardReport
}
