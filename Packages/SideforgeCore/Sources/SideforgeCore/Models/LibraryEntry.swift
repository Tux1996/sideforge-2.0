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
    public var originalIPAPath: String?
    public var originalSHA256: String?
    public var signedIPAPath: String?
    public var signedSHA256: String?
    public var signingIdentityName: String?
    public var provisioningProfileName: String?
    public var signedAt: Date?
    public var addedAt: Date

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
        addedAt: Date = .now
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
    }

    public var hasUpdateAvailable: Bool {
        guard let availableVersion, let installedVersion else { return false }
        return availableVersion != installedVersion
    }
}
