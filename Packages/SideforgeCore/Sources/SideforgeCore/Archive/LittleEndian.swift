import Foundation

/// ZIP's on-disk structures are all little-endian fixed-width integers. `Data`'s own indices
/// aren't guaranteed to start at 0 for a slice, so every read goes through `startIndex + offset`.
extension Data {
    func readUInt16LE(at offset: Int) -> UInt16 {
        let base = startIndex + offset
        return UInt16(self[base]) | (UInt16(self[base + 1]) << 8)
    }

    func readUInt32LE(at offset: Int) -> UInt32 {
        let base = startIndex + offset
        var value: UInt32 = 0
        for i in 0..<4 {
            value |= UInt32(self[base + i]) << (8 * i)
        }
        return value
    }

    /// `nil` when `offset`/`length` (both potentially attacker-controlled — ZIP central
    /// directory fields are read straight from the archive) would slice outside this data's
    /// actual bounds. `Data`'s subscript traps on an out-of-range `Range` rather than throwing,
    /// so this bounds check has to happen *before* slicing, not be left to a do/catch.
    func readString(at offset: Int, length: Int) -> String? {
        guard offset >= 0, length >= 0 else { return nil }
        let base = startIndex + offset
        let end = base + length
        guard base <= endIndex, end <= endIndex else { return nil }
        return String(decoding: self[base..<end], as: UTF8.self)
    }

    /// Searches backward for `signature`'s bytes. Used to find the End-Of-Central-Directory
    /// record, which can be preceded by a variable-length (and untrusted) comment field, so the
    /// only reliable way to find it is scanning for its magic bytes from the end.
    func lastIndex(ofSignature signature: [UInt8]) -> Int? {
        guard count >= signature.count else { return nil }
        let bytes = [UInt8](self)
        var i = bytes.count - signature.count
        while i >= 0 {
            if Array(bytes[i..<(i + signature.count)]) == signature { return i }
            i -= 1
        }
        return nil
    }
}

extension UInt32 {
    /// Little-endian byte representation, for writing ZIP structures.
    var littleEndianBytes: [UInt8] {
        [UInt8(self & 0xFF), UInt8((self >> 8) & 0xFF), UInt8((self >> 16) & 0xFF), UInt8((self >> 24) & 0xFF)]
    }
}

extension UInt16 {
    var littleEndianBytes: [UInt8] {
        [UInt8(self & 0xFF), UInt8((self >> 8) & 0xFF)]
    }
}
