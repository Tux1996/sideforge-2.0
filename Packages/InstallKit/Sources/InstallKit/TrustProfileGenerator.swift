import Foundation
import SideforgeCore

/// Builds the one-time `.mobileconfig` trust profile a user installs (Settings → General → VPN
/// & Device Management — the same standard flow every MDM/dev-proxy tool uses) to trust
/// Sideforge's local certificate authority. Real, `Codable`-backed plist construction, not
/// string templating — `PayloadType: com.apple.security.root` is Apple's documented profile
/// payload type for installing a trusted root certificate.
public enum TrustProfileGenerator {
    public struct Failure: SideforgeError {
        public let userFacingMessage: String
        public let technicalDetail: String?
    }

    private struct CertificatePayload: Encodable {
        let payloadCertificateFileName: String
        let payloadContent: Data
        let payloadDescription: String
        let payloadDisplayName: String
        let payloadIdentifier: String
        let payloadType: String
        let payloadUUID: String
        let payloadVersion: Int

        enum CodingKeys: String, CodingKey {
            case payloadCertificateFileName = "PayloadCertificateFileName"
            case payloadContent = "PayloadContent"
            case payloadDescription = "PayloadDescription"
            case payloadDisplayName = "PayloadDisplayName"
            case payloadIdentifier = "PayloadIdentifier"
            case payloadType = "PayloadType"
            case payloadUUID = "PayloadUUID"
            case payloadVersion = "PayloadVersion"
        }
    }

    private struct ConfigurationProfile: Encodable {
        let payloadContent: [CertificatePayload]
        let payloadDescription: String
        let payloadDisplayName: String
        let payloadIdentifier: String
        let payloadRemovalDisallowed: Bool
        let payloadType: String
        let payloadUUID: String
        let payloadVersion: Int

        enum CodingKeys: String, CodingKey {
            case payloadContent = "PayloadContent"
            case payloadDescription = "PayloadDescription"
            case payloadDisplayName = "PayloadDisplayName"
            case payloadIdentifier = "PayloadIdentifier"
            case payloadRemovalDisallowed = "PayloadRemovalDisallowed"
            case payloadType = "PayloadType"
            case payloadUUID = "PayloadUUID"
            case payloadVersion = "PayloadVersion"
        }
    }

    public static func makeMobileConfig(caCertificateDER: Data) throws -> Data {
        let certificateUUID = UUID().uuidString
        let profileUUID = UUID().uuidString

        let certificatePayload = CertificatePayload(
            payloadCertificateFileName: "sideforge-local-ca.cer",
            payloadContent: caCertificateDER,
            payloadDescription: "Trusts Sideforge's on-device certificate authority, used only for the local HTTPS connection between Sideforge and this device's own app installer. This certificate never leaves this device and isn't used for anything else.",
            payloadDisplayName: "Sideforge Local Certificate",
            payloadIdentifier: "com.sideforge.app.install.ca.\(certificateUUID)",
            payloadType: "com.apple.security.root",
            payloadUUID: certificateUUID,
            payloadVersion: 1
        )

        let profile = ConfigurationProfile(
            payloadContent: [certificatePayload],
            payloadDescription: "Lets Sideforge install signed apps on this device over a local, on-device-only HTTPS connection.",
            payloadDisplayName: "Sideforge Local Certificate",
            payloadIdentifier: "com.sideforge.app.install.\(profileUUID)",
            payloadRemovalDisallowed: false,
            payloadType: "Configuration",
            payloadUUID: profileUUID,
            payloadVersion: 1
        )

        let encoder = PropertyListEncoder()
        encoder.outputFormat = .xml
        do {
            return try encoder.encode(profile)
        } catch {
            throw Failure(userFacingMessage: "Couldn't build the trust profile.", technicalDetail: String(describing: error))
        }
    }
}
