import Foundation

/// Best-effort classification of a certificate/profile pairing, inferred from provisioning
/// profile fields — Apple doesn't hand this to you as a single flag. See
/// `ProvisioningProfileParser` for how each case is derived.
public enum ProvisioningType: String, Codable, Sendable {
    case development
    case adHoc
    case appStore
    case enterprise
    case unknown

    public var displayName: String {
        switch self {
        case .development: "Development"
        case .adHoc: "Ad Hoc"
        case .appStore: "App Store / Distribution"
        case .enterprise: "Enterprise"
        case .unknown: "Unknown"
        }
    }
}
