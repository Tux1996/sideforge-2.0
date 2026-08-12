import Foundation

/// Extracts an app's entitlements from its embedded code signature — spec item 10. Parses the
/// `LC_CODE_SIGNATURE` blob's `CS_SuperBlob` structure (found via `MachOInspector.inspect`) to
/// locate the entitlements sub-blob, then decodes its embedded XML plist. Every code-signature
/// blob field is big-endian — confirmed by the vendored Zsign header's own `CS_SuperBlob`/
/// `CS_CodeDirectory` layout and its `signing.cpp` writing them with `appendBE32`; see
/// `MachOLoadCommands.swift`'s doc comment for where this format knowledge comes from (an
/// independent reimplementation against the public format, since `GuardKit` cannot depend on
/// `SigningKit`).
///
/// Returns `nil` — not an error — when a binary has no entitlements blob at all, which is a
/// completely normal, common case (unsigned or ad-hoc-signed-without-entitlements binaries), not
/// a failure worth surfacing as one.
public enum EntitlementsExtractor {
    private static let embeddedSignatureMagic: UInt32 = 0xFADE_0CC0
    private static let embeddedEntitlementsMagic: UInt32 = 0xFADE_7171
    private static let entitlementsSlotType: UInt32 = 5

    public static func extractEntitlements(fromExecutableAt url: URL) -> [String: String]? {
        guard
            let info = MachOInspector.inspect(executableAt: url),
            let signatureRange = info.codeSignatureRange,
            let handle = try? FileHandle(forReadingFrom: url)
        else { return nil }
        defer { try? handle.close() }

        // `codeSignatureRange.offset` is relative to the start of the (first) Mach-O slice —
        // for the thin, non-fat binaries this parser handles today, that's file offset 0.
        guard
            (try? handle.seek(toOffset: UInt64(signatureRange.offset))) != nil,
            let superBlobHeader = try? handle.read(upToCount: 12), superBlobHeader.count == 12,
            MachOInspector.readUInt32(superBlobHeader, at: 0, bigEndian: true) == embeddedSignatureMagic
        else { return nil }

        let blobCount = Int(MachOInspector.readUInt32(superBlobHeader, at: 8, bigEndian: true))
        guard blobCount > 0, blobCount <= 64 else { return nil } // sanity bound

        guard let indexData = try? handle.read(upToCount: blobCount * 8), indexData.count == blobCount * 8 else {
            return nil
        }

        for index in 0..<blobCount {
            let base = index * 8
            guard MachOInspector.readUInt32(indexData, at: base, bigEndian: true) == entitlementsSlotType else {
                continue
            }
            let blobOffset = MachOInspector.readUInt32(indexData, at: base + 4, bigEndian: true)
            return readEntitlementsBlob(
                handle: handle,
                superBlobOffset: UInt64(signatureRange.offset),
                blobOffset: blobOffset
            )
        }

        return nil
    }

    private static func readEntitlementsBlob(handle: FileHandle, superBlobOffset: UInt64, blobOffset: UInt32) -> [String: String]? {
        guard
            (try? handle.seek(toOffset: superBlobOffset + UInt64(blobOffset))) != nil,
            let blobHeader = try? handle.read(upToCount: 8), blobHeader.count == 8
        else { return nil }

        let magic = MachOInspector.readUInt32(blobHeader, at: 0, bigEndian: true)
        // A CS_GenericBlob's `length` includes its own 8-byte header.
        let length = Int(MachOInspector.readUInt32(blobHeader, at: 4, bigEndian: true))
        guard magic == embeddedEntitlementsMagic, length > 8, length <= 4_000_000 else { return nil }

        guard let plistData = try? handle.read(upToCount: length - 8), plistData.count == length - 8 else {
            return nil
        }
        guard let plist = try? PropertyListSerialization.propertyList(from: plistData, format: nil) as? [String: Any] else {
            return nil
        }
        return stringify(plist)
    }

    private static func stringify(_ plist: [String: Any]) -> [String: String] {
        var result: [String: String] = [:]
        for (key, value) in plist {
            result[key] = stringifyValue(value)
        }
        return result
    }

    private static func stringifyValue(_ value: Any) -> String {
        switch value {
        case let string as String: string
        case let bool as Bool: bool ? "true" : "false"
        case let number as NSNumber: number.stringValue
        case let array as [Any]: array.map(stringifyValue).joined(separator: ", ")
        default: String(describing: value)
        }
    }
}
