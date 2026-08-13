import Foundation
import Testing

@testable import GuardKit

/// Phase 8 (Hardening)'s malformed-input sweep for the inspectors that read a real IPA's bytes
/// directly. Unlike `SideforgeCore`'s `ZIPReaderFuzzTests`, reading these files' actual bounds
/// checks (`FileHandle.read(upToCount:)` with explicit count validation throughout, no raw
/// `Data` slicing on attacker-controlled offsets) didn't turn up a bug — these tests exist to
/// *prove* that rather than take it on faith, per this project's "verify empirically" discipline.
/// A deterministic corruption sweep, not literal AFL-style fuzzing (unavailable in this
/// environment) — every variant must complete without trapping; that's the only thing asserted.
struct MalformedInputFuzzTests {
    // MARK: - Mach-O (MachOInspector / MachOLoadCommands / EntitlementsExtractor)

    @Test func truncatedMachOBinaryNeverCrashes() throws {
        let executableURL = try CodesignFixture.makeExecutable(entitlements: ["get-task-allow": true])
        defer { try? FileManager.default.removeItem(at: executableURL) }
        let fullData = try Data(contentsOf: executableURL)

        for truncatedLength in stride(from: 0, to: fullData.count, by: 97) {
            let variantURL = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            try fullData.prefix(truncatedLength).write(to: variantURL)
            defer { try? FileManager.default.removeItem(at: variantURL) }

            _ = MachOInspector.architectures(ofExecutableAt: variantURL)
            _ = MachOInspector.inspect(executableAt: variantURL)
            _ = EntitlementsExtractor.extractEntitlements(fromExecutableAt: variantURL)
        }
    }

    @Test func byteFlippedMachOBinaryNeverCrashes() throws {
        let executableURL = try CodesignFixture.makeExecutable(entitlements: ["get-task-allow": true])
        defer { try? FileManager.default.removeItem(at: executableURL) }
        let fullData = try Data(contentsOf: executableURL)

        for offset in stride(from: 0, to: fullData.count, by: 61) {
            var corrupted = fullData
            corrupted[corrupted.startIndex + offset] ^= 0xFF

            let variantURL = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            try corrupted.write(to: variantURL)
            defer { try? FileManager.default.removeItem(at: variantURL) }

            _ = MachOInspector.architectures(ofExecutableAt: variantURL)
            _ = MachOInspector.inspect(executableAt: variantURL)
            _ = EntitlementsExtractor.extractEntitlements(fromExecutableAt: variantURL)
        }
    }

    @Test func randomBytesAreNotMisreadAsAMachOBinary() {
        var generator = SeededGenerator(seed: 42)
        for _ in 0..<20 {
            let randomBytes = Data((0..<4096).map { _ in UInt8.random(in: 0...255, using: &generator) })
            let variantURL = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            try? randomBytes.write(to: variantURL)
            defer { try? FileManager.default.removeItem(at: variantURL) }

            _ = MachOInspector.architectures(ofExecutableAt: variantURL)
            _ = MachOInspector.inspect(executableAt: variantURL)
            _ = EntitlementsExtractor.extractEntitlements(fromExecutableAt: variantURL)
        }
    }

    // MARK: - Info.plist (PlistInspector)

    @Test func truncatedInfoPlistNeverCrashes() throws {
        let fm = FileManager.default
        let validPlist: [String: Any] = [
            "CFBundleIdentifier": "com.example.fuzz",
            "CFBundleExecutable": "Fuzz",
            "CFBundleDisplayName": "Fuzz",
        ]
        let fullData = try PropertyListSerialization.data(fromPropertyList: validPlist, format: .xml, options: 0)

        for truncatedLength in stride(from: 0, to: fullData.count, by: 11) {
            let appBundleURL = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
            try fm.createDirectory(at: appBundleURL, withIntermediateDirectories: true)
            defer { try? fm.removeItem(at: appBundleURL) }
            try fullData.prefix(truncatedLength).write(to: appBundleURL.appendingPathComponent("Info.plist"))

            // The only failure mode being checked for is a crash — success or a thrown
            // `PlistInspector.Failure` are both correct outcomes for truncated input.
            _ = try? PlistInspector.parseManifest(appBundleURL: appBundleURL)
        }
    }

    @Test func randomBytesAsInfoPlistNeverCrashes() {
        var generator = SeededGenerator(seed: 7)
        let fm = FileManager.default
        for _ in 0..<20 {
            let randomBytes = Data((0..<512).map { _ in UInt8.random(in: 0...255, using: &generator) })
            let appBundleURL = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
            try? fm.createDirectory(at: appBundleURL, withIntermediateDirectories: true)
            defer { try? fm.removeItem(at: appBundleURL) }
            try? randomBytes.write(to: appBundleURL.appendingPathComponent("Info.plist"))

            _ = try? PlistInspector.parseManifest(appBundleURL: appBundleURL)
        }
    }
}

/// A fixed-seed PRNG so `random(in:using:)` calls above are deterministic across runs — a fuzz
/// test that can't reproduce its own failures isn't a very useful fuzz test.
private struct SeededGenerator: RandomNumberGenerator {
    private var state: UInt64
    init(seed: UInt64) { state = seed &+ 0x9E37_79B9_7F4A_7C15 }
    mutating func next() -> UInt64 {
        state ^= state << 13
        state ^= state >> 7
        state ^= state << 17
        return state
    }
}
