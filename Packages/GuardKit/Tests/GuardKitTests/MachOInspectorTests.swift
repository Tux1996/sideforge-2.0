import Foundation
import Testing

@testable import GuardKit

/// Hand-builds minimal Mach-O headers (thin and fat) so architecture detection can be tested
/// without needing a real compiled binary — `SigningKit`'s ad-hoc signing integration test
/// separately exercises a real, `clang`-built executable end-to-end.
struct MachOInspectorTests {
    private static func write(_ bytes: [UInt8]) throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try Data(bytes).write(to: url)
        return url
    }

    @Test func detectsThinArm64() throws {
        let bytes: [UInt8] = [
            0xCF, 0xFA, 0xED, 0xFE, // MH_MAGIC_64, little-endian
            0x0C, 0x00, 0x00, 0x01, // cputype = CPU_TYPE_ARM64, little-endian
            0x00, 0x00, 0x00, 0x00, // cpusubtype = 0 (ARM64_ALL)
        ]
        let url = try Self.write(bytes)
        defer { try? FileManager.default.removeItem(at: url) }

        #expect(MachOInspector.architectures(ofExecutableAt: url) == ["arm64"])
    }

    @Test func detectsThinArm64e() throws {
        let bytes: [UInt8] = [
            0xCF, 0xFA, 0xED, 0xFE,
            0x0C, 0x00, 0x00, 0x01,
            0x02, 0x00, 0x00, 0x80, // cpusubtype = 2 (ARM64E) with capability bits set
        ]
        let url = try Self.write(bytes)
        defer { try? FileManager.default.removeItem(at: url) }

        #expect(MachOInspector.architectures(ofExecutableAt: url) == ["arm64e"])
    }

    @Test func detectsFatBinaryWithSingleSlice() throws {
        let bytes: [UInt8] = [
            0xCA, 0xFE, 0xBA, 0xBE, // FAT_MAGIC, big-endian
            0x00, 0x00, 0x00, 0x01, // nfat_arch = 1
            0x01, 0x00, 0x00, 0x0C, // cputype = CPU_TYPE_ARM64, big-endian
            0x00, 0x00, 0x00, 0x00, // cpusubtype = 0
            0x00, 0x00, 0x10, 0x00, // offset (unused by this test)
            0x00, 0x00, 0x10, 0x00, // size (unused)
            0x00, 0x00, 0x00, 0x0E, // align (unused)
        ]
        let url = try Self.write(bytes)
        defer { try? FileManager.default.removeItem(at: url) }

        #expect(MachOInspector.architectures(ofExecutableAt: url) == ["arm64"])
    }

    @Test func garbageDataReturnsEmpty() throws {
        let url = try Self.write([0x00, 0x01, 0x02, 0x03])
        defer { try? FileManager.default.removeItem(at: url) }

        #expect(MachOInspector.architectures(ofExecutableAt: url).isEmpty)
    }

    @Test func missingFileReturnsEmpty() {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("does-not-exist")
        #expect(MachOInspector.architectures(ofExecutableAt: url).isEmpty)
    }
}
