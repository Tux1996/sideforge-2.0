import Foundation
import Testing

@testable import InstallKit

struct OTAManifestTests {
    @Test func producesWellFormedManifestWithExpectedFields() throws {
        let ipaURL = URL(string: "https://127.0.0.1:8443/apollo-signed.ipa")!
        let manifestData = try OTAManifest.makeManifest(
            ipaURL: ipaURL,
            bundleIdentifier: "com.example.apollo",
            bundleVersion: "1.18",
            title: "Apollo"
        )

        let fileURL = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".plist")
        try manifestData.write(to: fileURL)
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

        let plist = try #require(try PropertyListSerialization.propertyList(from: manifestData, format: nil) as? [String: Any])
        let items = try #require(plist["items"] as? [[String: Any]])
        #expect(items.count == 1)

        let assets = try #require(items[0]["assets"] as? [[String: Any]])
        #expect(assets[0]["kind"] as? String == "software-package")
        #expect(assets[0]["url"] as? String == ipaURL.absoluteString)

        let metadata = try #require(items[0]["metadata"] as? [String: Any])
        #expect(metadata["bundle-identifier"] as? String == "com.example.apollo")
        #expect(metadata["bundle-version"] as? String == "1.18")
        #expect(metadata["kind"] as? String == "software")
        #expect(metadata["title"] as? String == "Apollo")
    }
}
