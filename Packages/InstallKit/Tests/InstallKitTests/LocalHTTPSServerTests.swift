import Foundation
import Security
import Testing

@testable import InstallKit

/// Trusts *only* the specific CA generated for a given test — simulating exactly what
/// installing the `.mobileconfig` trust profile accomplishes on a real device, without needing
/// an actual profile install (impossible from a macOS test process anyway).
final class TestTrustDelegate: NSObject, URLSessionDelegate, @unchecked Sendable {
    let caCertificateDER: Data

    init(caCertificateDER: Data) {
        self.caCertificateDER = caCertificateDER
    }

    func urlSession(
        _ session: URLSession,
        didReceive challenge: URLAuthenticationChallenge,
        completionHandler: @escaping (URLSession.AuthChallengeDisposition, URLCredential?) -> Void
    ) {
        guard
            let serverTrust = challenge.protectionSpace.serverTrust,
            let caCertificate = SecCertificateCreateWithData(nil, caCertificateDER as CFData)
        else {
            completionHandler(.cancelAuthenticationChallenge, nil)
            return
        }

        SecTrustSetAnchorCertificates(serverTrust, [caCertificate] as CFArray)
        SecTrustSetAnchorCertificatesOnly(serverTrust, true)

        var evalError: CFError?
        let isValid = SecTrustEvaluateWithError(serverTrust, &evalError)
        if isValid {
            completionHandler(.useCredential, URLCredential(trust: serverTrust))
        } else {
            completionHandler(.cancelAuthenticationChallenge, nil)
        }
    }
}

@Suite(.serialized)
struct LocalHTTPSServerTests {
    @Test func servesManifestAndIPAOverRealTLS() async throws {
        let authority = CertificateAuthority(tagPrefix: "com.sideforge.app.install.test." + UUID().uuidString)
        defer { authority.deleteExistingMaterials() }
        let materials = try authority.loadOrCreateMaterials()

        let manifestData = try OTAManifest.makeManifest(
            ipaURL: URL(string: "https://placeholder.invalid/x.ipa")!,
            bundleIdentifier: "com.example.test",
            bundleVersion: "1.0",
            title: "Test"
        )

        let ipaContent = Data("fake ipa bytes for this test".utf8)
        let ipaFileURL = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + "-Test.ipa")
        try ipaContent.write(to: ipaFileURL)
        defer { try? FileManager.default.removeItem(at: ipaFileURL) }

        let server = LocalHTTPSServer()
        let baseURL = try await server.start(identity: materials.leafIdentity)
        await server.setRoute("/sideforge-manifest.plist", contentType: "application/xml", data: manifestData)
        await server.setFileRoute("/" + ipaFileURL.lastPathComponent, contentType: "application/octet-stream", fileURL: ipaFileURL)
        defer { Task { await server.stop() } }

        let manifestURL = baseURL.appendingPathComponent("sideforge-manifest.plist")
        let ipaURL = baseURL.appendingPathComponent(ipaFileURL.lastPathComponent)

        let delegate = TestTrustDelegate(caCertificateDER: materials.caCertificateDER)
        let session = URLSession(configuration: .ephemeral, delegate: delegate, delegateQueue: nil)

        let (fetchedManifest, manifestResponse) = try await session.data(from: manifestURL)
        #expect((manifestResponse as? HTTPURLResponse)?.statusCode == 200)
        #expect(fetchedManifest == manifestData)

        let (fetchedIPA, ipaResponse) = try await session.data(from: ipaURL)
        #expect((ipaResponse as? HTTPURLResponse)?.statusCode == 200)
        #expect(fetchedIPA == ipaContent)
    }

    @Test func returnsNotFoundForUnknownPath() async throws {
        let authority = CertificateAuthority(tagPrefix: "com.sideforge.app.install.test." + UUID().uuidString)
        defer { authority.deleteExistingMaterials() }
        let materials = try authority.loadOrCreateMaterials()

        let server = LocalHTTPSServer()
        let baseURL = try await server.start(identity: materials.leafIdentity)
        await server.setRoute("/sideforge-manifest.plist", contentType: "application/xml", data: Data("manifest".utf8))
        defer { Task { await server.stop() } }

        let unknownURL = baseURL.appendingPathComponent("does-not-exist")
        let delegate = TestTrustDelegate(caCertificateDER: materials.caCertificateDER)
        let session = URLSession(configuration: .ephemeral, delegate: delegate, delegateQueue: nil)

        let (_, response) = try await session.data(from: unknownURL)
        #expect((response as? HTTPURLResponse)?.statusCode == 404)
    }

    @Test func connectionWithoutTrustingOurCAIsRejected() async throws {
        let authority = CertificateAuthority(tagPrefix: "com.sideforge.app.install.test." + UUID().uuidString)
        defer { authority.deleteExistingMaterials() }
        let materials = try authority.loadOrCreateMaterials()

        let server = LocalHTTPSServer()
        let baseURL = try await server.start(identity: materials.leafIdentity)
        await server.setRoute("/sideforge-manifest.plist", contentType: "application/xml", data: Data("manifest".utf8))
        defer { Task { await server.stop() } }

        let manifestURL = baseURL.appendingPathComponent("sideforge-manifest.plist")

        // Plain default-trust-evaluation session — matches every device that hasn't installed
        // Sideforge's trust profile. This must fail, proving the server doesn't just accept any
        // connection.
        let session = URLSession(configuration: .ephemeral)
        await #expect(throws: (any Error).self) {
            _ = try await session.data(from: manifestURL)
        }
    }
}
