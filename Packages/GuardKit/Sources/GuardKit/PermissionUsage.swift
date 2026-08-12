import Foundation

/// A single privacy-sensitive capability an app declares, translated to plain language — spec
/// item 9. Declaring a permission is a fact about the binary; it is never itself evidence of
/// malicious behavior, and Guard findings must not conflate the two (see SECURITY.md).
public struct PermissionUsage: Identifiable, Codable, Sendable, Hashable {
    public var id: String { infoPlistKey }
    /// The raw `Info.plist` key (e.g. `"NSCameraUsageDescription"`) or entitlement key this
    /// permission was derived from.
    public var infoPlistKey: String
    /// Plain-language name shown in the UI (e.g. `"Camera"`).
    public var displayName: String
    /// The developer-supplied usage-description string, if the app included one.
    public var usageDescription: String?

    public init(infoPlistKey: String, displayName: String, usageDescription: String? = nil) {
        self.infoPlistKey = infoPlistKey
        self.displayName = displayName
        self.usageDescription = usageDescription
    }

    /// Known `Info.plist` privacy-usage keys mapped to their plain-language names. Not
    /// exhaustive — `EntitlementAnalyzer` (Phase 3) extends this as real IPAs surface keys
    /// missing from this table.
    public static let knownDisplayNames: [String: String] = [
        "NSCameraUsageDescription": "Camera",
        "NSMicrophoneUsageDescription": "Microphone",
        "NSLocationWhenInUseUsageDescription": "Location",
        "NSLocationAlwaysAndWhenInUseUsageDescription": "Location",
        "NSContactsUsageDescription": "Contacts",
        "NSPhotoLibraryUsageDescription": "Photos",
        "NSPhotoLibraryAddUsageDescription": "Photos",
        "NSBluetoothAlwaysUsageDescription": "Bluetooth",
        "NSLocalNetworkUsageDescription": "Local Network",
        "NSFaceIDUsageDescription": "Face ID",
        "NSCalendarsUsageDescription": "Calendars",
        "NSMotionUsageDescription": "Motion",
    ]
}
