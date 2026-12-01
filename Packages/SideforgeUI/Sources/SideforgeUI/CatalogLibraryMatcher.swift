import SideforgeCore

/// Whether a catalog app is already in the user's Library, and if so whether the catalog has a
/// newer version than the one they signed. Pure over its inputs so it's testable.
enum CatalogLibraryStatus: Equatable {
    case notInLibrary
    case inLibrary
    case updateAvailable(newVersion: String)
}

enum CatalogLibraryMatcher {
    /// Matches by bundle identifier when the catalog declares one, else by case-insensitive
    /// name — GitHub Releases feeds carry no bundle ID until the IPA itself is inspected.
    static func status(
        for app: CatalogApp,
        in entries: [(name: String, bundleIdentifier: String, version: String?)]
    ) -> CatalogLibraryStatus {
        let match = entries.first { entry in
            if let bundleIdentifier = app.bundleIdentifier, !bundleIdentifier.isEmpty {
                return entry.bundleIdentifier == bundleIdentifier
            }
            return entry.name.caseInsensitiveCompare(app.name) == .orderedSame
        }
        guard let match else { return .notInLibrary }
        if let catalogVersion = app.version, let installedVersion = match.version,
           VersionComparator.isNewer(catalogVersion, than: installedVersion) {
            return .updateAvailable(newVersion: catalogVersion)
        }
        return .inLibrary
    }

    static func status(for app: CatalogApp, in entries: [LibraryEntry]) -> CatalogLibraryStatus {
        status(for: app, in: entries.map { ($0.name, $0.bundleIdentifier, $0.availableVersion) })
    }
}
