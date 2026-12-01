import Foundation
import SideforgeCore

/// Well-known, actively maintained sources offered one tap away from Discover's empty state, so a
/// new user isn't staring at a blank screen with no idea what to paste. Fixed ids mean tapping
/// "Add Recommended Sources" twice replaces rather than duplicates. They start `.unverified` like
/// any other source — Sideforge has no way to vouch for a feed it hasn't verified a signature on.
enum RecommendedSources {
    static let all: [CatalogSource] = [
        CatalogSource(
            id: "recommended.sidestore-apps",
            name: "SideStore Apps",
            kind: .altSource,
            feedURL: URL(string: "https://apps.sidestore.io/"),
            trust: .unverified
        ),
        CatalogSource(
            id: "recommended.sidestore-community",
            name: "SideStore Community",
            kind: .altSource,
            feedURL: URL(string: "https://community-apps.sidestore.io/sidecommunity.json"),
            trust: .unverified
        ),
        CatalogSource(
            id: "recommended.sidestore",
            name: "SideStore",
            kind: .gitHubReleases,
            feedURL: URL(string: "https://github.com/SideStore/SideStore"),
            trust: .unverified
        ),
    ]
}
