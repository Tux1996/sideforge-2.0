import Foundation
import Testing

@testable import SideforgeCore

struct ZIPReaderWriterRoundTripTests {
    @Test func writeThenReadPreservesFilesAndExecutableBit() throws {
        let fm = FileManager.default
        let sourceDir = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try fm.createDirectory(at: sourceDir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: sourceDir) }

        try fm.createDirectory(at: sourceDir.appendingPathComponent("Payload/Test.app"), withIntermediateDirectories: true)
        let infoPlistURL = sourceDir.appendingPathComponent("Payload/Test.app/Info.plist")
        try Data("<plist/>".utf8).write(to: infoPlistURL)

        let executableURL = sourceDir.appendingPathComponent("Payload/Test.app/Test")
        try Data(repeating: 0xCA, count: 4096).write(to: executableURL) // compressible-ish content
        try fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: executableURL.path)

        let zipURL = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".zip")
        defer { try? fm.removeItem(at: zipURL) }
        try ZIPWriter.write(directory: sourceDir, to: zipURL)

        let entries = try ZIPReader.listEntries(at: zipURL)
        let paths = Set(entries.map(\.path))
        #expect(paths.contains("Payload/Test.app/Info.plist"))
        #expect(paths.contains("Payload/Test.app/Test"))

        let executableEntry = try #require(entries.first { $0.path == "Payload/Test.app/Test" })
        #expect(executableEntry.isExecutable)

        let extractDir = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? fm.removeItem(at: extractDir) }
        try ZIPReader.extract(at: zipURL, to: extractDir)

        let extractedExecutable = extractDir.appendingPathComponent("Payload/Test.app/Test")
        let extractedData = try Data(contentsOf: extractedExecutable)
        #expect(extractedData == Data(repeating: 0xCA, count: 4096))

        let permissions = try fm.attributesOfItem(atPath: extractedExecutable.path)[.posixPermissions] as? Int
        #expect((permissions ?? 0) & 0o111 != 0)

        let extractedPlist = try Data(contentsOf: extractDir.appendingPathComponent("Payload/Test.app/Info.plist"))
        #expect(extractedPlist == Data("<plist/>".utf8))
    }

    @Test func incompressibleAndEmptyFilesRoundTrip() throws {
        let fm = FileManager.default
        let sourceDir = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try fm.createDirectory(at: sourceDir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: sourceDir) }

        try Data().write(to: sourceDir.appendingPathComponent("empty.txt"))
        let randomBytes = Data((0..<2048).map { _ in UInt8.random(in: 0...255) })
        try randomBytes.write(to: sourceDir.appendingPathComponent("random.bin"))

        let zipURL = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".zip")
        defer { try? fm.removeItem(at: zipURL) }
        try ZIPWriter.write(directory: sourceDir, to: zipURL)

        let extractDir = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? fm.removeItem(at: extractDir) }
        try ZIPReader.extract(at: zipURL, to: extractDir)

        #expect(try Data(contentsOf: extractDir.appendingPathComponent("empty.txt")).isEmpty)
        #expect(try Data(contentsOf: extractDir.appendingPathComponent("random.bin")) == randomBytes)
    }

    /// Validates our reader/writer against a real, independent ZIP implementation rather than
    /// only round-tripping against itself (which could pass even if both sides shared the same
    /// framing bug). `/usr/bin/zip` ships on every macOS test runner.
    @Test func readsArchiveProducedBySystemZipTool() throws {
        let fm = FileManager.default
        let sourceDir = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try fm.createDirectory(at: sourceDir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: sourceDir) }

        let content = String(repeating: "Sideforge ", count: 500)
        try Data(content.utf8).write(to: sourceDir.appendingPathComponent("readme.txt"))

        let zipURL = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".zip")
        defer { try? fm.removeItem(at: zipURL) }

        let process = Process()
        process.executableURL = URL(filePath: "/usr/bin/zip")
        process.arguments = ["-r", "-q", zipURL.path, "."]
        process.currentDirectoryURL = sourceDir
        try process.run()
        process.waitUntilExit()
        try #require(process.terminationStatus == 0)

        let extractDir = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? fm.removeItem(at: extractDir) }
        try ZIPReader.extract(at: zipURL, to: extractDir)

        let extracted = try String(decoding: Data(contentsOf: extractDir.appendingPathComponent("readme.txt")), as: UTF8.self)
        #expect(extracted == content)
    }
}

struct ZIPSecurityTests {
    /// Hand-builds a minimal single-entry stored (uncompressed) ZIP with an arbitrary entry
    /// name — `ZIPWriter`'s public API can't produce a malicious path itself, so this mirrors
    /// its byte layout directly to exercise `ZIPReader`'s defenses.
    private static func buildMaliciousZip(entryName: String, content: Data, declaredUncompressedSize: UInt32? = nil) -> Data {
        var bytes = Data()
        let crc = CRC32.checksum(content)
        let nameData = Data(entryName.utf8)
        let uncompressedSize = declaredUncompressedSize ?? UInt32(content.count)

        let localHeaderOffset = bytes.count
        bytes += UInt32(0x0403_4B50).littleEndianBytes
        bytes += UInt16(20).littleEndianBytes
        bytes += UInt16(0).littleEndianBytes
        bytes += UInt16(0).littleEndianBytes // method: store
        bytes += UInt16(0).littleEndianBytes
        bytes += UInt16(0).littleEndianBytes
        bytes += crc.littleEndianBytes
        bytes += UInt32(content.count).littleEndianBytes
        bytes += uncompressedSize.littleEndianBytes
        bytes += UInt16(nameData.count).littleEndianBytes
        bytes += UInt16(0).littleEndianBytes
        bytes += nameData
        bytes += content

        let centralDirectoryStart = bytes.count
        bytes += UInt32(0x0201_4B50).littleEndianBytes
        bytes += UInt16(20).littleEndianBytes
        bytes += UInt16(20).littleEndianBytes
        bytes += UInt16(0).littleEndianBytes
        bytes += UInt16(0).littleEndianBytes // method: store
        bytes += UInt16(0).littleEndianBytes
        bytes += UInt16(0).littleEndianBytes
        bytes += crc.littleEndianBytes
        bytes += UInt32(content.count).littleEndianBytes
        bytes += uncompressedSize.littleEndianBytes
        bytes += UInt16(nameData.count).littleEndianBytes
        bytes += UInt16(0).littleEndianBytes
        bytes += UInt16(0).littleEndianBytes
        bytes += UInt16(0).littleEndianBytes
        bytes += UInt16(0).littleEndianBytes
        bytes += UInt32(0).littleEndianBytes
        bytes += UInt32(localHeaderOffset).littleEndianBytes
        bytes += nameData
        let centralDirectorySize = bytes.count - centralDirectoryStart

        bytes += UInt32(0x0605_4B50).littleEndianBytes
        bytes += UInt16(0).littleEndianBytes
        bytes += UInt16(0).littleEndianBytes
        bytes += UInt16(1).littleEndianBytes
        bytes += UInt16(1).littleEndianBytes
        bytes += UInt32(centralDirectorySize).littleEndianBytes
        bytes += UInt32(centralDirectoryStart).littleEndianBytes
        bytes += UInt16(0).littleEndianBytes

        return bytes
    }

    @Test func rejectsParentDirectoryTraversal() throws {
        let data = Self.buildMaliciousZip(entryName: "../evil.txt", content: Data("gotcha".utf8))
        let zipURL = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".zip")
        try data.write(to: zipURL)
        defer { try? FileManager.default.removeItem(at: zipURL) }

        let destination = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: destination) }

        #expect(throws: ZIPError.self) {
            try ZIPReader.extract(at: zipURL, to: destination)
        }
    }

    @Test func rejectsAbsolutePathEntry() throws {
        let data = Self.buildMaliciousZip(entryName: "/etc/evil.txt", content: Data("gotcha".utf8))
        let zipURL = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".zip")
        try data.write(to: zipURL)
        defer { try? FileManager.default.removeItem(at: zipURL) }

        let destination = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: destination) }

        #expect(throws: ZIPError.self) {
            try ZIPReader.extract(at: zipURL, to: destination)
        }
    }

    @Test func rejectsDeclaredSizeExceedingSingleEntryLimit() throws {
        let content = Data("small".utf8)
        // Declares a ~4 GB uncompressed size while actually containing 5 bytes — the limit
        // check must reject this from the declared size alone, before ever attempting to
        // allocate a buffer or decompress.
        let data = Self.buildMaliciousZip(entryName: "bomb.txt", content: content, declaredUncompressedSize: 4_000_000_000)
        let zipURL = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".zip")
        try data.write(to: zipURL)
        defer { try? FileManager.default.removeItem(at: zipURL) }

        let destination = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: destination) }

        let limits = ZIPExtractionLimits(
            maxEntryCount: 100,
            maxTotalUncompressedBytes: 1_000_000,
            maxSingleEntryUncompressedBytes: 1_000_000
        )

        #expect(throws: ZIPError.self) {
            try ZIPReader.extract(at: zipURL, to: destination, limits: limits)
        }
    }

    @Test func rejectsCorruptedContentViaCRCMismatch() throws {
        var data = Self.buildMaliciousZip(entryName: "file.txt", content: Data("original".utf8))
        // Flip a byte inside the stored file content (right after the 30-byte local header +
        // 8-byte filename) so the CRC recorded in both headers no longer matches.
        let corruptionIndex = 30 + 8
        data[data.startIndex + corruptionIndex] ^= 0xFF

        let zipURL = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".zip")
        try data.write(to: zipURL)
        defer { try? FileManager.default.removeItem(at: zipURL) }

        let destination = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: destination) }

        #expect(throws: ZIPError.self) {
            try ZIPReader.extract(at: zipURL, to: destination)
        }
    }
}
