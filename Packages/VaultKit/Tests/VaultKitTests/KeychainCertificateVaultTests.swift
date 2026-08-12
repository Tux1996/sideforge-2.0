import Foundation
import SideforgeCore
import Testing

@testable import VaultKit

struct KeychainCertificateVaultTests {
    private static func makeVault() throws -> (vault: KeychainCertificateVault, storageRoot: URL) {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let storage = try SideforgeStorage(rootURL: root)
        let vault = KeychainCertificateVault(storage: storage, credentialStore: InMemoryCredentialStore())
        return (vault, root)
    }

    /// Same fixture-building approach as `ProvisioningProfileParserTests` — a real plist wrapped
    /// in non-plist filler bytes, mirroring what a `.mobileprovision`'s CMS envelope looks like
    /// to something that only reads the embedded plist.
    private static func fixtureProfileData(name: String) -> Data {
        let plist = """
        <?xml version="1.0" encoding="UTF-8"?>
        <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
        <plist version="1.0">
        <dict>
            <key>Name</key>
            <string>\(name)</string>
            <key>TeamIdentifier</key>
            <array><string>ABCDE12345</string></array>
            <key>Entitlements</key>
            <dict>
                <key>application-identifier</key>
                <string>ABCDE12345.com.example.apollo</string>
            </dict>
        </dict>
        </plist>
        """
        var data = Data([0x30, 0x82, 0x0A, 0x00])
        data.append(Data(plist.utf8))
        return data
    }

    @Test func importListAndRemoveProvisioningProfile() async throws {
        let (vault, root) = try Self.makeVault()
        defer { try? FileManager.default.removeItem(at: root) }

        let imported = try await vault.importProvisioningProfile(data: Self.fixtureProfileData(name: "Sideforge Distribution"))
        #expect(imported.name == "Sideforge Distribution")

        let listed = try await vault.provisioningProfiles()
        #expect(listed.map(\.id) == [imported.id])

        // The raw file really landed in Vault/, not just the JSON index.
        let vaultDir = root.appendingPathComponent("Vault")
        let profileFile = vaultDir.appendingPathComponent("\(imported.id).mobileprovision")
        #expect(FileManager.default.fileExists(atPath: profileFile.path))

        try await vault.removeProvisioningProfile(id: imported.id)
        let afterRemoval = try await vault.provisioningProfiles()
        #expect(afterRemoval.isEmpty)
        #expect(!FileManager.default.fileExists(atPath: profileFile.path))
    }

    @Test func multipleProfilesListedAndRemovalTargetsOnlyOne() async throws {
        let (vault, root) = try Self.makeVault()
        defer { try? FileManager.default.removeItem(at: root) }

        let first = try await vault.importProvisioningProfile(data: Self.fixtureProfileData(name: "Profile A"))
        let second = try await vault.importProvisioningProfile(data: Self.fixtureProfileData(name: "Profile B"))

        try await vault.removeProvisioningProfile(id: first.id)

        let remaining = try await vault.provisioningProfiles()
        #expect(remaining.map(\.id) == [second.id])
    }

    @Test func removingUnknownIDIsANoOp() async throws {
        let (vault, root) = try Self.makeVault()
        defer { try? FileManager.default.removeItem(at: root) }

        _ = try await vault.importProvisioningProfile(data: Self.fixtureProfileData(name: "Profile A"))
        try await vault.removeProvisioningProfile(id: "does-not-exist")

        let remaining = try await vault.provisioningProfiles()
        #expect(remaining.count == 1)
    }

    @Test func corruptIndexFileRecoversToEmptyRatherThanThrowing() async throws {
        let (vault, root) = try Self.makeVault()
        defer { try? FileManager.default.removeItem(at: root) }

        let indexURL = root.appendingPathComponent("Vault/profiles.json")
        try Data("{ this is not valid json ".utf8).write(to: indexURL)

        let listed = try await vault.provisioningProfiles()
        #expect(listed.isEmpty)
    }

    @Test func importCertificateWithMalformedP12Throws() async throws {
        let (vault, root) = try Self.makeVault()
        defer { try? FileManager.default.removeItem(at: root) }

        await #expect(throws: P12Importer.Failure.self) {
            _ = try await vault.importCertificate(
                p12Data: Data("not a real p12".utf8),
                password: "irrelevant",
                displayName: "Test Certificate"
            )
        }

        // A failed import must not leave a partial entry behind.
        let listed = try await vault.certificates()
        #expect(listed.isEmpty)
    }
}
