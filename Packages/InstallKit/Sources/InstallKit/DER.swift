import Foundation

/// Minimal ASN.1 DER encoding — just the primitives `CertificateAuthority` needs to hand-build
/// an X.509 certificate. Apple ships no certificate-authority/signing API on iOS
/// (`SecCertificateCreateWithData` only *parses* an existing DER certificate), so this exists to
/// fill that gap. Not a general-purpose ASN.1 library — no decoder, no types beyond what a
/// minimal self-signed EC certificate actually uses.
enum DER {
    static let tagBoolean: UInt8 = 0x01
    static let tagInteger: UInt8 = 0x02
    static let tagBitString: UInt8 = 0x03
    static let tagOctetString: UInt8 = 0x04
    static let tagNull: UInt8 = 0x05
    static let tagObjectIdentifier: UInt8 = 0x06
    static let tagUTF8String: UInt8 = 0x0C
    static let tagSequence: UInt8 = 0x30
    static let tagSet: UInt8 = 0x31

    static func length(_ length: Int) -> [UInt8] {
        if length < 0x80 {
            return [UInt8(length)]
        }
        var bytes: [UInt8] = []
        var value = length
        while value > 0 {
            bytes.insert(UInt8(value & 0xFF), at: 0)
            value >>= 8
        }
        return [UInt8(0x80 | bytes.count)] + bytes
    }

    static func tlv(tag: UInt8, content: [UInt8]) -> [UInt8] {
        [tag] + length(content.count) + content
    }

    static func sequence(_ elements: [[UInt8]]) -> [UInt8] {
        tlv(tag: tagSequence, content: elements.flatMap { $0 })
    }

    /// DER requires SET OF elements sorted by their encoding; every use here is a single-element
    /// RDN attribute set, so ordering never actually matters.
    static func set(_ elements: [[UInt8]]) -> [UInt8] {
        tlv(tag: tagSet, content: elements.flatMap { $0 })
    }

    static func integer(bytes: [UInt8]) -> [UInt8] {
        var b = bytes
        while b.count > 1, b[0] == 0, (b[1] & 0x80) == 0 {
            b.removeFirst()
        }
        if let first = b.first, first & 0x80 != 0 {
            b.insert(0, at: 0)
        }
        if b.isEmpty { b = [0] }
        return tlv(tag: tagInteger, content: b)
    }

    static func integer(_ value: Int) -> [UInt8] {
        precondition(value >= 0, "only non-negative serial numbers/version tags are needed here")
        var v = value
        var bytes: [UInt8] = []
        repeat {
            bytes.insert(UInt8(v & 0xFF), at: 0)
            v >>= 8
        } while v != 0
        return integer(bytes: bytes)
    }

    static func boolean(_ value: Bool) -> [UInt8] {
        tlv(tag: tagBoolean, content: [value ? 0xFF : 0x00])
    }

    static func bitString(_ bytes: [UInt8], unusedBits: UInt8 = 0) -> [UInt8] {
        tlv(tag: tagBitString, content: [unusedBits] + bytes)
    }

    static func octetString(_ bytes: [UInt8]) -> [UInt8] {
        tlv(tag: tagOctetString, content: bytes)
    }

    static func null() -> [UInt8] {
        [tagNull, 0x00]
    }

    static func objectIdentifier(_ dottedString: String) -> [UInt8] {
        let components = dottedString.split(separator: ".").compactMap { UInt64($0) }
        precondition(components.count >= 2, "OID needs at least two components")
        var bytes: [UInt8] = [UInt8(components[0] * 40 + components[1])]
        for component in components.dropFirst(2) {
            bytes += base128(component)
        }
        return tlv(tag: tagObjectIdentifier, content: bytes)
    }

    private static func base128(_ value: UInt64) -> [UInt8] {
        var bytes = [UInt8(value & 0x7F)]
        var v = value >> 7
        while v > 0 {
            bytes.insert(UInt8((v & 0x7F) | 0x80), at: 0)
            v >>= 7
        }
        return bytes
    }

    static func utf8String(_ string: String) -> [UInt8] {
        tlv(tag: tagUTF8String, content: [UInt8](string.utf8))
    }

    /// `UTCTime` (`YYMMDDHHmmssZ`) — valid for any date in 1950–2049, which covers every
    /// certificate this generates (short-lived leaf, long-lived-but-not-that-long-lived CA).
    static func utcTime(_ date: Date) -> [UInt8] {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyMMddHHmmss'Z'"
        formatter.timeZone = TimeZone(identifier: "UTC")
        formatter.locale = Locale(identifier: "en_US_POSIX")
        return tlv(tag: 0x17, content: [UInt8](formatter.string(from: date).utf8))
    }

    /// `[n] EXPLICIT` — wraps an already-complete TLV in a constructed context-specific tag.
    static func explicitTag(_ number: UInt8, _ content: [UInt8]) -> [UInt8] {
        tlv(tag: 0xA0 | number, content: content)
    }

    /// `[n] IMPLICIT` — replaces what would be the tag byte, keeping the same content. Used for
    /// `GeneralName`'s IMPLICIT choices in `subjectAltName`.
    static func implicitTag(_ number: UInt8, constructed: Bool, contentBytes: [UInt8]) -> [UInt8] {
        let tag: UInt8 = (constructed ? 0xA0 : 0x80) | number
        return tlv(tag: tag, content: contentBytes)
    }
}
