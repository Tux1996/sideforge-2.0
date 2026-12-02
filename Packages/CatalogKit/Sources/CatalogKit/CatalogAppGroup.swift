import Foundation
import SideforgeCore

/// One app as Discover lists it: every build a single source offers of it, newest first.
///
/// Some large feeds list dozens of versions of the same app as separate entries. Builds are
/// grouped only when the source, bundle identifier *and* name all match, so a modified build
/// published under its own name ("YouTubeEnhanced") stays a separate app, as does the same app
/// offered by a different source. Nothing is dropped — older builds stay reachable via `versions`.
public struct CatalogAppGroup: Identifiable, Hashable, Sendable {
    /// Newest first; never empty.
    public let versions: [CatalogApp]

    public var latest: CatalogApp { versions[0] }
    public var id: String { latest.id }
    public var olderCount: Int { versions.count - 1 }

    /// Groups `apps`, ordered by where each group first appears in the input.
    public static func grouping(_ apps: [CatalogApp]) -> [CatalogAppGroup] {
        var members: [[CatalogApp]] = []
        var positions: [String: Int] = [:]
        for app in apps {
            if let key = key(for: app), let position = positions[key] {
                members[position].append(app)
            } else {
                if let key = key(for: app) { positions[key] = members.count }
                members.append([app])
            }
        }
        return members.map { CatalogAppGroup(versions: newestFirst($0)) }
    }

    /// `nil` for an entry with no bundle identifier: a shared name alone doesn't prove two
    /// entries are the same app.
    private static func key(for app: CatalogApp) -> String? {
        guard let bundleIdentifier = app.bundleIdentifier, !bundleIdentifier.isEmpty else { return nil }
        let name = app.name
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil)
        return [app.source.id, bundleIdentifier.lowercased(), name].joined(separator: "\u{1F}")
    }

    /// Entries without a version sort last; equal versions keep the feed's order.
    private static func newestFirst(_ apps: [CatalogApp]) -> [CatalogApp] {
        guard apps.count > 1 else { return apps }
        return apps.enumerated().sorted { lhs, rhs in
            switch (lhs.element.version, rhs.element.version) {
            case let (left?, right?):
                let result = VersionComparator.compare(left, right)
                if result != .orderedSame { return result == .orderedDescending }
            case (.some, nil):
                return true
            case (nil, .some):
                return false
            case (nil, nil):
                break
            }
            return lhs.offset < rhs.offset
        }
        .map(\.element)
    }
}
