import Foundation

/// What Sideforge can learn from a Mach-O executable's load commands — spec item 8. Constants
/// below are the same ones documented in the vendored Zsign header
/// (`SigningKit/Vendor/Zsign/Sources/ZsignC/common/mach-o.h`, lines ~200–233) — GuardKit cannot
/// depend on SigningKit (see ARCHITECTURE.md), so this is an independent reimplementation
/// against the same public Mach-O format, not shared/vendored code.
public struct MachOInfo: Sendable, Hashable {
    public struct ByteRange: Sendable, Hashable {
        public let offset: UInt32
        public let size: UInt32
    }

    public let architectures: [String]
    public let linkedDylibs: [String]
    public let weakLinkedDylibs: [String]
    public let rpaths: [String]
    public let codeSignatureRange: ByteRange?
    /// True when `LC_ENCRYPTION_INFO_64`'s `cryptid` is non-zero — the binary is still
    /// FairPlay-encrypted (a raw App Store download that was never decrypted). Sideforge cannot
    /// meaningfully analyze or safely re-sign an encrypted binary; this drives
    /// `GuardReport.isIncomplete` rather than being just another finding.
    public let isEncrypted: Bool

    public var hasCodeSignature: Bool { codeSignatureRange != nil }
}

extension MachOInspector {
    private static let lcLoadDylib: UInt32 = 0x0000_000C
    private static let lcLoadWeakDylib: UInt32 = 0x8000_0018
    private static let lcRpath: UInt32 = 0x8000_001C
    private static let lcCodeSignature: UInt32 = 0x0000_001D
    private static let lcEncryptionInfo64: UInt32 = 0x0000_002C

    /// Best-effort — returns `nil` rather than throwing if the file can't be read or isn't a
    /// Mach-O this parser understands. Fat/universal binaries: only the **first** slice's load
    /// commands are walked (most iOS IPAs ship single-slice arm64 executables today); every
    /// slice's architecture is still reported via `architectures`.
    public static func inspect(executableAt url: URL) -> MachOInfo? {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? handle.close() }
        guard let magicBytes = try? handle.read(upToCount: 4), magicBytes.count == 4 else { return nil }

        let architectures: [String]
        let sliceBase: UInt64

        if readUInt32(magicBytes, bigEndian: true) == fatMagicValue {
            guard let countBytes = try? handle.read(upToCount: 4), countBytes.count == 4 else { return nil }
            let archCount = Int(readUInt32(countBytes, bigEndian: true))
            guard archCount > 0, archCount <= 32 else { return nil }

            var collectedArchitectures: [String] = []
            var firstSliceOffset: UInt64 = 0
            for index in 0..<archCount {
                guard let entry = try? handle.read(upToCount: 20), entry.count == 20 else { break }
                let cpuType = readUInt32(entry, at: 0, bigEndian: true)
                let cpuSubtype = readUInt32(entry, at: 4, bigEndian: true) & 0x00FF_FFFF
                collectedArchitectures.append(architectureName(cpuType: cpuType, cpuSubtype: cpuSubtype))
                if index == 0 {
                    firstSliceOffset = UInt64(readUInt32(entry, at: 8, bigEndian: true))
                }
            }
            architectures = collectedArchitectures
            sliceBase = firstSliceOffset
        } else if readUInt32(magicBytes, bigEndian: false) == machMagic64Value {
            guard let cpuBytes = try? handle.read(upToCount: 8), cpuBytes.count == 8 else { return nil }
            let cpuType = readUInt32(cpuBytes, at: 0, bigEndian: false)
            let cpuSubtype = readUInt32(cpuBytes, at: 4, bigEndian: false) & 0x00FF_FFFF
            architectures = [architectureName(cpuType: cpuType, cpuSubtype: cpuSubtype)]
            sliceBase = 0
        } else {
            return nil
        }

        guard let commands = readLoadCommands(handle: handle, sliceBase: sliceBase) else {
            return MachOInfo(
                architectures: architectures,
                linkedDylibs: [],
                weakLinkedDylibs: [],
                rpaths: [],
                codeSignatureRange: nil,
                isEncrypted: false
            )
        }

        return MachOInfo(
            architectures: architectures,
            linkedDylibs: commands.linkedDylibs,
            weakLinkedDylibs: commands.weakLinkedDylibs,
            rpaths: commands.rpaths,
            codeSignatureRange: commands.codeSignatureRange,
            isEncrypted: commands.isEncrypted
        )
    }

    private struct LoadCommandsResult {
        var linkedDylibs: [String] = []
        var weakLinkedDylibs: [String] = []
        var rpaths: [String] = []
        var codeSignatureRange: MachOInfo.ByteRange?
        var isEncrypted = false
    }

    private static func readLoadCommands(handle: FileHandle, sliceBase: UInt64) -> LoadCommandsResult? {
        guard (try? handle.seek(toOffset: sliceBase)) != nil else { return nil }
        // mach_header_64: magic, cputype, cpusubtype, filetype, ncmds, sizeofcmds, flags, reserved
        guard let header = try? handle.read(upToCount: 32), header.count == 32 else { return nil }
        let ncmds = Int(readUInt32(header, at: 16, bigEndian: false))
        let sizeofcmds = Int(readUInt32(header, at: 20, bigEndian: false))
        // Sanity bounds — no real binary comes close to these; guards against a corrupted or
        // adversarial file driving an unbounded read.
        guard ncmds > 0, ncmds <= 10_000, sizeofcmds > 0, sizeofcmds <= 16_000_000 else { return nil }

        guard let commandsData = try? handle.read(upToCount: sizeofcmds), commandsData.count == sizeofcmds else {
            return nil
        }

        var result = LoadCommandsResult()
        var cursor = 0
        for _ in 0..<ncmds {
            guard cursor + 8 <= commandsData.count else { break }
            let cmd = readUInt32(commandsData, at: cursor, bigEndian: false)
            let cmdsize = Int(readUInt32(commandsData, at: cursor + 4, bigEndian: false))
            guard cmdsize >= 8, cursor + cmdsize <= commandsData.count else { break }

            switch cmd {
            case lcLoadDylib, lcLoadWeakDylib:
                // dylib_command: cmd, cmdsize, then `struct dylib { lc_str name; ... }` — name's
                // offset is relative to the start of *this load command* (i.e. `cursor`).
                let nameOffset = Int(readUInt32(commandsData, at: cursor + 8, bigEndian: false))
                if let name = readCString(commandsData, at: cursor + nameOffset, limit: cursor + cmdsize) {
                    if cmd == lcLoadDylib {
                        result.linkedDylibs.append(name)
                    } else {
                        result.weakLinkedDylibs.append(name)
                    }
                }
            case lcRpath:
                let pathOffset = Int(readUInt32(commandsData, at: cursor + 8, bigEndian: false))
                if let path = readCString(commandsData, at: cursor + pathOffset, limit: cursor + cmdsize) {
                    result.rpaths.append(path)
                }
            case lcCodeSignature:
                // linkedit_data_command: cmd, cmdsize, dataoff, datasize
                let dataOffset = readUInt32(commandsData, at: cursor + 8, bigEndian: false)
                let dataSize = readUInt32(commandsData, at: cursor + 12, bigEndian: false)
                result.codeSignatureRange = MachOInfo.ByteRange(offset: dataOffset, size: dataSize)
            case lcEncryptionInfo64:
                // encryption_info_command_64: cmd, cmdsize, cryptoff, cryptsize, cryptid, pad
                let cryptid = readUInt32(commandsData, at: cursor + 16, bigEndian: false)
                result.isEncrypted = cryptid != 0
            default:
                break
            }

            cursor += cmdsize
        }

        return result
    }

    private static func readCString(_ data: Data, at offset: Int, limit: Int) -> String? {
        guard offset >= 0, offset < limit, limit <= data.count else { return nil }
        var end = offset
        while end < limit, data[data.startIndex + end] != 0 {
            end += 1
        }
        guard end > offset else { return nil }
        return String(decoding: data[(data.startIndex + offset)..<(data.startIndex + end)], as: UTF8.self)
    }

    // Phase 2's `MachOInspector` keeps these `private`, so Phase 3 needs its own copies to
    // extend the type from this file rather than reaching into that file's internals.
    fileprivate static var fatMagicValue: UInt32 { 0xCAFE_BABE }
    fileprivate static var machMagic64Value: UInt32 { 0xFEED_FACF }
}
