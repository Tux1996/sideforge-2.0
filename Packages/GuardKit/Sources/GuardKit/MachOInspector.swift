import Foundation

/// Reads just enough of a Mach-O (or fat/universal) executable's header to report which
/// architectures it contains — spec item 7's `supportedArchitectures` manifest field. This is
/// deliberately minimal: magic number + cputype/cpusubtype only, not full load-command parsing
/// (that's Phase 3's Mach-O analysis, item 8).
public enum MachOInspector {
    // Fat headers are always big-endian regardless of the contained slices' own endianness —
    // a long-standing, well-documented Mach-O quirk (see <mach-o/fat.h>).
    private static let fatMagic: UInt32 = 0xCAFE_BABE
    // Every architecture Apple ships today is little-endian, so thin headers are read as
    // little-endian directly — matching MH_MAGIC_64 without needing to byte-swap.
    private static let machMagic64: UInt32 = 0xFEED_FACF
    private static let cpuArchABI64: UInt32 = 0x0100_0000
    private static let cpuTypeARM: UInt32 = 12
    private static let cpuTypeX86: UInt32 = 7
    private static let cpuTypeARM64 = cpuTypeARM | cpuArchABI64
    private static let cpuTypeX86_64 = cpuTypeX86 | cpuArchABI64

    /// Best-effort — returns an empty array rather than throwing if the executable can't be
    /// read or isn't a Mach-O this parser understands. A manifest without confirmed
    /// architectures is still useful; a crash here isn't worth it for a display-only field.
    public static func architectures(ofExecutableAt url: URL) -> [String] {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return [] }
        defer { try? handle.close() }
        guard let magicBytes = try? handle.read(upToCount: 4), magicBytes.count == 4 else { return [] }

        if readUInt32(magicBytes, bigEndian: true) == fatMagic {
            return architecturesFromFatHeader(handle: handle)
        }
        if readUInt32(magicBytes, bigEndian: false) == machMagic64 {
            guard let architecture = architectureFromThinHeader(handle: handle) else { return [] }
            return [architecture]
        }
        return []
    }

    private static func architecturesFromFatHeader(handle: FileHandle) -> [String] {
        guard let countBytes = try? handle.read(upToCount: 4), countBytes.count == 4 else { return [] }
        let archCount = Int(readUInt32(countBytes, bigEndian: true))
        guard archCount > 0, archCount <= 32 else { return [] } // sanity bound — no real binary has more

        var architectures: [String] = []
        for _ in 0..<archCount {
            guard let entry = try? handle.read(upToCount: 20), entry.count == 20 else { break }
            let cpuType = readUInt32(entry, at: 0, bigEndian: true)
            let cpuSubtype = readUInt32(entry, at: 4, bigEndian: true) & 0x00FF_FFFF // mask capability bits
            architectures.append(architectureName(cpuType: cpuType, cpuSubtype: cpuSubtype))
        }
        return architectures
    }

    private static func architectureFromThinHeader(handle: FileHandle) -> String? {
        guard let header = try? handle.read(upToCount: 8), header.count == 8 else { return nil }
        let cpuType = readUInt32(header, at: 0, bigEndian: false)
        let cpuSubtype = readUInt32(header, at: 4, bigEndian: false) & 0x00FF_FFFF
        return architectureName(cpuType: cpuType, cpuSubtype: cpuSubtype)
    }

    // `internal` (not `private`) so MachOLoadCommands.swift's extension of this type — in a
    // separate file, per Swift's file-scoped `private` — can reuse these small helpers instead
    // of duplicating them.
    static func architectureName(cpuType: UInt32, cpuSubtype: UInt32) -> String {
        switch cpuType {
        case cpuTypeARM64:
            return cpuSubtype == 2 ? "arm64e" : "arm64"
        case cpuTypeX86_64:
            return "x86_64"
        case cpuTypeARM:
            return "armv7"
        case cpuTypeX86:
            return "i386"
        default:
            return "unknown (0x\(String(cpuType, radix: 16)))"
        }
    }

    static func readUInt32(_ data: Data, at offset: Int = 0, bigEndian: Bool) -> UInt32 {
        let base = data.startIndex + offset
        let bytes = (0..<4).map { UInt32(data[base + $0]) }
        return bigEndian
            ? (bytes[0] << 24) | (bytes[1] << 16) | (bytes[2] << 8) | bytes[3]
            : (bytes[3] << 24) | (bytes[2] << 16) | (bytes[1] << 8) | bytes[0]
    }
}
