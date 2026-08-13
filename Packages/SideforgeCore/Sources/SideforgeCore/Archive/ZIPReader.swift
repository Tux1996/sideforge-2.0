import Compression
import Foundation

/// Reads ZIP archives (`.ipa`/`.zip`) — the container format, not a specific compressor. Apple
/// ships no public unzip API on iOS, so this parses the ZIP central directory itself and uses
/// the `Compression` framework's `COMPRESSION_ZLIB` algorithm (raw DEFLATE, RFC 1951 — no
/// zlib/gzip wrapper) for the decompression half. Store (method 0) and Deflate (method 8) are
/// the only methods implemented — every real-world IPA uses one of the two. No Zip64, no
/// encryption: both are rejected with a clear error rather than mis-parsed.
public enum ZIPReader {
    private static let endOfCentralDirectorySignature: [UInt8] = [0x50, 0x4B, 0x05, 0x06]
    private static let centralDirectorySignature: [UInt8] = [0x50, 0x4B, 0x01, 0x02]
    private static let localFileHeaderSignature: [UInt8] = [0x50, 0x4B, 0x03, 0x04]

    /// Central directory comments are capped at 65,535 bytes by the format itself, so the EOCD
    /// record can never be farther than that (plus its own fixed 22 bytes) from the end of file.
    private static let maxCommentLength = 65_535
    private static let eocdFixedLength = 22
    private static let maxCentralDirectoryBytes = 64_000_000

    public static func listEntries(at url: URL) throws -> [ZIPEntry] {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        let fileSize = try fileSize(of: handle)
        let eocd = try readEndOfCentralDirectory(handle: handle, fileSize: fileSize)
        return try readCentralDirectory(handle: handle, eocd: eocd)
    }

    /// Extracts every entry into `destinationDirectory`, enforcing `limits` against each entry's
    /// *declared* size before decompressing it, and rejecting any path that would escape the
    /// destination. Returns the entries actually extracted.
    @discardableResult
    public static func extract(
        at url: URL,
        to destinationDirectory: URL,
        limits: ZIPExtractionLimits = .default
    ) throws -> [ZIPEntry] {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        let fileSize = try fileSize(of: handle)
        let eocd = try readEndOfCentralDirectory(handle: handle, fileSize: fileSize)
        let entries = try readCentralDirectory(handle: handle, eocd: eocd)

        guard entries.count <= limits.maxEntryCount else {
            throw ZIPError(
                userFacingMessage: "This archive contains too many files to safely extract.",
                technicalDetail: "\(entries.count) entries exceeds limit of \(limits.maxEntryCount)"
            )
        }

        let destination = destinationDirectory.standardizedFileURL
        try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: true)

        var totalUncompressed: UInt64 = 0
        for entry in entries {
            guard entry.uncompressedSize <= limits.maxSingleEntryUncompressedBytes else {
                throw ZIPError(
                    userFacingMessage: "This archive contains a file that's larger than Sideforge allows.",
                    technicalDetail: "\(entry.path) declares \(entry.uncompressedSize) bytes, limit is \(limits.maxSingleEntryUncompressedBytes)"
                )
            }
            totalUncompressed += entry.uncompressedSize
            guard totalUncompressed <= limits.maxTotalUncompressedBytes else {
                throw ZIPError(
                    userFacingMessage: "This archive would expand to more data than Sideforge allows.",
                    technicalDetail: "Running total \(totalUncompressed) exceeds limit of \(limits.maxTotalUncompressedBytes)"
                )
            }

            let destinationFileURL = try resolvedDestination(for: entry.path, in: destination)

            // Directory entries (trailing "/") — create and move on, nothing to decompress.
            if entry.path.hasSuffix("/") {
                try FileManager.default.createDirectory(at: destinationFileURL, withIntermediateDirectories: true)
                continue
            }

            try FileManager.default.createDirectory(
                at: destinationFileURL.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )

            let data = try extractData(for: entry, handle: handle)
            let actualCRC = CRC32.checksum(data)
            guard actualCRC == entry.crc32 else {
                throw ZIPError(
                    userFacingMessage: "This archive is corrupted — a file's contents don't match its checksum.",
                    technicalDetail: "\(entry.path): expected CRC32 \(String(entry.crc32, radix: 16)), got \(String(actualCRC, radix: 16))"
                )
            }

            try data.write(to: destinationFileURL)
            if entry.isExecutable {
                try FileManager.default.setAttributes(
                    [.posixPermissions: 0o755],
                    ofItemAtPath: destinationFileURL.path
                )
            }
        }

        return entries
    }

    // MARK: - EOCD

    private struct EndOfCentralDirectory {
        let centralDirectorySize: UInt64
        let centralDirectoryOffset: UInt64
        let totalRecordCount: Int
    }

    private static func readEndOfCentralDirectory(handle: FileHandle, fileSize: UInt64) throws -> EndOfCentralDirectory {
        let searchWindow = min(fileSize, UInt64(eocdFixedLength + maxCommentLength))
        try handle.seek(toOffset: fileSize - searchWindow)
        guard let tail = try handle.read(upToCount: Int(searchWindow)), !tail.isEmpty else {
            throw ZIPError(userFacingMessage: "This doesn't look like a valid archive.", technicalDetail: "Could not read archive tail")
        }
        guard let signatureIndex = tail.lastIndex(ofSignature: endOfCentralDirectorySignature) else {
            throw ZIPError(
                userFacingMessage: "This doesn't look like a valid archive.",
                technicalDetail: "No End Of Central Directory record found"
            )
        }
        let eocd = tail[(tail.startIndex + signatureIndex)...]
        guard eocd.count >= eocdFixedLength else {
            throw ZIPError(userFacingMessage: "This archive is truncated.", technicalDetail: "EOCD record shorter than expected")
        }

        let totalRecordCount = Int(eocd.readUInt16LE(at: 10))
        let centralDirectorySize = UInt64(eocd.readUInt32LE(at: 12))
        let centralDirectoryOffset = UInt64(eocd.readUInt32LE(at: 16))

        guard centralDirectorySize <= UInt64(maxCentralDirectoryBytes) else {
            throw ZIPError(
                userFacingMessage: "This archive's directory listing is implausibly large.",
                technicalDetail: "Central directory size \(centralDirectorySize) exceeds \(maxCentralDirectoryBytes)"
            )
        }
        guard centralDirectoryOffset != 0xFFFF_FFFF, centralDirectorySize != 0xFFFF_FFFF else {
            throw ZIPError(
                userFacingMessage: "This archive uses Zip64, which Sideforge doesn't support yet.",
                technicalDetail: "EOCD central directory offset/size sentinel indicates a Zip64 archive"
            )
        }

        return EndOfCentralDirectory(
            centralDirectorySize: centralDirectorySize,
            centralDirectoryOffset: centralDirectoryOffset,
            totalRecordCount: totalRecordCount
        )
    }

    // MARK: - Central directory

    private static func readCentralDirectory(handle: FileHandle, eocd: EndOfCentralDirectory) throws -> [ZIPEntry] {
        // An empty archive has a zero-length central directory — `FileHandle.read(upToCount: 0)`
        // returns `nil`, not empty `Data`, so this has to be handled before attempting the read.
        guard eocd.centralDirectorySize > 0 else { return [] }

        try handle.seek(toOffset: eocd.centralDirectoryOffset)
        guard let buffer = try handle.read(upToCount: Int(eocd.centralDirectorySize)) else {
            throw ZIPError(userFacingMessage: "This archive's directory listing is unreadable.", technicalDetail: nil)
        }

        var entries: [ZIPEntry] = []
        entries.reserveCapacity(eocd.totalRecordCount)
        var cursor = buffer.startIndex

        while cursor < buffer.endIndex {
            let remaining = buffer[cursor...]
            guard remaining.count >= 46 else { break }
            let signature = [UInt8](remaining.prefix(4))
            guard signature == centralDirectorySignature else {
                throw ZIPError(
                    userFacingMessage: "This archive's directory listing is corrupted.",
                    technicalDetail: "Expected central directory signature at offset \(cursor - buffer.startIndex)"
                )
            }

            let compressionMethod = remaining.readUInt16LE(at: 10)
            let generalPurposeFlag = remaining.readUInt16LE(at: 8)
            let crc32 = remaining.readUInt32LE(at: 16)
            let compressedSize = remaining.readUInt32LE(at: 20)
            let uncompressedSize = remaining.readUInt32LE(at: 24)
            let fileNameLength = Int(remaining.readUInt16LE(at: 28))
            let extraFieldLength = Int(remaining.readUInt16LE(at: 30))
            let commentLength = Int(remaining.readUInt16LE(at: 32))
            let externalAttributes = remaining.readUInt32LE(at: 38)
            let localHeaderOffset = remaining.readUInt32LE(at: 42)

            guard generalPurposeFlag & 0x1 == 0 else {
                throw ZIPError(userFacingMessage: "Encrypted archives aren't supported.", technicalDetail: nil)
            }
            guard uncompressedSize != 0xFFFF_FFFF, compressedSize != 0xFFFF_FFFF else {
                throw ZIPError(
                    userFacingMessage: "This archive uses Zip64, which Sideforge doesn't support yet.",
                    technicalDetail: "Entry size sentinel indicates a Zip64 archive"
                )
            }

            guard let path = remaining.readString(at: 46, length: fileNameLength) else {
                throw ZIPError(
                    userFacingMessage: "This archive's directory listing is corrupted.",
                    technicalDetail: "Central directory entry at offset \(cursor - buffer.startIndex) declares a file name length (\(fileNameLength)) that doesn't fit in the remaining data"
                )
            }
            // Unix permissions live in the top 16 bits of external attributes when version-made-by's
            // upper byte indicates a Unix-producing tool (the common case for anything Xcode built).
            let unixMode = externalAttributes >> 16
            let isExecutable = (unixMode & 0o111) != 0

            entries.append(
                ZIPEntry(
                    path: path,
                    uncompressedSize: UInt64(uncompressedSize),
                    compressedSize: UInt64(compressedSize),
                    crc32: crc32,
                    compressionMethod: compressionMethod,
                    isExecutable: isExecutable,
                    localHeaderOffset: UInt64(localHeaderOffset)
                )
            )

            cursor += 46 + fileNameLength + extraFieldLength + commentLength
        }

        return entries
    }

    // MARK: - Entry extraction

    private static func extractData(for entry: ZIPEntry, handle: FileHandle) throws -> Data {
        try handle.seek(toOffset: entry.localHeaderOffset)
        guard let localHeader = try handle.read(upToCount: 30), localHeader.count == 30 else {
            throw ZIPError(userFacingMessage: "This archive is truncated.", technicalDetail: "Local file header unreadable for \(entry.path)")
        }
        guard [UInt8](localHeader.prefix(4)) == localFileHeaderSignature else {
            throw ZIPError(userFacingMessage: "This archive is corrupted.", technicalDetail: "Bad local file header signature for \(entry.path)")
        }
        let fileNameLength = Int(localHeader.readUInt16LE(at: 26))
        let extraFieldLength = Int(localHeader.readUInt16LE(at: 28))
        let dataOffset = entry.localHeaderOffset + 30 + UInt64(fileNameLength) + UInt64(extraFieldLength)

        try handle.seek(toOffset: dataOffset)
        let compressed = (try handle.read(upToCount: Int(entry.compressedSize))) ?? Data()
        guard compressed.count == entry.compressedSize else {
            throw ZIPError(userFacingMessage: "This archive is truncated.", technicalDetail: "\(entry.path) has fewer bytes than declared")
        }

        return try inflate(compressed, method: entry.compressionMethod, uncompressedSize: Int(entry.uncompressedSize))
    }

    private static func inflate(_ compressed: Data, method: UInt16, uncompressedSize: Int) throws -> Data {
        guard uncompressedSize > 0 else { return Data() }

        switch method {
        case 0:
            return compressed
        case 8:
            var output = Data(count: uncompressedSize)
            let writtenCount = output.withUnsafeMutableBytes { outBuffer -> Int in
                compressed.withUnsafeBytes { inBuffer -> Int in
                    guard
                        let outBase = outBuffer.bindMemory(to: UInt8.self).baseAddress,
                        let inBase = inBuffer.bindMemory(to: UInt8.self).baseAddress
                    else { return 0 }
                    return compression_decode_buffer(
                        outBase, uncompressedSize,
                        inBase, compressed.count,
                        nil, COMPRESSION_ZLIB
                    )
                }
            }
            guard writtenCount == uncompressedSize else {
                throw ZIPError(
                    userFacingMessage: "This archive is corrupted.",
                    technicalDetail: "compression_decode_buffer wrote \(writtenCount) bytes, expected \(uncompressedSize)"
                )
            }
            return output
        default:
            throw ZIPError(userFacingMessage: "This archive uses an unsupported compression method.", technicalDetail: "compression method \(method)")
        }
    }

    // MARK: - Path safety

    /// Resolves an entry's path against the destination directory and rejects anything that
    /// would escape it — `../` traversal, absolute paths, or any other trick that
    /// `.standardizedFileURL` would otherwise happily normalize its way out of the sandbox.
    /// Spec item 7.
    private static func resolvedDestination(for entryPath: String, in destination: URL) throws -> URL {
        guard !entryPath.isEmpty, !entryPath.hasPrefix("/") else {
            throw ZIPError(userFacingMessage: "This archive contains an unsafe file path.", technicalDetail: entryPath)
        }
        let candidate = destination.appendingPathComponent(entryPath).standardizedFileURL
        let destinationPath = destination.path.hasSuffix("/") ? destination.path : destination.path + "/"
        guard candidate.path.hasPrefix(destinationPath) else {
            throw ZIPError(userFacingMessage: "This archive contains an unsafe file path.", technicalDetail: entryPath)
        }
        return candidate
    }

    private static func fileSize(of handle: FileHandle) throws -> UInt64 {
        let offset = try handle.seekToEnd()
        return offset
    }
}
