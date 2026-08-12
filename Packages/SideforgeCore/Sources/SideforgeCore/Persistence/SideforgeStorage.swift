import Foundation

/// Resolves and owns Sideforge's on-device storage root — the layout documented in
/// ARCHITECTURE.md. Every module that reads/writes files on disk (originals, signed IPAs,
/// extraction workspaces, vault metadata) goes through this rather than hand-rolling its own
/// path under Application Support.
public struct SideforgeStorage: Sendable {
    public enum Directory: String, CaseIterable, Sendable {
        case originals = "Originals"
        case signed = "Signed"
        case imports = "Imports"
        case reports = "Reports"
        case cache = "Cache"
        case temporary = "Temporary"
        case vault = "Vault"
        case rules = "Rules"
    }

    public let rootURL: URL

    public init(rootURL: URL) throws {
        self.rootURL = rootURL
        for directory in Directory.allCases {
            try FileManager.default.createDirectory(at: url(for: directory), withIntermediateDirectories: true)
        }
    }

    /// The real, on-device storage root: `Application Support/Sideforge/`.
    public static func standard() throws -> SideforgeStorage {
        let appSupport = try FileManager.default.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )
        return try SideforgeStorage(rootURL: appSupport.appendingPathComponent("Sideforge", isDirectory: true))
    }

    public func url(for directory: Directory) -> URL {
        rootURL.appendingPathComponent(directory.rawValue, isDirectory: true)
    }

    /// A fresh, empty subdirectory under `Temporary/` for one extraction workspace. Callers are
    /// responsible for removing it when done — a caller mid-pipeline may need it to survive
    /// across several steps, so nothing here cleans up automatically.
    public func makeTemporaryWorkspace() throws -> URL {
        let workspace = url(for: .temporary).appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: workspace, withIntermediateDirectories: true)
        return workspace
    }
}
