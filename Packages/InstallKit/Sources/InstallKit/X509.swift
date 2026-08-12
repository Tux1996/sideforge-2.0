import Foundation

/// Builds the specific, minimal X.509v3 certificate shape `CertificateAuthority` needs — a
/// self-signed EC P-256 root CA, and a leaf server certificate it signs. Not a general X.509
/// encoder: exactly the fields and extensions a local TLS server certificate needs
/// (basicConstraints, keyUsage, subjectAltName, subject/authority key identifiers) and nothing
/// else.
enum X509 {
    private enum OID {
        static let commonName = "2.5.4.3"
        static let ecPublicKey = "1.2.840.10045.2.1"
        static let prime256v1 = "1.2.840.10045.3.1.7"
        static let ecdsaWithSHA256 = "1.2.840.10045.4.3.2"
        static let basicConstraints = "2.5.29.19"
        static let keyUsage = "2.5.29.15"
        static let extKeyUsage = "2.5.29.37"
        static let serverAuth = "1.3.6.1.5.5.7.3.1"
        static let subjectAltName = "2.5.29.17"
        static let subjectKeyIdentifier = "2.5.29.14"
        static let authorityKeyIdentifier = "2.5.29.35"
    }

    /// Builds the TBSCertificate (everything except the outer signature) for either the CA
    /// itself (`isCA: true`, `authorityKeyID: nil` — self-signed) or a leaf it issues
    /// (`isCA: false`, `authorityKeyID` = the CA's own subject key identifier, `subjectAltName`
    /// set so TLS hostname verification — which ignores CN — actually succeeds).
    static func buildTBSCertificate(
        serialNumber: Int,
        issuerCommonName: String,
        subjectCommonName: String,
        notBefore: Date,
        notAfter: Date,
        subjectPublicKeyRawPoint: [UInt8],
        isCA: Bool,
        subjectKeyID: [UInt8],
        authorityKeyID: [UInt8]?,
        subjectAltName: (ipv4: [UInt8], dnsName: String)?
    ) -> [UInt8] {
        var extensions: [[UInt8]] = [
            makeExtension(oid: OID.basicConstraints, critical: true, innerDER: basicConstraintsValue(isCA: isCA)),
            makeExtension(oid: OID.keyUsage, critical: true, innerDER: keyUsageValue(isCA: isCA)),
            makeExtension(oid: OID.subjectKeyIdentifier, critical: false, innerDER: DER.octetString(subjectKeyID)),
        ]
        if let authorityKeyID {
            extensions.append(
                makeExtension(
                    oid: OID.authorityKeyIdentifier,
                    critical: false,
                    innerDER: authorityKeyIdentifierValue(caSubjectKeyID: authorityKeyID)
                )
            )
        }
        if let subjectAltName {
            extensions.append(
                makeExtension(
                    oid: OID.subjectAltName,
                    critical: false,
                    innerDER: subjectAltNameValue(ipv4: subjectAltName.ipv4, dnsName: subjectAltName.dnsName)
                )
            )
            extensions.append(makeExtension(oid: OID.extKeyUsage, critical: false, innerDER: extKeyUsageServerAuthValue()))
        }

        return DER.sequence([
            DER.explicitTag(0, DER.integer(2)), // version: v3
            DER.integer(serialNumber),
            algorithmIdentifierECDSASHA256(),
            rdnName(commonName: issuerCommonName),
            DER.sequence([DER.utcTime(notBefore), DER.utcTime(notAfter)]),
            rdnName(commonName: subjectCommonName),
            subjectPublicKeyInfo(rawECPoint: subjectPublicKeyRawPoint),
            DER.explicitTag(3, DER.sequence(extensions)),
        ])
    }

    /// Wraps a TBSCertificate with the (repeated, per X.509's own redundant structure)
    /// signature algorithm and the actual signature bytes. `signature` is expected to already
    /// be in DER `SEQUENCE { r INTEGER, s INTEGER }` form — exactly what
    /// `SecKeyCreateSignature(..., .ecdsaSignatureMessageX962SHA256, ...)` produces, named for
    /// ANSI X9.62's DER signature encoding.
    static func buildCertificate(tbs: [UInt8], signature: [UInt8]) -> Data {
        Data(
            DER.sequence([
                tbs,
                algorithmIdentifierECDSASHA256(),
                DER.bitString(signature),
            ])
        )
    }

    // MARK: - Building blocks

    private static func rdnName(commonName: String) -> [UInt8] {
        DER.sequence([
            DER.set([
                DER.sequence([
                    DER.objectIdentifier(OID.commonName),
                    DER.utf8String(commonName),
                ])
            ])
        ])
    }

    private static func algorithmIdentifierECPublicKey() -> [UInt8] {
        DER.sequence([
            DER.objectIdentifier(OID.ecPublicKey),
            DER.objectIdentifier(OID.prime256v1),
        ])
    }

    /// `ecdsa-with-SHA256`'s `AlgorithmIdentifier` has no `parameters` field at all — absent,
    /// not `NULL` (unlike RSA's signature algorithms) — per RFC 5758.
    private static func algorithmIdentifierECDSASHA256() -> [UInt8] {
        DER.sequence([DER.objectIdentifier(OID.ecdsaWithSHA256)])
    }

    private static func subjectPublicKeyInfo(rawECPoint: [UInt8]) -> [UInt8] {
        DER.sequence([
            algorithmIdentifierECPublicKey(),
            DER.bitString(rawECPoint),
        ])
    }

    private static func makeExtension(oid: String, critical: Bool, innerDER: [UInt8]) -> [UInt8] {
        var elements: [[UInt8]] = [DER.objectIdentifier(oid)]
        if critical { elements.append(DER.boolean(true)) }
        elements.append(DER.octetString(innerDER))
        return DER.sequence(elements)
    }

    private static func basicConstraintsValue(isCA: Bool) -> [UInt8] {
        isCA ? DER.sequence([DER.boolean(true)]) : DER.sequence([])
    }

    /// `KeyUsage ::= BIT STRING`, bit 0 = digitalSignature ... bit 5 = keyCertSign, bit 6 =
    /// cRLSign (MSB-first within each byte). The CA needs `keyCertSign`+`cRLSign`; the leaf only
    /// needs `digitalSignature` (this is an ECDSA cert used for TLS server auth via ECDHE, not
    /// RSA key transport, so `keyEncipherment` doesn't apply).
    private static func keyUsageValue(isCA: Bool) -> [UInt8] {
        isCA ? DER.bitString([0x06], unusedBits: 1) : DER.bitString([0x80], unusedBits: 7)
    }

    private static func extKeyUsageServerAuthValue() -> [UInt8] {
        DER.sequence([DER.objectIdentifier(OID.serverAuth)])
    }

    /// `GeneralNames ::= SEQUENCE OF GeneralName` — `iPAddress [7]` and `dNSName [2]` are both
    /// IMPLICIT primitive choices. Modern TLS clients (including iOS) require SAN for hostname
    /// verification and ignore the Subject CN, so this is not optional.
    private static func subjectAltNameValue(ipv4: [UInt8], dnsName: String) -> [UInt8] {
        DER.sequence([
            DER.implicitTag(7, constructed: false, contentBytes: ipv4),
            DER.implicitTag(2, constructed: false, contentBytes: [UInt8](dnsName.utf8)),
        ])
    }

    /// `AuthorityKeyIdentifier ::= SEQUENCE { keyIdentifier [0] IMPLICIT OCTET STRING OPTIONAL, ... }`
    private static func authorityKeyIdentifierValue(caSubjectKeyID: [UInt8]) -> [UInt8] {
        DER.sequence([DER.implicitTag(0, constructed: false, contentBytes: caSubjectKeyID)])
    }
}
