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

    /// The public repositories listed at appdb.to/repos (read from appdb's own public API, each
    /// feed's real URL — not appdb's cached copy — and each checked to load as an AltStore source).
    /// Offered as an explicit opt-in on the Sources screen rather than with the starter set: it
    /// includes three aggregators with hundreds to thousands of apps (Build Store alone is a
    /// ~15 MB feed) and feeds Sideforge can't vouch for. Everything still goes through Guard.
    static let appdbWarning = "These are the public repositories listed at appdb.to/repos. Some are very large (thousands of apps, one feed is ~15 MB), so Discover will load slower, and Sideforge can't vouch for them — they're added as Unverified and every app still gets a Guard scan. You can delete any of them with a swipe in Settings → Sources."

    static let appdbPublic: [CatalogSource] = [
        CatalogSource(id: "appdb.28684", name: "Fouad's Source", kind: .altSource, feedURL: URL(string: "https://source.fouadraheb.com/"), trust: .unverified),
        CatalogSource(id: "appdb.26415", name: "iKG Workspace", kind: .altSource, feedURL: URL(string: "https://repo.ikghd.me/repo.json"), trust: .unverified),
        CatalogSource(id: "appdb.28392", name: "RyukSign Source", kind: .altSource, feedURL: URL(string: "https://source.ryuksign.com/"), trust: .unverified),
        CatalogSource(id: "appdb.27862", name: "Build Store", kind: .altSource, feedURL: URL(string: "https://raw.githubusercontent.com/drphe/KhoIPA/refs/heads/main/upload/repo.buildstore.json"), trust: .unverified),
        CatalogSource(id: "appdb.27792", name: "IPAOMTK Apps", kind: .altSource, feedURL: URL(string: "https://raw.githubusercontent.com/drphe/KhoIPA/main/upload/ipaomtk.json"), trust: .unverified),
        CatalogSource(id: "appdb.27553", name: "AltStore", kind: .altSource, feedURL: URL(string: "https://cdn.altstore.io/file/altstore/apps.json"), trust: .unverified),
        CatalogSource(id: "appdb.27402", name: "Apollo-Reborn", kind: .altSource, feedURL: URL(string: "https://raw.githubusercontent.com/Apollo-Reborn/Apollo-Reborn/main/apps.json"), trust: .unverified),
        CatalogSource(id: "appdb.27401", name: "Apollo-Reborn - GLASS", kind: .altSource, feedURL: URL(string: "https://raw.githubusercontent.com/Apollo-Reborn/Apollo-Reborn/main/apps_glass.json"), trust: .unverified),
        CatalogSource(id: "appdb.27400", name: "Apollo-Reborn - No Extensions + GLASS", kind: .altSource, feedURL: URL(string: "https://raw.githubusercontent.com/Apollo-Reborn/Apollo-Reborn/main/apps_noext_glass.json"), trust: .unverified),
        CatalogSource(id: "appdb.22631", name: "Mangayomi", kind: .altSource, feedURL: URL(string: "https://raw.githubusercontent.com/kodjodevf/mangayomi/refs/heads/main/repo/source.json"), trust: .unverified),
        CatalogSource(id: "appdb.25158", name: "driftywinds' Nyx AltStore Repo", kind: .altSource, feedURL: URL(string: "https://raw.githubusercontent.com/driftywinds/driftywinds.github.io/master/AltStore/nyx.json"), trust: .unverified),
        CatalogSource(id: "appdb.22858", name: "Dan's Workshop", kind: .altSource, feedURL: URL(string: "https://github.com/dvntm0/AltStore/raw/refs/heads/main/feather.json"), trust: .unverified),
        CatalogSource(id: "appdb.17640", name: "Starfiles Repo", kind: .altSource, feedURL: URL(string: "https://www.dropbox.com/scl/fi/4h7db494yx13deqz8cwy9/repo.starfiles.co.2024-8.json?rlkey=miom0pqq0cj6g542uqfjbw1eg&st=5h2fnnfv&raw=1"), trust: .unverified),
        CatalogSource(id: "appdb.22412", name: "YouTubeRebornPlus Source", kind: .altSource, feedURL: URL(string: "https://raw.githubusercontent.com/arichornlover/arichornlover.github.io/main/apps2.json"), trust: .unverified),
        CatalogSource(id: "appdb.22397", name: "Big Zeno repo", kind: .altSource, feedURL: URL(string: "https://pastebin.com/raw/1FdaZTa2"), trust: .unverified),
        CatalogSource(id: "appdb.22402", name: "Celestial iOS Repo", kind: .altSource, feedURL: URL(string: "https://raw.githubusercontent.com/RealBlackAstronaut/CelestialRepo/main/CelestialRepo.json"), trust: .unverified),
        CatalogSource(id: "appdb.18929", name: "Riftys Repo", kind: .altSource, feedURL: URL(string: "https://raw.githubusercontent.com/notrifty1/riftysrepo/refs/heads/main/reposource.json"), trust: .unverified),
        CatalogSource(id: "appdb.370", name: "Burrito's AltStore", kind: .altSource, feedURL: URL(string: "https://website.burrito.software/altstore/channels/burritosource.json"), trust: .unverified),
    ]
}
