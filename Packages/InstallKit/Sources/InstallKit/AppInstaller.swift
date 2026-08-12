import Foundation

/// A mechanism for getting a `SignedPackage` onto the device. Kept as a protocol — spec item 26
/// — because iOS's actual sideload-install constraints (see `UnimplementedInstaller`'s doc
/// comment) mean Sideforge may eventually offer more than one mechanism, and installation must
/// never be hard-coded into the signing service.
public protocol AppInstaller: Sendable {
    var identifier: String { get }
    var displayName: String { get }
    func install(_ package: SignedPackage) async throws -> InstallHandoff
}

/// What an `AppInstaller` hands back once it's done its own work: completing an OTA install
/// fundamentally requires a UI-layer action (`UIApplication.open` on an `itms-services://` URL),
/// which InstallKit correctly has no business performing itself — it has no UIKit/SwiftUI
/// dependency. The caller (SideforgeUI) is responsible for actually opening the URL.
public enum InstallHandoff: Sendable {
    case openURL(URL)
}
