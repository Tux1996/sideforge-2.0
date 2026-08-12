import Foundation

/// Trust level Sideforge assigns to a catalog source. This is orthogonal to a Guard risk
/// classification — a trusted source does not mean any individual app it lists has been
/// audited. See SECURITY.md.
public enum SourceTrust: String, Codable, Sendable, CaseIterable {
    case official
    case verifiedCommunity
    case community
    case local
    case unverified
    case blocked

    public var displayName: String {
        switch self {
        case .official: "Official"
        case .verifiedCommunity: "Verified Community"
        case .community: "Community"
        case .local: "Local"
        case .unverified: "Unverified"
        case .blocked: "Blocked"
        }
    }
}
