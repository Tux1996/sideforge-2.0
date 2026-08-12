import Foundation
import Security
import Testing

@testable import InstallKit

/// Serialized: generating several EC keys concurrently reliably trips macOS's legacy Keychain
/// under contention (OSStatus -25300) — `CertificateAuthority` itself retries transient
/// failures, but there's no reason to stack that many concurrent key generations in a test run
/// when these tests don't need to be fast, just correct.
@Suite(.serialized)
struct CertificateAuthorityTests {
    @Test func generatesVerifiableSelfSignedCAAndLeaf() throws {
        let authority = CertificateAuthority(tagPrefix: "com.sideforge.app.install.test." + UUID().uuidString)
        defer { authority.deleteExistingMaterials() }

        let materials = try authority.loadOrCreateMaterials()
        #expect(!materials.caCertificateDER.isEmpty)

        var leafCertificateRef: SecCertificate?
        let copyStatus = SecIdentityCopyCertificate(materials.leafIdentity, &leafCertificateRef)
        #expect(copyStatus == errSecSuccess)
        let leafCertificate = try #require(leafCertificateRef)
        let leafDER = try #require(SecCertificateCopyData(leafCertificate) as Data?)

        // Verified with a real, independent X.509 chain validator (openssl) rather than
        // re-parsing our own DER by hand a second time in the test — the same "trust a real
        // external tool over our own encoding of the format" pattern as Phase 2/3.
        try Self.verifyChain(caDER: materials.caCertificateDER, leafDER: leafDER)
    }

    @Test func secondCallReusesPersistedMaterialsRatherThanRegenerating() throws {
        let authority = CertificateAuthority(tagPrefix: "com.sideforge.app.install.test." + UUID().uuidString)
        defer { authority.deleteExistingMaterials() }

        let first = try authority.loadOrCreateMaterials()
        let second = try authority.loadOrCreateMaterials()

        #expect(first.caCertificateDER == second.caCertificateDER)
    }

    /// Cross-checks the hand-rolled DER against a real, independent X.509 parser — the same
    /// "verify against a real system tool" pattern as Phase 2's `/usr/bin/zip` interop test and
    /// Phase 3's `/usr/bin/codesign` fixtures.
    @Test func caCertificateParsesWithOpenSSLAndHasExpectedFields() throws {
        let tagPrefix = "com.sideforge.app.install.test." + UUID().uuidString
        let authority = CertificateAuthority(tagPrefix: tagPrefix)
        defer { authority.deleteExistingMaterials() }
        let materials = try authority.loadOrCreateMaterials()

        let derURL = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".der")
        try materials.caCertificateDER.write(to: derURL)
        defer { try? FileManager.default.removeItem(at: derURL) }

        let process = Process()
        process.executableURL = URL(filePath: "/usr/bin/openssl")
        process.arguments = ["x509", "-in", derURL.path, "-inform", "DER", "-text", "-noout"]
        let outputPipe = Pipe()
        process.standardOutput = outputPipe
        try process.run()
        process.waitUntilExit()
        let output = String(decoding: outputPipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)

        #expect(process.terminationStatus == 0)
        // The CA's subject CN is unique per instance (see CertificateAuthority's doc comment on
        // why: Keychain identity lookup needed a distinguishing subject to search by), so this
        // checks for the tag prefix's ".ca-cert" label rather than a fixed name.
        #expect(output.contains("\(tagPrefix).ca-cert"))
        #expect(output.contains("CA:TRUE"))
        #expect(output.contains("ecdsa-with-SHA256") || output.contains("id-ecPublicKey"))
    }

    /// Converts both certificates to PEM and asks `openssl verify` to validate the leaf against
    /// the CA as an explicit trust anchor (`-CAfile`, bypassing the system trust store, which
    /// deliberately does *not* trust this CA — that's the mobileconfig install's job, not
    /// something these tests exercise). A real chain validation catches anything a hand-rolled
    /// re-parse of our own DER could too easily paper over.
    private static func verifyChain(caDER: Data, leafDER: Data) throws {
        let fm = FileManager.default
        let workDir = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try fm.createDirectory(at: workDir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: workDir) }

        let caDERURL = workDir.appendingPathComponent("ca.der")
        let leafDERURL = workDir.appendingPathComponent("leaf.der")
        let caPEMURL = workDir.appendingPathComponent("ca.pem")
        let leafPEMURL = workDir.appendingPathComponent("leaf.pem")
        try caDER.write(to: caDERURL)
        try leafDER.write(to: leafDERURL)

        try Self.runOpenSSL(["x509", "-in", caDERURL.path, "-inform", "DER", "-out", caPEMURL.path, "-outform", "PEM"])
        try Self.runOpenSSL(["x509", "-in", leafDERURL.path, "-inform", "DER", "-out", leafPEMURL.path, "-outform", "PEM"])

        let (status, output) = try Self.runOpenSSLCapturingOutput(["verify", "-CAfile", caPEMURL.path, leafPEMURL.path])
        #expect(status == 0, "openssl verify failed: \(output)")
        #expect(output.contains("OK"))
    }

    @discardableResult
    private static func runOpenSSL(_ arguments: [String]) throws -> Int32 {
        let (status, _) = try runOpenSSLCapturingOutput(arguments)
        return status
    }

    private static func runOpenSSLCapturingOutput(_ arguments: [String]) throws -> (status: Int32, output: String) {
        let process = Process()
        process.executableURL = URL(filePath: "/usr/bin/openssl")
        process.arguments = arguments
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe
        try process.run()
        process.waitUntilExit()
        let output = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        return (process.terminationStatus, output)
    }
}
