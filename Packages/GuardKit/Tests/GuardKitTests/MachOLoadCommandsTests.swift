import Foundation
import Testing

@testable import GuardKit

/// Hand-builds minimal thin Mach-O headers + specific load commands so each command type can be
/// tested in isolation, in addition to the real `codesign`-signed fixture at the bottom (which
/// proves this against an actual system-produced binary, not just this file's own encoding of
/// the format).
private enum MachOFixture {
    static func le(_ value: UInt32) -> Data {
        Data([UInt8(value & 0xFF), UInt8((value >> 8) & 0xFF), UInt8((value >> 16) & 0xFF), UInt8((value >> 24) & 0xFF)])
    }

    static func dylibCommand(cmd: UInt32, name: String) -> Data {
        var nameBytes = Data(name.utf8)
        nameBytes.append(0)
        var data = le(cmd)
        data += le(UInt32(24 + nameBytes.count)) // cmdsize
        data += le(24) // name.offset
        data += le(0) // timestamp
        data += le(0) // current_version
        data += le(0) // compatibility_version
        data += nameBytes
        return data
    }

    static func rpathCommand(path: String) -> Data {
        var pathBytes = Data(path.utf8)
        pathBytes.append(0)
        var data = le(0x8000_001C) // LC_RPATH
        data += le(UInt32(12 + pathBytes.count))
        data += le(12) // path.offset
        data += pathBytes
        return data
    }

    static func codeSignatureCommand(dataOffset: UInt32, dataSize: UInt32) -> Data {
        var data = le(0x0000_001D) // LC_CODE_SIGNATURE
        data += le(16)
        data += le(dataOffset)
        data += le(dataSize)
        return data
    }

    static func encryptionInfo64Command(cryptid: UInt32) -> Data {
        var data = le(0x0000_002C) // LC_ENCRYPTION_INFO_64
        data += le(24)
        data += le(0) // cryptoff
        data += le(0) // cryptsize
        data += le(cryptid)
        data += le(0) // pad
        return data
    }

    static func thinMachO(loadCommands: [Data]) -> Data {
        let commandsData = loadCommands.reduce(into: Data()) { $0 += $1 }
        var header = le(0xFEED_FACF) // MH_MAGIC_64
        header += le(0x0100_000C) // cputype: ARM64
        header += le(0) // cpusubtype
        header += le(2) // filetype: MH_EXECUTE
        header += le(UInt32(loadCommands.count)) // ncmds
        header += le(UInt32(commandsData.count)) // sizeofcmds
        header += le(0) // flags
        header += le(0) // reserved
        return header + commandsData
    }

    static func write(_ data: Data) throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try data.write(to: url)
        return url
    }
}

struct MachOLoadCommandsTests {
    @Test func parsesLinkedAndWeakDylibs() throws {
        let commands = [
            MachOFixture.dylibCommand(cmd: 0x0000_000C, name: "/usr/lib/libSystem.B.dylib"),
            MachOFixture.dylibCommand(cmd: 0x8000_0018, name: "/System/Library/Frameworks/UIKit.framework/UIKit"),
        ]
        let url = try MachOFixture.write(MachOFixture.thinMachO(loadCommands: commands))
        defer { try? FileManager.default.removeItem(at: url) }

        let info = try #require(MachOInspector.inspect(executableAt: url))
        #expect(info.linkedDylibs == ["/usr/lib/libSystem.B.dylib"])
        #expect(info.weakLinkedDylibs == ["/System/Library/Frameworks/UIKit.framework/UIKit"])
        #expect(!info.hasCodeSignature)
        #expect(!info.isEncrypted)
        #expect(info.architectures == ["arm64"])
    }

    @Test func parsesRpaths() throws {
        let url = try MachOFixture.write(
            MachOFixture.thinMachO(loadCommands: [MachOFixture.rpathCommand(path: "@executable_path/Frameworks")])
        )
        defer { try? FileManager.default.removeItem(at: url) }

        let info = try #require(MachOInspector.inspect(executableAt: url))
        #expect(info.rpaths == ["@executable_path/Frameworks"])
    }

    @Test func detectsCodeSignaturePresenceAndRange() throws {
        let url = try MachOFixture.write(
            MachOFixture.thinMachO(loadCommands: [MachOFixture.codeSignatureCommand(dataOffset: 4096, dataSize: 512)])
        )
        defer { try? FileManager.default.removeItem(at: url) }

        let info = try #require(MachOInspector.inspect(executableAt: url))
        #expect(info.hasCodeSignature)
        #expect(info.codeSignatureRange?.offset == 4096)
        #expect(info.codeSignatureRange?.size == 512)
    }

    @Test func detectsEncryptedBinary() throws {
        let url = try MachOFixture.write(
            MachOFixture.thinMachO(loadCommands: [MachOFixture.encryptionInfo64Command(cryptid: 1)])
        )
        defer { try? FileManager.default.removeItem(at: url) }

        let info = try #require(MachOInspector.inspect(executableAt: url))
        #expect(info.isEncrypted)
    }

    @Test func unencryptedBinaryReportsNotEncrypted() throws {
        let url = try MachOFixture.write(
            MachOFixture.thinMachO(loadCommands: [MachOFixture.encryptionInfo64Command(cryptid: 0)])
        )
        defer { try? FileManager.default.removeItem(at: url) }

        let info = try #require(MachOInspector.inspect(executableAt: url))
        #expect(!info.isEncrypted)
    }

    @Test func garbageDataReturnsNil() throws {
        let url = try MachOFixture.write(Data([0x00, 0x01, 0x02, 0x03]))
        defer { try? FileManager.default.removeItem(at: url) }
        #expect(MachOInspector.inspect(executableAt: url) == nil)
    }

    /// Proof against a real, `codesign`-produced binary — not just this file's own encoding of
    /// the format.
    @Test func inspectsRealCodesignedBinary() throws {
        let url = try CodesignFixture.makeExecutable()
        defer { try? FileManager.default.removeItem(at: url) }

        let info = try #require(MachOInspector.inspect(executableAt: url))
        #expect(info.hasCodeSignature)
        #expect(info.architectures.contains("arm64"))
    }
}
