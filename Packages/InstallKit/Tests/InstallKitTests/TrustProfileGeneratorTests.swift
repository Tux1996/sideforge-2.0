import Foundation
import Testing

@testable import InstallKit

struct TrustProfileGeneratorTests {
    @Test func producesWellFormedPlistWithExpectedStructure() throws {
        let caDER = Data("fake-der-bytes-for-this-test".utf8)
        let mobileConfig = try TrustProfileGenerator.makeMobileConfig(caCertificateDER: caDER)

        // Real, independent plist validation — the same "trust a real system tool" pattern used
        // throughout this project's tests.
        let fileURL = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".mobileconfig")
        try mobileConfig.write(to: fileURL)
        defer { try? FileManager.default.removeItem(at: fileURL) }

        let process = Process()
        process.executableURL = URL(filePath: "/usr/bin/plutil")
        process.arguments = ["-lint", fileURL.path]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe
        try process.run()
        process.waitUntilExit()
        #expect(process.terminationStatus == 0)

        let plist = try #require(
            try PropertyListSerialization.propertyList(from: mobileConfig, format: nil) as? [String: Any]
        )
        #expect(plist["PayloadType"] as? String == "Configuration")
        #expect(plist["PayloadRemovalDisallowed"] as? Bool == false)

        let payloadContent = try #require(plist["PayloadContent"] as? [[String: Any]])
        #expect(payloadContent.count == 1)
        #expect(payloadContent[0]["PayloadType"] as? String == "com.apple.security.root")
        #expect(payloadContent[0]["PayloadContent"] as? Data == caDER)
    }

    @Test func eachCallProducesUniquePayloadIdentifiers() throws {
        let caDER = Data("fake-der".utf8)
        let first = try TrustProfileGenerator.makeMobileConfig(caCertificateDER: caDER)
        let second = try TrustProfileGenerator.makeMobileConfig(caCertificateDER: caDER)

        let firstPlist = try #require(try PropertyListSerialization.propertyList(from: first, format: nil) as? [String: Any])
        let secondPlist = try #require(try PropertyListSerialization.propertyList(from: second, format: nil) as? [String: Any])

        #expect(firstPlist["PayloadUUID"] as? String != secondPlist["PayloadUUID"] as? String)
    }
}
