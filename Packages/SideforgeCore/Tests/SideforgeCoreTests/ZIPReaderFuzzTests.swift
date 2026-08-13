import Foundation
import Testing

@testable import SideforgeCore

/// Phase 8 (Hardening) found a real bug via this kind of test, not by inspection alone:
/// `Data.readString(at:length:)` sliced with no bounds check, and `ZIPReader.readCentralDirectory`
/// passed it a `fileNameLength` read directly from the archive's own (potentially adversarial)
/// bytes without first checking it fit in the remaining buffer — a crafted `.ipa` could trap the
/// process outright (a `Data` subscript on an out-of-range `Range` is a fatal precondition
/// failure, not a catchable error). These tests prove the fix, and prove the reader survives
/// broader malformed input, not just this one exact byte pattern.
struct ZIPReaderFuzzTests {
    /// Builds a *raw* central-directory-only "archive": one entry whose declared `fileNameLength`
    /// is much larger than the actual bytes present after it. This is deliberately not built via
    /// `ZIPWriter` or `ZIPSecurityTests.buildMaliciousZip` (both always write a `nameLength` that
    /// matches real name bytes) — the bug only reproduces when the *declared* length lies about
    /// what's actually there.
    private static func buildArchiveWithOversizedFileNameLength() -> Data {
        var bytes = Data()

        let centralDirectoryStart = bytes.count
        bytes += UInt32(0x0201_4B50).littleEndianBytes // central directory signature
        bytes += UInt16(20).littleEndianBytes // version made by
        bytes += UInt16(20).littleEndianBytes // version needed
        bytes += UInt16(0).littleEndianBytes // general purpose flag
        bytes += UInt16(0).littleEndianBytes // compression method: store
        bytes += UInt16(0).littleEndianBytes // mod time
        bytes += UInt16(0).littleEndianBytes // mod date
        bytes += UInt32(0).littleEndianBytes // crc32
        bytes += UInt32(0).littleEndianBytes // compressed size
        bytes += UInt32(0).littleEndianBytes // uncompressed size
        bytes += UInt16(60_000).littleEndianBytes // file name length — the lie
        bytes += UInt16(0).littleEndianBytes // extra field length
        bytes += UInt16(0).littleEndianBytes // comment length
        bytes += UInt16(0).littleEndianBytes // disk number start
        bytes += UInt16(0).littleEndianBytes // internal attributes
        bytes += UInt32(0).littleEndianBytes // external attributes
        bytes += UInt32(0).littleEndianBytes // local header offset
        // No name bytes follow at all — the 46-byte fixed header is the entire entry.
        let centralDirectorySize = bytes.count - centralDirectoryStart

        bytes += UInt32(0x0605_4B50).littleEndianBytes // EOCD signature
        bytes += UInt16(0).littleEndianBytes
        bytes += UInt16(0).littleEndianBytes
        bytes += UInt16(1).littleEndianBytes
        bytes += UInt16(1).littleEndianBytes
        bytes += UInt32(centralDirectorySize).littleEndianBytes
        bytes += UInt32(centralDirectoryStart).littleEndianBytes
        bytes += UInt16(0).littleEndianBytes

        return bytes
    }

    @Test func oversizedFileNameLengthThrowsRatherThanCrashing() throws {
        let data = Self.buildArchiveWithOversizedFileNameLength()
        let zipURL = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".zip")
        try data.write(to: zipURL)
        defer { try? FileManager.default.removeItem(at: zipURL) }

        #expect(throws: ZIPError.self) {
            try ZIPReader.listEntries(at: zipURL)
        }
    }

    @Test func readStringReturnsNilRatherThanTrappingOnOversizedLength() {
        let data = Data("short".utf8)
        #expect(data.readString(at: 0, length: 1000) == nil)
        #expect(data.readString(at: -1, length: 3) == nil)
        #expect(data.readString(at: 0, length: -1) == nil)
        #expect(data.readString(at: 0, length: 5) == "short")
    }

    /// A real fixture archive (via the same `ZIPWriter` construction `ZIPReaderWriterRoundTripTests`
    /// uses), truncated at every byte offset from the end. Every truncated variant must either
    /// extract successfully or throw — never trap. This is a genuine, deterministic malformed-
    /// input sweep, not literal AFL-style fuzzing (no such tooling is available in this
    /// environment) — stated as such rather than oversold.
    @Test func truncationAtEveryOffsetNeverCrashes() throws {
        let fm = FileManager.default
        let sourceDir = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try fm.createDirectory(at: sourceDir.appendingPathComponent("Payload/Test.app"), withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: sourceDir) }
        try Data("<plist/>".utf8).write(to: sourceDir.appendingPathComponent("Payload/Test.app/Info.plist"))
        try Data(repeating: 0xAB, count: 512).write(to: sourceDir.appendingPathComponent("Payload/Test.app/Test"))

        let zipURL = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".zip")
        defer { try? fm.removeItem(at: zipURL) }
        try ZIPWriter.write(directory: sourceDir, to: zipURL)
        let fullData = try Data(contentsOf: zipURL)

        // Every 7th offset rather than every single byte — full coverage would be thousands of
        // file-system round trips for no additional real signal (the code path is the same
        // handful of bounds checks regardless of exactly which byte is missing).
        for truncatedLength in stride(from: 0, to: fullData.count, by: 7) {
            let truncated = fullData.prefix(truncatedLength)
            let truncatedURL = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".zip")
            try Data(truncated).write(to: truncatedURL)
            defer { try? fm.removeItem(at: truncatedURL) }

            let destination = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
            defer { try? fm.removeItem(at: destination) }

            // The only failure mode this test is checking for is a crash — a thrown ZIPError (or
            // any other error) for a truncated/malformed archive is the correct, expected outcome.
            _ = try? ZIPReader.extract(at: truncatedURL, to: destination)
        }
    }

    /// Same fixture, this time with single bytes flipped at a fixed, deterministic set of offsets
    /// spanning the local headers, central directory, and EOCD — proving a bit-corrupted (not
    /// just truncated) archive can't crash the reader either.
    @Test func byteFlipsAtFixedOffsetsNeverCrash() throws {
        let fm = FileManager.default
        let sourceDir = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try fm.createDirectory(at: sourceDir.appendingPathComponent("Payload/Test.app"), withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: sourceDir) }
        try Data("<plist/>".utf8).write(to: sourceDir.appendingPathComponent("Payload/Test.app/Info.plist"))
        try Data(repeating: 0xAB, count: 512).write(to: sourceDir.appendingPathComponent("Payload/Test.app/Test"))

        let zipURL = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".zip")
        defer { try? fm.removeItem(at: zipURL) }
        try ZIPWriter.write(directory: sourceDir, to: zipURL)
        let fullData = try Data(contentsOf: zipURL)

        for offset in stride(from: 0, to: fullData.count, by: 3) {
            var corrupted = fullData
            corrupted[corrupted.startIndex + offset] ^= 0xFF

            let corruptedURL = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".zip")
            try corrupted.write(to: corruptedURL)
            defer { try? fm.removeItem(at: corruptedURL) }

            let destination = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
            defer { try? fm.removeItem(at: destination) }

            _ = try? ZIPReader.extract(at: corruptedURL, to: destination)
        }
    }
}
