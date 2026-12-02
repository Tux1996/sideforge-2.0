import Foundation
import VaultKit

/// Which devices the imported provisioning profiles are valid for. A `.mobileprovision` lists the
/// UDIDs it works on, and iOS refuses to install an app signed with a profile that doesn't list
/// the phone ("profile cannot be installed on this device"). Sideforge can't read its own UDID
/// (no public iOS API does) or register new devices (that needs an Apple Developer login), so this
/// is a read-only view over what the profiles already say, plus a UDID the user supplies.
///
/// Pure over its inputs so the rules are testable.
enum DeviceCoverage {
    /// One UDID found in at least one profile, with every profile that lists it.
    struct Device: Identifiable, Equatable {
        let udid: String
        let profiles: [ProvisioningProfileInfo]

        var id: String { udid }
        var validProfiles: [ProvisioningProfileInfo] { profiles.filter { !$0.isExpired } }
    }

    enum Verdict: Equatable {
        /// No profiles imported at all — nothing to compare against.
        case noProfiles
        /// At least one unexpired profile lists this device.
        case covered(profiles: [ProvisioningProfileInfo])
        /// Only expired profiles list it — importing a fresh one fixes it.
        case onlyExpired(profiles: [ProvisioningProfileInfo])
        /// Profiles exist but none lists this device — signing with them won't install here.
        case notCovered
    }

    /// Hex digits with the dashes/spaces dropped, uppercased — UDIDs are written both as
    /// `00008140-000578A02143401C` and without the dash, in either case.
    static func normalized(_ udid: String) -> String {
        udid.filter { $0.isHexDigit }.uppercased()
    }

    /// 24 hex digits (a modern UDID without its dash) or 40 (the older format). Returns the
    /// canonical display form, or nil when the text isn't a UDID.
    static func canonicalUDID(from text: String) -> String? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let digits = normalized(trimmed)
        // Reject anything with characters other than hex, dashes and spaces: `normalized` would
        // otherwise silently drop them and accept garbage like "xyz0000…".
        guard trimmed.allSatisfy({ $0.isHexDigit || $0 == "-" || $0 == " " }) else { return nil }
        switch digits.count {
        case 24: return "\(digits.prefix(8))-\(digits.suffix(16))"
        case 40: return digits
        default: return nil
        }
    }

    /// Every distinct UDID across the profiles, most widely covered first (ties by UDID, so the
    /// order is stable between refreshes).
    static func devices(in profiles: [ProvisioningProfileInfo]) -> [Device] {
        var byUDID: [String: (display: String, profiles: [ProvisioningProfileInfo])] = [:]
        for profile in profiles {
            for udid in profile.provisionedDeviceUDIDs {
                let key = normalized(udid)
                guard !key.isEmpty else { continue }
                var entry = byUDID[key] ?? (udid, [])
                entry.profiles.append(profile)
                byUDID[key] = entry
            }
        }
        return byUDID.values
            .map { Device(udid: $0.display, profiles: $0.profiles) }
            .sorted { lhs, rhs in
                lhs.validProfiles.count != rhs.validProfiles.count
                    ? lhs.validProfiles.count > rhs.validProfiles.count
                    : lhs.udid < rhs.udid
            }
    }

    static func verdict(forUDID udid: String, in profiles: [ProvisioningProfileInfo]) -> Verdict {
        guard !profiles.isEmpty else { return .noProfiles }
        let key = normalized(udid)
        let listing = profiles.filter { $0.provisionedDeviceUDIDs.contains { normalized($0) == key } }
        let valid = listing.filter { !$0.isExpired }
        if !valid.isEmpty { return .covered(profiles: valid) }
        if !listing.isEmpty { return .onlyExpired(profiles: listing) }
        return .notCovered
    }

    /// Whether signing with `profile` would install on the device with this UDID. `nil` when that
    /// can't be said: a profile that lists no devices (enterprise/App Store) isn't device-bound.
    static func profile(_ profile: ProvisioningProfileInfo, coversUDID udid: String) -> Bool? {
        guard !profile.provisionedDeviceUDIDs.isEmpty else { return nil }
        let key = normalized(udid)
        return profile.provisionedDeviceUDIDs.contains { normalized($0) == key }
    }
}

/// The UDID of the phone Sideforge is running on, supplied by the user (iOS doesn't expose it),
/// and the labels they give devices. `UserDefaults`-backed, read fresh at the point of use, like
/// every other Sideforge setting.
enum DeviceSettings {
    private static let thisDeviceUDIDKey = "devices.thisDeviceUDID"
    private static let labelsKey = "devices.labels"

    static var thisDeviceUDID: String? {
        get { UserDefaults.standard.string(forKey: thisDeviceUDIDKey) }
        set { UserDefaults.standard.set(newValue, forKey: thisDeviceUDIDKey) }
    }

    /// User-chosen names keyed by normalized UDID ("Moe's 16e").
    static func label(forUDID udid: String) -> String? {
        let labels = UserDefaults.standard.dictionary(forKey: labelsKey) as? [String: String]
        return labels?[DeviceCoverage.normalized(udid)]
    }

    static func setLabel(_ label: String?, forUDID udid: String) {
        var labels = (UserDefaults.standard.dictionary(forKey: labelsKey) as? [String: String]) ?? [:]
        let key = DeviceCoverage.normalized(udid)
        let trimmed = label?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if trimmed.isEmpty { labels.removeValue(forKey: key) } else { labels[key] = trimmed }
        UserDefaults.standard.set(labels, forKey: labelsKey)
    }
}
