import Foundation
import Testing

@testable import InstallKit

@Suite struct RelayInstallerTests {
    private static func makePackage(fileData: Data = Data("fake ipa".utf8)) throws -> (package: SignedPackage, fileURL: URL) {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".ipa")
        try fileData.write(to: url)
        let package = SignedPackage(
            ipaURL: url,
            sha256: "abc123",
            bundleIdentifier: "com.example.app",
            version: "1.0",
            displayName: "Example"
        )
        return (package, url)
    }

    @Test func uploadsToTheExpectedEndpointWithSecretHeader() async throws {
        let (package, fileURL) = try Self.makePackage()
        defer { try? FileManager.default.removeItem(at: fileURL) }

        let responseJSON = Data(
            """
            {"fileName":"abc.ipa","manifestUrl":"https://relay.example/api/ota/abc.ipa/manifest.plist","itmsUrl":"itms-services://?action=download-manifest&url=https://relay.example/api/ota/abc.ipa/manifest.plist"}
            """.utf8
        )
        let stub = StubRelayHTTPClient(responseData: responseJSON, statusCode: 200)
        let installer = RelayInstaller(
            baseURL: URL(string: "https://relay.example")!,
            sharedSecretProvider: { "test-secret" },
            httpClient: stub
        )

        let handoff = try await installer.install(package)

        guard case .openURL(let url) = handoff else {
            Issue.record("Expected .openURL")
            return
        }
        #expect(url.absoluteString == "itms-services://?action=download-manifest&url=https://relay.example/api/ota/abc.ipa/manifest.plist")

        let request = try #require(stub.capturedRequest)
        #expect(request.url?.absoluteString == "https://relay.example/api/ota/upload-signed")
        #expect(request.httpMethod == "POST")
        #expect(request.value(forHTTPHeaderField: "X-Sideforge-Relay-Secret") == "test-secret")
        let contentType = try #require(request.value(forHTTPHeaderField: "Content-Type"))
        #expect(contentType.hasPrefix("multipart/form-data; boundary="))

        let body = try #require(stub.capturedBody)
        let bodyString = String(decoding: body, as: UTF8.self)
        #expect(bodyString.contains("name=\"file\""))
        #expect(bodyString.contains(fileURL.lastPathComponent))
        #expect(bodyString.contains("fake ipa"))
    }

    @Test func nonSuccessStatusThrows() async throws {
        let (package, fileURL) = try Self.makePackage()
        defer { try? FileManager.default.removeItem(at: fileURL) }

        let stub = StubRelayHTTPClient(responseData: Data(), statusCode: 401)
        let installer = RelayInstaller(baseURL: URL(string: "https://relay.example")!, sharedSecretProvider: { "wrong" }, httpClient: stub)

        await #expect(throws: RelayInstaller.Failure.self) {
            _ = try await installer.install(package)
        }
    }

    @Test func malformedResponseBodyThrows() async throws {
        let (package, fileURL) = try Self.makePackage()
        defer { try? FileManager.default.removeItem(at: fileURL) }

        let stub = StubRelayHTTPClient(responseData: Data("not json".utf8), statusCode: 200)
        let installer = RelayInstaller(baseURL: URL(string: "https://relay.example")!, sharedSecretProvider: { "secret" }, httpClient: stub)

        await #expect(throws: RelayInstaller.Failure.self) {
            _ = try await installer.install(package)
        }
    }

    @Test func sharedSecretProviderFailurePropagatesWithoutAttemptingUpload() async throws {
        let (package, fileURL) = try Self.makePackage()
        defer { try? FileManager.default.removeItem(at: fileURL) }

        struct NoSecretConfigured: Error {}
        let stub = StubRelayHTTPClient()
        let installer = RelayInstaller(
            baseURL: URL(string: "https://relay.example")!,
            sharedSecretProvider: { throw NoSecretConfigured() },
            httpClient: stub
        )

        await #expect(throws: NoSecretConfigured.self) {
            _ = try await installer.install(package)
        }
        #expect(stub.capturedRequest == nil)
    }
}
