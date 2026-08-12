import Foundation
import Security
import Testing

@testable import InstallKit

struct ManifestInstallerTests {
    @Test func installReturnsWorkingItmsServicesURLWithMatchingManifestAndIPA() async throws {
        let authority = CertificateAuthority(tagPrefix: "com.sideforge.app.install.test." + UUID().uuidString)
        defer { authority.deleteExistingMaterials() }

        let ipaContent = Data("fake signed ipa bytes for this test".utf8)
        let ipaFileURL = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + "-Apollo.ipa")
        try ipaContent.write(to: ipaFileURL)
        defer { try? FileManager.default.removeItem(at: ipaFileURL) }

        let package = SignedPackage(
            ipaURL: ipaFileURL,
            sha256: "abcd",
            bundleIdentifier: "com.example.apollo",
            version: "1.18",
            displayName: "Apollo"
        )

        let installer = ManifestInstaller(certificateAuthority: authority, server: LocalHTTPSServer())
        let handoff = try await installer.install(package)

        guard case .openURL(let itmsURL) = handoff else {
            Issue.record("expected .openURL")
            return
        }
        #expect(itmsURL.scheme == "itms-services")

        let components = try #require(URLComponents(url: itmsURL, resolvingAgainstBaseURL: false))
        let queryItems = try #require(components.queryItems)
        #expect(queryItems.first { $0.name == "action" }?.value == "download-manifest")
        let manifestURLString = try #require(queryItems.first { $0.name == "url" }?.value)
        let manifestURL = try #require(URL(string: manifestURLString))
        #expect(manifestURL.scheme == "https")

        let caCertificateDER = try await installer.currentTrustAnchor()
        let delegate = TestTrustDelegate(caCertificateDER: caCertificateDER)
        let session = URLSession(configuration: .ephemeral, delegate: delegate, delegateQueue: nil)

        let (manifestData, manifestResponse) = try await session.data(from: manifestURL)
        #expect((manifestResponse as? HTTPURLResponse)?.statusCode == 200)

        let plist = try #require(try PropertyListSerialization.propertyList(from: manifestData, format: nil) as? [String: Any])
        let items = try #require(plist["items"] as? [[String: Any]])
        let assets = try #require(items.first?["assets"] as? [[String: Any]])
        let ipaURLString = try #require(assets.first?["url"] as? String)
        let ipaURL = try #require(URL(string: ipaURLString))

        let (fetchedIPA, ipaResponse) = try await session.data(from: ipaURL)
        #expect((ipaResponse as? HTTPURLResponse)?.statusCode == 200)
        #expect(fetchedIPA == ipaContent)
    }

    /// A test process has no way to actually install the `.mobileconfig` trust profile, so this
    /// asserts the honest, expected-by-default outcome: an untrusted local CA reports as
    /// untrusted via real, default-trust-evaluation `URLSession` — proving the check isn't
    /// silently reporting "trusted" no matter what.
    @Test func checkTrustStatusReportsUntrustedForAFreshUnprofiledCA() async throws {
        let authority = CertificateAuthority(tagPrefix: "com.sideforge.app.install.test." + UUID().uuidString)
        defer { authority.deleteExistingMaterials() }

        let installer = ManifestInstaller(certificateAuthority: authority, server: LocalHTTPSServer())
        let isTrusted = await installer.checkTrustStatus()
        #expect(isTrusted == false)
    }

    /// Verifies the trust-profile URL is actually served with the exact content type Safari
    /// looks for (`application/x-apple-aspen-config`) to trigger its "Install Profile" flow —
    /// `QLPreviewController` doesn't offer that affordance for an arbitrary local file, so this
    /// content-type is the one thing standing between "just displays as text" and "actually
    /// launches profile installation." The response body must also be the real, well-formed
    /// `.mobileconfig` plist wrapping this device's CA certificate.
    @Test func trustProfileInstallURLServesCorrectlyTypedMobileConfig() async throws {
        let authority = CertificateAuthority(tagPrefix: "com.sideforge.app.install.test." + UUID().uuidString)
        defer { authority.deleteExistingMaterials() }

        let installer = ManifestInstaller(certificateAuthority: authority, server: LocalHTTPSServer())
        let profileURL = try await installer.trustProfileInstallURL()
        #expect(profileURL.scheme == "https")

        let caCertificateDER = try await installer.currentTrustAnchor()
        let delegate = TestTrustDelegate(caCertificateDER: caCertificateDER)
        let session = URLSession(configuration: .ephemeral, delegate: delegate, delegateQueue: nil)

        let (data, response) = try await session.data(from: profileURL)
        let httpResponse = try #require(response as? HTTPURLResponse)
        #expect(httpResponse.statusCode == 200)
        #expect(httpResponse.value(forHTTPHeaderField: "Content-Type") == "application/x-apple-aspen-config")

        let plist = try #require(try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any])
        #expect(plist["PayloadType"] as? String == "Configuration")
        let payloadContent = try #require(plist["PayloadContent"] as? [[String: Any]])
        #expect(payloadContent.first?["PayloadContent"] as? Data == caCertificateDER)
    }
}
