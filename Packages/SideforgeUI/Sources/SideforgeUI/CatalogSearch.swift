import Foundation
import SideforgeCore

/// Discover's search. With a few large feeds added there are thousands of apps, so each app's
/// searchable text is folded once up front rather than on every keystroke, and matches are ranked
/// so the app you typed the name of isn't buried under every app that merely mentions it.
///
/// Every word typed must match somewhere (name, developer, source or bundle identifier), ignoring
/// case and accents — "tube reborn" finds "YouTube Reborn". Pure, so it's testable.
struct CatalogSearchIndex {
    private struct Entry {
        let app: CatalogApp
        let name: String
        let everything: String
    }

    private let entries: [Entry]

    init(apps: [CatalogApp] = []) {
        entries = apps.map { app in
            let name = Self.fold(app.name)
            let rest = [app.developerName, app.source.name, app.bundleIdentifier].compactMap { $0 }.map(Self.fold)
            // Newline-separated so a word can't match across two fields.
            return Entry(app: app, name: name, everything: ([name] + rest).joined(separator: "\n"))
        }
    }

    /// Matches for `query`, best first: exact name, then names starting with it, then names
    /// containing every word, then matches elsewhere. Order within a rank follows the catalog's.
    func results(for query: String) -> [CatalogApp] {
        let folded = Self.fold(query).trimmingCharacters(in: .whitespacesAndNewlines)
        let words = folded.split(whereSeparator: \.isWhitespace).map(String.init)
        guard !words.isEmpty else { return entries.map(\.app) }

        var ranked: [[CatalogApp]] = [[], [], [], []]
        for entry in entries where words.allSatisfy(entry.everything.contains) {
            let rank: Int
            if entry.name == folded {
                rank = 0
            } else if entry.name.hasPrefix(folded) {
                rank = 1
            } else if words.allSatisfy(entry.name.contains) {
                rank = 2
            } else {
                rank = 3
            }
            ranked[rank].append(entry.app)
        }
        return ranked.flatMap { $0 }
    }

    private static func fold(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil)
    }
}
