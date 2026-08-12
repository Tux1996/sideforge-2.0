import Foundation
import SideforgeCore

/// A `.mobileprovision` is a CMS/PKCS#7-signed plist. Sideforge only needs to *read* the
/// embedded plist for metadata display, not verify Apple's signature over it — verifying would
/// need Apple's WWDR certificate chain and buys nothing for metadata display, since a forged
/// profile still fails at actual code-signing time. So this locates the embedded
/// `<?xml ... </plist>` payload directly rather than pulling in a full CMS decoder, the same
/// approach used throughout the sideloading ecosystem for this exact purpose.
public enum ProvisioningProfileParser {
    public struct Failure: SideforgeError {
        public let userFacingMessage: String
        public let technicalDetail: String?
    }

    public static func parse(data: Data, id: String = UUID().uuidString) throws -> ProvisioningProfileInfo {
        guard let plistData = extractEmbeddedPlist(from: data) else {
            throw Failure(
                userFacingMessage: "This doesn't look like a valid provisioning profile.",
                technicalDetail: "No <plist> payload found in \(data.count) bytes"
            )
        }

        do {
            let raw = try PropertyListDecoder().decode(RawProfile.self, from: plistData)
            return raw.makeProfileInfo(id: id)
        } catch {
            throw Failure(
                userFacingMessage: "Couldn't read this provisioning profile's contents.",
                technicalDetail: String(describing: error)
            )
        }
    }

    static func extractEmbeddedPlist(from data: Data) -> Data? {
        let startTag = Data("<?xml".utf8)
        let endTag = Data("</plist>".utf8)
        guard
            let startRange = data.range(of: startTag),
            let endRange = data.range(of: endTag, in: startRange.upperBound..<data.endIndex)
        else { return nil }
        return data.subdata(in: startRange.lowerBound..<endRange.upperBound)
    }

    private struct RawProfile: Decodable {
        let Name: String?
        let TeamName: String?
        let TeamIdentifier: [String]?
        let Entitlements: [String: PlistAnyValue]?
        let ProvisionedDevices: [String]?
        let ProvisionsAllDevices: Bool?
        let CreationDate: Date?
        let ExpirationDate: Date?
        let IsXcodeManaged: Bool?

        func makeProfileInfo(id: String) -> ProvisioningProfileInfo {
            let devices = ProvisionedDevices ?? []
            let getTaskAllow = Entitlements?["get-task-allow"]?.boolValue ?? false

            let type: ProvisioningType
            if getTaskAllow, !devices.isEmpty {
                type = .development
            } else if !devices.isEmpty {
                type = .adHoc
            } else if ProvisionsAllDevices == true {
                type = .enterprise
            } else if Entitlements != nil {
                type = .appStore
            } else {
                type = .unknown
            }

            return ProvisioningProfileInfo(
                id: id,
                name: Name ?? "Unnamed Profile",
                teamIdentifiers: TeamIdentifier ?? [],
                teamName: TeamName,
                applicationIdentifier: Entitlements?["application-identifier"]?.stringValue,
                creationDate: CreationDate,
                expirationDate: ExpirationDate,
                provisionedDeviceUDIDs: devices,
                entitlementKeys: Entitlements.map { Array($0.keys).sorted() } ?? [],
                isXcodeManaged: IsXcodeManaged ?? false,
                provisioningType: type
            )
        }
    }
}

/// Provisioning profile entitlement values are heterogeneous (string, bool, array) property-list
/// values. `PropertyListDecoder` needs a concrete type to decode into, so this is a minimal
/// discriminated wrapper — Sideforge only needs a handful of well-known keys' values (see
/// `RawProfile.makeProfileInfo`), full entitlement value analysis belongs to
/// GuardKit's `EntitlementAnalyzer`.
enum PlistAnyValue: Decodable {
    case string(String)
    case bool(Bool)
    case array([PlistAnyValue])
    case other

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let value = try? container.decode(Bool.self) {
            self = .bool(value)
        } else if let value = try? container.decode(String.self) {
            self = .string(value)
        } else if let value = try? container.decode([PlistAnyValue].self) {
            self = .array(value)
        } else {
            self = .other
        }
    }

    var stringValue: String? {
        if case .string(let value) = self { return value }
        return nil
    }

    var boolValue: Bool? {
        if case .bool(let value) = self { return value }
        return nil
    }
}
