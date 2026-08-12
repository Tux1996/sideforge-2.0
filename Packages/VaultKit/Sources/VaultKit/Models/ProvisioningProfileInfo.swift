import Foundation

/// Metadata extracted from a `.mobileprovision` — spec item 5's "extract and display" list.
/// Entitlement *values* (as opposed to just which keys are present) are GuardKit's
/// `EntitlementAnalyzer`'s concern, not VaultKit's.
public struct ProvisioningProfileInfo: Identifiable, Codable, Sendable, Hashable {
    public let id: String
    public var name: String
    public var teamIdentifiers: [String]
    public var teamName: String?
    public var applicationIdentifier: String?
    public var creationDate: Date?
    public var expirationDate: Date?
    public var provisionedDeviceUDIDs: [String]
    public var entitlementKeys: [String]
    public var isXcodeManaged: Bool
    public var provisioningType: ProvisioningType

    public init(
        id: String,
        name: String,
        teamIdentifiers: [String],
        teamName: String?,
        applicationIdentifier: String?,
        creationDate: Date?,
        expirationDate: Date?,
        provisionedDeviceUDIDs: [String],
        entitlementKeys: [String],
        isXcodeManaged: Bool,
        provisioningType: ProvisioningType
    ) {
        self.id = id
        self.name = name
        self.teamIdentifiers = teamIdentifiers
        self.teamName = teamName
        self.applicationIdentifier = applicationIdentifier
        self.creationDate = creationDate
        self.expirationDate = expirationDate
        self.provisionedDeviceUDIDs = provisionedDeviceUDIDs
        self.entitlementKeys = entitlementKeys
        self.isXcodeManaged = isXcodeManaged
        self.provisioningType = provisioningType
    }

    public var isExpired: Bool {
        guard let expirationDate else { return false }
        return expirationDate < .now
    }
}
