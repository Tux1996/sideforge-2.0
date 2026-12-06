import Foundation
import CatalogKit
import SideforgeCore
import SwiftUI

/// Well-known sources offered one tap away from Discover's empty state and the Add menus, so a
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
        // Feeds published by the apps' own developers: each is either on AltStore's Trusted
        // Sources page, hosted on the project's own site or repository, or linked from there.
        // Each loaded and its download links answered when added (December 2026).
        developerSource("dolphinios", "DolphiniOS", "https://altstore.oatmealdome.me"),
        developerSource("utm", "UTM", "https://alt.getutm.app"),
        developerSource("provenance", "Provenance", "https://provenance-emu.com/apps.json"),
        developerSource("amethyst", "Amethyst / PojavLauncher", "https://alt.crystall1ne.dev"),
        developerSource("ish", "iSH", "https://ish.app/altstore.json"),
        developerSource("aidoku", "Aidoku", "https://raw.githubusercontent.com/Aidoku/Aidoku/altstore/apps.json"),
        developerSource("feather", "Feather", "https://raw.githubusercontent.com/khcrysalis/Feather/main/app-repo.json"),
        developerSource("stikdebug", "StikDebug", "https://stikdebug.xyz/index.json"),
        developerSource("qbitcontrol", "qBitControl", "https://raw.githubusercontent.com/Michael-128/qBitControl-releases/main/source-classic.json"),
    ]

    private static func developerSource(_ id: String, _ name: String, _ feed: String) -> CatalogSource {
        CatalogSource(id: "recommended.\(id)", name: name, kind: .altSource, feedURL: URL(string: feed), trust: .unverified)
    }

    /// Public repositories listed at appdb.to/repos (read from appdb's own public API, each
    /// feed's real URL — not appdb's cached copy). Offered as an explicit opt-in on the Sources
    /// screen rather than with the starter set: it includes an aggregator with thousands of apps
    /// and feeds Sideforge can't vouch for. Everything still goes through Guard.
    ///
    /// Deliberately left out, as checked in December 2026: Mangayomi (feed returns 404),
    /// Starfiles (every link is on a domain that no longer resolves), Build Store (no entry has a
    /// download link) and Celestial (every link failed). Several of the rest have some dead links.
    static let appdbWarning = "These are public repositories listed at appdb.to/repos. One is very large (thousands of apps), so Discover will load slower, and some download links no longer work. Sideforge can't vouch for these sources — they're added as Unverified and every app still gets a Guard scan. You can delete any of them with a swipe in Settings → Sources."

    static let appdbPublic: [CatalogSource] = [
        CatalogSource(id: "appdb.28684", name: "Fouad's Source", kind: .altSource, feedURL: URL(string: "https://source.fouadraheb.com/"), trust: .unverified),
        CatalogSource(id: "appdb.26415", name: "iKG Workspace", kind: .altSource, feedURL: URL(string: "https://repo.ikghd.me/repo.json"), trust: .unverified),
        CatalogSource(id: "appdb.28392", name: "RyukSign Source", kind: .altSource, feedURL: URL(string: "https://source.ryuksign.com/"), trust: .unverified),
        CatalogSource(id: "appdb.27792", name: "IPAOMTK Apps", kind: .altSource, feedURL: URL(string: "https://raw.githubusercontent.com/drphe/KhoIPA/main/upload/ipaomtk.json"), trust: .unverified),
        CatalogSource(id: "appdb.27553", name: "AltStore", kind: .altSource, feedURL: URL(string: "https://cdn.altstore.io/file/altstore/apps.json"), trust: .unverified),
        CatalogSource(id: "appdb.27402", name: "Apollo-Reborn", kind: .altSource, feedURL: URL(string: "https://raw.githubusercontent.com/Apollo-Reborn/Apollo-Reborn/main/apps.json"), trust: .unverified),
        CatalogSource(id: "appdb.27401", name: "Apollo-Reborn - GLASS", kind: .altSource, feedURL: URL(string: "https://raw.githubusercontent.com/Apollo-Reborn/Apollo-Reborn/main/apps_glass.json"), trust: .unverified),
        CatalogSource(id: "appdb.27400", name: "Apollo-Reborn - No Extensions + GLASS", kind: .altSource, feedURL: URL(string: "https://raw.githubusercontent.com/Apollo-Reborn/Apollo-Reborn/main/apps_noext_glass.json"), trust: .unverified),
        CatalogSource(id: "appdb.25158", name: "driftywinds' Nyx AltStore Repo", kind: .altSource, feedURL: URL(string: "https://raw.githubusercontent.com/driftywinds/driftywinds.github.io/master/AltStore/nyx.json"), trust: .unverified),
        CatalogSource(id: "appdb.22858", name: "Dan's Workshop", kind: .altSource, feedURL: URL(string: "https://github.com/dvntm0/AltStore/raw/refs/heads/main/feather.json"), trust: .unverified),
        CatalogSource(id: "appdb.22412", name: "YouTubeRebornPlus Source", kind: .altSource, feedURL: URL(string: "https://raw.githubusercontent.com/arichornlover/arichornlover.github.io/main/apps2.json"), trust: .unverified),
        CatalogSource(id: "appdb.22397", name: "Big Zeno repo", kind: .altSource, feedURL: URL(string: "https://pastebin.com/raw/1FdaZTa2"), trust: .unverified),
        CatalogSource(id: "appdb.18929", name: "Riftys Repo", kind: .altSource, feedURL: URL(string: "https://raw.githubusercontent.com/notrifty1/riftysrepo/refs/heads/main/reposource.json"), trust: .unverified),
        CatalogSource(id: "appdb.370", name: "Burrito's AltStore", kind: .altSource, feedURL: URL(string: "https://website.burrito.software/altstore/channels/burritosource.json"), trust: .unverified),
    ]

    /// Adds whichever of `sources` the user doesn't have yet and returns how many that was.
    /// Ones already present are left alone — re-adding would move them to the end of the list
    /// and reset anything the user changed — so tapping an Add button twice is harmless.
    static func add(_ sources: [CatalogSource], to repository: any SourceRepository) async -> Int {
        let existing = Set(((try? await repository.sources()) ?? []).map(\.id))
        var added = 0
        for source in sources where !existing.contains(source.id) {
            if (try? await repository.addSource(source)) != nil { added += 1 }
        }
        return added
    }

    /// What to tell the user after `add` — without it, adding sources that were already there, or
    /// whose apps are still loading far down a long list, looks like the button did nothing.
    static func notice(added: Int, of total: Int) -> String {
        if added == 0 { return "You already have all \(total) of these sources." }
        let already = total - added
        let sources = added == 1 ? "1 source" : "\(added) sources"
        return "Added \(sources)\(already > 0 ? " (\(already) already there)" : ""). Their apps appear in Discover as they load — search by name to find them."
    }
}

/// A banner pinned to the top of a screen after sources are added, so it's seen wherever the
/// list is scrolled to. Dismisses itself after a few seconds.
struct SourceAddBanner: View {
    @Binding var message: String?

    var body: some View {
        if let text = message {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                Text(text).font(.footnote)
                Spacer(minLength: 0)
                Button("Dismiss", systemImage: "xmark") { message = nil }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
            }
            .padding(12)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .padding(.horizontal)
            .padding(.top, 4)
            .transition(.move(edge: .top).combined(with: .opacity))
            .task(id: text) {
                try? await Task.sleep(for: .seconds(8))
                withAnimation { if message == text { message = nil } }
            }
        }
    }
}
