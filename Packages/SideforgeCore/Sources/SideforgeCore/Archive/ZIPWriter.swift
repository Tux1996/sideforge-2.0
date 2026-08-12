import Compression
import Foundation

/// Writes ZIP archives — the write half of `ZIPReader`. `SigningPipeline`'s repackage step uses
/// this to turn a signed `.app` bundle back into a `.ipa`. Deflates each file, falling back to
/// Store when compression doesn't actually help (tiny or already-compressed files), so no entry
/// is ever written larger than its source.
public enum ZIPWriter {
    private static let localFileHeaderSignature: UInt32 = 0x0403_4B50
    private static let centralDirectorySignature: UInt32 = 0x0201_4B50
    private static let endOfCentralDirectorySignature: UInt32 = 0x0605_4B50

    /// DOS date for 1980-01-01 — the format's epoch. Sideforge doesn't need real modification
    /// times to round-trip correctly through signing, so every entry uses this fixed value
    /// rather than tracking real timestamps.
    private static let fixedDOSDate: UInt16 = 0x0021
    private static let fixedDOSTime: UInt16 = 0x0000

    private struct PendingEntry {
        let path: String
        let crc32: UInt32
        let compressedSize: UInt32
        let uncompressedSize: UInt32
        let compressionMethod: UInt16
        let isExecutable: Bool
        let localHeaderOffset: UInt32
    }

    /// Writes every regular file under `directory` (recursively) into a new archive at
    /// `destinationZipURL`, with paths relative to `directory` using `/` separators. Empty
    /// directories aren't preserved — a signed `.app` bundle never depends on one existing.
    public static func write(directory: URL, to destinationZipURL: URL) throws {
        guard FileManager.default.createFile(atPath: destinationZipURL.path, contents: nil) else {
            throw ZIPError(userFacingMessage: "Couldn't create the archive file.", technicalDetail: destinationZipURL.path)
        }
        guard let output = FileHandle(forWritingAtPath: destinationZipURL.path) else {
            throw ZIPError(userFacingMessage: "Couldn't open the archive file for writing.", technicalDetail: destinationZipURL.path)
        }
        defer { try? output.close() }

        let files = try enumerateFiles(in: directory)
        var pendingEntries: [PendingEntry] = []
        var currentOffset: UInt32 = 0

        for fileURL in files {
            let path = relativePath(of: fileURL, in: directory)
            let data = try Data(contentsOf: fileURL)
            let isExecutable = FileManager.default.isExecutableFile(atPath: fileURL.path)
            let crc = CRC32.checksum(data)
            let (payload, method) = compress(data)

            var header = localFileHeaderSignature.littleEndianBytes
            header += UInt16(20).littleEndianBytes // version needed to extract: 2.0
            header += UInt16(0).littleEndianBytes // general purpose flag
            header += method.littleEndianBytes
            header += fixedDOSTime.littleEndianBytes
            header += fixedDOSDate.littleEndianBytes
            header += crc.littleEndianBytes
            header += UInt32(payload.count).littleEndianBytes
            header += UInt32(data.count).littleEndianBytes
            let pathData = Data(path.utf8)
            header += UInt16(pathData.count).littleEndianBytes
            header += UInt16(0).littleEndianBytes // extra field length

            output.write(Data(header))
            output.write(pathData)
            output.write(payload)

            pendingEntries.append(
                PendingEntry(
                    path: path,
                    crc32: crc,
                    compressedSize: UInt32(payload.count),
                    uncompressedSize: UInt32(data.count),
                    compressionMethod: method,
                    isExecutable: isExecutable,
                    localHeaderOffset: currentOffset
                )
            )
            currentOffset += UInt32(header.count) + UInt32(pathData.count) + UInt32(payload.count)
        }

        let centralDirectoryStart = currentOffset
        for entry in pendingEntries {
            let pathData = Data(entry.path.utf8)
            var record = centralDirectorySignature.littleEndianBytes
            record += UInt16((UInt16(3) << 8) | 20).littleEndianBytes // version made by: Unix, spec 2.0
            record += UInt16(20).littleEndianBytes // version needed
            record += UInt16(0).littleEndianBytes // general purpose flag
            record += entry.compressionMethod.littleEndianBytes
            record += fixedDOSTime.littleEndianBytes
            record += fixedDOSDate.littleEndianBytes
            record += entry.crc32.littleEndianBytes
            record += entry.compressedSize.littleEndianBytes
            record += entry.uncompressedSize.littleEndianBytes
            record += UInt16(pathData.count).littleEndianBytes
            record += UInt16(0).littleEndianBytes // extra field length
            record += UInt16(0).littleEndianBytes // comment length
            record += UInt16(0).littleEndianBytes // disk number start
            record += UInt16(0).littleEndianBytes // internal file attributes
            let unixMode: UInt32 = (entry.isExecutable ? 0o100755 : 0o100644)
            record += (unixMode << 16).littleEndianBytes // external file attributes
            record += entry.localHeaderOffset.littleEndianBytes

            output.write(Data(record))
            output.write(pathData)
            currentOffset += UInt32(record.count) + UInt32(pathData.count)
        }
        let centralDirectorySize = currentOffset - centralDirectoryStart

        var eocd = endOfCentralDirectorySignature.littleEndianBytes
        eocd += UInt16(0).littleEndianBytes // number of this disk
        eocd += UInt16(0).littleEndianBytes // disk where CD starts
        eocd += UInt16(pendingEntries.count).littleEndianBytes // CD records on this disk
        eocd += UInt16(pendingEntries.count).littleEndianBytes // total CD records
        eocd += centralDirectorySize.littleEndianBytes
        eocd += centralDirectoryStart.littleEndianBytes
        eocd += UInt16(0).littleEndianBytes // comment length
        output.write(Data(eocd))
    }

    private static func compress(_ data: Data) -> (payload: Data, method: UInt16) {
        guard !data.isEmpty else { return (data, 0) }

        let capacity = data.count + max(64, data.count / 8)
        var compressed = Data(count: capacity)
        let writtenCount = compressed.withUnsafeMutableBytes { outBuffer -> Int in
            data.withUnsafeBytes { inBuffer -> Int in
                guard
                    let outBase = outBuffer.bindMemory(to: UInt8.self).baseAddress,
                    let inBase = inBuffer.bindMemory(to: UInt8.self).baseAddress
                else { return 0 }
                return compression_encode_buffer(outBase, capacity, inBase, data.count, nil, COMPRESSION_ZLIB)
            }
        }

        guard writtenCount > 0, writtenCount < data.count else {
            return (data, 0) // store — compression failed or didn't help
        }
        return (compressed.prefix(writtenCount), 8)
    }

    private static func enumerateFiles(in directory: URL) throws -> [URL] {
        guard let enumerator = FileManager.default.enumerator(
            at: directory,
            includingPropertiesForKeys: [.isRegularFileKey],
            options: [.skipsHiddenFiles]
        ) else {
            throw ZIPError(userFacingMessage: "Couldn't read the folder to archive.", technicalDetail: directory.path)
        }

        var files: [URL] = []
        for case let url as URL in enumerator {
            let values = try url.resourceValues(forKeys: [.isRegularFileKey])
            if values.isRegularFile == true {
                files.append(url)
            }
        }
        // Deterministic order — makes output byte-for-byte reproducible for identical inputs,
        // which is what the round-trip test relies on.
        return files.sorted { $0.path < $1.path }
    }

    private static func relativePath(of fileURL: URL, in directory: URL) -> String {
        let base = directory.standardizedFileURL.path
        var filePath = fileURL.standardizedFileURL.path
        if filePath.hasPrefix(base) {
            filePath.removeFirst(base.count)
        }
        return filePath.hasPrefix("/") ? String(filePath.dropFirst()) : filePath
    }
}
