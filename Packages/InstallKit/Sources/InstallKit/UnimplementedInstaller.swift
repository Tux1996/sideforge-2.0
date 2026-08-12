import Foundation
import SideforgeCore

/// No real `AppInstaller` is wired up yet. This exists so the composition root has something
/// concrete to inject in Phase 1 without pretending installation works.
///
/// The real constraint driving Phase 4's design (see ROADMAP.md/ARCHITECTURE.md): a
/// non-jailbroken, sideloaded app has no private API to silently install another `.ipa`. The
/// mechanism every comparable tool actually uses — and the one Sideforge's real installer will
/// use — is serving the signed IPA plus an OTA `manifest.plist` over HTTPS (including from an
/// on-device `Network`-framework server) and opening `itms-services://?action=download-manifest`
/// so iOS's own OTA installer takes over. There is no faster or more "automatic" path available
/// on stock iOS, and this type does not pretend otherwise.
public struct UnimplementedInstaller: AppInstaller {
    public struct Failure: SideforgeError {
        public let userFacingMessage: String
        public let technicalDetail: String?
    }

    public let identifier = "com.sideforge.installer.unimplemented"
    public let displayName = "Not Available Yet"

    public init() {}

    public func install(_ package: SignedPackage) async throws {
        throw Failure(
            userFacingMessage: "Installing signed apps isn't available yet.",
            technicalDetail: "No AppInstaller implementation is wired up (Phase 4 work — see ROADMAP.md)."
        )
    }
}
