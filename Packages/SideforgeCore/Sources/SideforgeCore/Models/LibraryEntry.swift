import Foundation
import SwiftData

/// A persisted row in the user's Application Library — spec item 27. This is deliberately the
/// only SwiftData `@Model` Sideforge defines in Phase 1: it's the one piece of Library state
/// that needs to survive relaunches from day one. Everything else (Guard reports, download
/// progress) either lives on disk as its own file (see ARCHITECTURE.md storage layout) or is
/// added to this model in a later phase, once real signing/install data exists to persist —
/// adding fields is a lot cheaper than migrating a schema nobody's used yet.
@Model
public final class LibraryEntry {
    @Attribute(.unique) public var id: String
    public var name: String
    public var bundleIdentifier: String
    public var installedVersion: String?
    public var availableVersion: String?
    public var sourceID: String?
    /// Filename within `SideforgeStorage.Directory.originals` — not an absolute path. Absolute
    /// paths broke across app reinstalls/container migrations (confirmed empirically: a real
    /// device reinstall during development left every existing entry's stored path pointing at a
    /// container that no longer existed), the same reasoning `installedGuardReportPath` already
    /// followed. Resolve via `dependencies.storage.url(for: .originals).appendingPathComponent(...)`.
    public var originalIPAPath: String?
    public var originalSHA256: String?
    /// Filename within `SideforgeStorage.Directory.signed` — see `originalIPAPath`'s doc comment.
    public var signedIPAPath: String?
    public var signedSHA256: String?
    public var signingIdentityName: String?
    public var provisioningProfileName: String?
    public var signedAt: Date?
    public var addedAt: Date
    /// Relative path (under `SideforgeStorage.Directory.reports`, via `GuardKit.GuardReportStore`)
    /// to the Guard report for whatever's currently installed — how the Security Diff feature
    /// knows what to compare a pending update's fresh scan against. `nil` for entries created
    /// before this field existed, or if saving the report failed at sign time (non-fatal: it
    /// just means no diff can be shown for this app's next update).
    public var installedGuardReportPath: String?

    public init(
        id: String,
        name: String,
        bundleIdentifier: String,
        installedVersion: String? = nil,
        availableVersion: String? = nil,
        sourceID: String? = nil,
        originalIPAPath: String? = nil,
        originalSHA256: String? = nil,
        signedIPAPath: String? = nil,
        signedSHA256: String? = nil,
        signingIdentityName: String? = nil,
        provisioningProfileName: String? = nil,
        signedAt: Date? = nil,
        addedAt: Date = .now,
        installedGuardReportPath: String? = nil
    ) {
        self.id = id
        self.name = name
        self.bundleIdentifier = bundleIdentifier
        self.installedVersion = installedVersion
        self.availableVersion = availableVersion
        self.sourceID = sourceID
        self.originalIPAPath = originalIPAPath
        self.originalSHA256 = originalSHA256
        self.signedIPAPath = signedIPAPath
        self.signedSHA256 = signedSHA256
        self.signingIdentityName = signingIdentityName
        self.provisioningProfileName = provisioningProfileName
        self.signedAt = signedAt
        self.addedAt = addedAt
        self.installedGuardReportPath = installedGuardReportPath
    }

    public var hasUpdateAvailable: Bool {
        guard let availableVersion, let installedVersion else { return false }
        return availableVersion != installedVersion
    }
}
