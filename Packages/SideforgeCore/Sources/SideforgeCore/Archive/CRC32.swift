import Foundation

/// Standard CRC-32 (the ISO 3309 / ITU-T V.42 variant — the same one ZIP, gzip, and PNG use).
/// `ZIPReader` uses this to verify every entry's contents after decompression; `ZIPWriter` uses
/// it to compute the value each entry's header records.
enum CRC32 {
    private static let table: [UInt32] = (0..<256).map { i -> UInt32 in
        var crc = UInt32(i)
        for _ in 0..<8 {
            crc = (crc & 1 != 0) ? (0xEDB8_8320 ^ (crc >> 1)) : (crc >> 1)
        }
        return crc
    }

    static func checksum(_ data: Data) -> UInt32 {
        var crc: UInt32 = 0xFFFF_FFFF
        for byte in data {
            let index = Int((crc ^ UInt32(byte)) & 0xFF)
            crc = table[index] ^ (crc >> 8)
        }
        return crc ^ 0xFFFF_FFFF
    }
}
