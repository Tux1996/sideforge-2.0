import Foundation
import Testing

@testable import InstallKit

struct UnimplementedInstallerTests {
    @Test func installAlwaysThrowsWithUserFacingMessage() async {
        let installer = UnimplementedInstaller()
        let package = SignedPackage(
            ipaURL: URL(filePath: "/tmp/apollo-signed.ipa"),
            sha256: "abcd",
            bundleIdentifier: "com.example.apollo",
            version: "1.18",
            displayName: "Apollo"
        )

        await #expect(throws: UnimplementedInstaller.Failure.self) {
            try await installer.install(package)
        }
    }

    @Test func identifierAndDisplayNameAreStable() {
        let installer = UnimplementedInstaller()
        #expect(installer.identifier == "com.sideforge.installer.unimplemented")
        #expect(!installer.displayName.isEmpty)
    }
}
