import Foundation

/// One file's metadata from a ZIP's central directory. `ZIPReader` produces these;
/// `compressionMethod` is only ever `0` (store) or `8` (deflate) — the only two methods any
/// real-world IPA uses, and the only two this reader/writer implement.
public struct ZIPEntry: Sendable, Hashable {
    public let path: String
    public let uncompressedSize: UInt64
    public let compressedSize: UInt64
    public let crc32: UInt32
    public let compressionMethod: UInt16
    public let isExecutable: Bool
    let localHeaderOffset: UInt64
}

/// Bounds `ZIPReader.extract` enforces before doing any decompression work — spec item 7's
/// "Set extraction size/file-count limits," the core defense against zip bombs. Every check here
/// happens against the *declared* size in the central directory, before any memory is allocated
/// for that entry's decompressed contents.
public struct ZIPExtractionLimits: Sendable {
    public var maxEntryCount: Int
    public var maxTotalUncompressedBytes: UInt64
    public var maxSingleEntryUncompressedBytes: UInt64

    public init(maxEntryCount: Int, maxTotalUncompressedBytes: UInt64, maxSingleEntryUncompressedBytes: UInt64) {
        self.maxEntryCount = maxEntryCount
        self.maxTotalUncompressedBytes = maxTotalUncompressedBytes
        self.maxSingleEntryUncompressedBytes = maxSingleEntryUncompressedBytes
    }

    /// Generous enough for legitimate large IPAs (multi-GB games), tight enough that a crafted
    /// archive claiming to expand to petabytes is rejected immediately.
    public static let `default` = ZIPExtractionLimits(
        maxEntryCount: 50_000,
        maxTotalUncompressedBytes: 8_000_000_000,
        maxSingleEntryUncompressedBytes: 4_000_000_000
    )
}

public struct ZIPError: SideforgeError {
    public let userFacingMessage: String
    public let technicalDetail: String?
}
