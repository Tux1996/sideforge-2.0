import Foundation
import SideforgeCore

/// Whether this device's iOS meets an app's declared minimum, so a catalog app that can't launch
/// here is flagged before the user downloads and signs it.
enum OSRequirement {
    static func isMet(minimumOS: String?, currentOS: String) -> Bool {
        guard let minimumOS, !minimumOS.isEmpty else { return true }
        return !VersionComparator.isNewer(minimumOS, than: currentOS)
    }

    static var currentOSVersionString: String {
        let version = ProcessInfo.processInfo.operatingSystemVersion
        return "\(version.majorVersion).\(version.minorVersion).\(version.patchVersion)"
    }
}
