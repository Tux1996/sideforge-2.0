import Foundation

/// The result of structural inspection of an IPA's `Payload/*.app/Info.plist` and directory
/// layout (GuardKit.ArchiveInspector + PlistInspector produce this). This — not anything a
/// catalog source declared — is the source of truth for what an IPA actually contains.
public struct IPAManifest: Codable, Sendable, Hashable {
    public struct DeviceFamily: OptionSet, Codable, Sendable, Hashable {
        public let rawValue: Int
        public init(rawValue: Int) { self.rawValue = rawValue }

        public static let iPhone = DeviceFamily(rawValue: 1 << 0)
        public static let iPad = DeviceFamily(rawValue: 1 << 1)
    }

    public var bundleIdentifier: String
    public var displayName: String
    public var version: String
    public var buildNumber: String
    public var executableName: String
    public var minimumOSVersion: String
    public var supportedArchitectures: [String]
    public var deviceFamilies: DeviceFamily
    public var frameworks: [String]
    public var dylibs: [String]
    public var pluginBundleIdentifiers: [String]
    public var extensionBundleIdentifiers: [String]
    public var embeddedProvisioningProfilePresent: Bool

    public init(
        bundleIdentifier: String,
        displayName: String,
        version: String,
        buildNumber: String,
        executableName: String,
        minimumOSVersion: String,
        supportedArchitectures: [String],
        deviceFamilies: DeviceFamily,
        frameworks: [String] = [],
        dylibs: [String] = [],
        pluginBundleIdentifiers: [String] = [],
        extensionBundleIdentifiers: [String] = [],
        embeddedProvisioningProfilePresent: Bool = false
    ) {
        self.bundleIdentifier = bundleIdentifier
        self.displayName = displayName
        self.version = version
        self.buildNumber = buildNumber
        self.executableName = executableName
        self.minimumOSVersion = minimumOSVersion
        self.supportedArchitectures = supportedArchitectures
        self.deviceFamilies = deviceFamilies
        self.frameworks = frameworks
        self.dylibs = dylibs
        self.pluginBundleIdentifiers = pluginBundleIdentifiers
        self.extensionBundleIdentifiers = extensionBundleIdentifiers
        self.embeddedProvisioningProfilePresent = embeddedProvisioningProfilePresent
    }
}
