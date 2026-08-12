import CryptoKit
import Foundation
import Security
import SideforgeCore

/// What `LocalHTTPSServer` needs to terminate TLS: the CA certificate (so it can be exported
/// into a trust profile) and a `SecIdentity` for the leaf (cert + matching private key, bound
/// together by the Keychain — the only public, non-PKCS12 way to construct one on iOS).
/// `SecIdentity`/`Data` are safe to share across tasks read-only; Security framework's CF types
/// aren't annotated `Sendable` in the SDK, hence `@unchecked`.
public struct InstallMaterials: @unchecked Sendable {
    public let caCertificateDER: Data
    public let leafIdentity: SecIdentity
}

/// Generates (once) and persists Sideforge's own local certificate authority — the piece that
/// makes `itms-services://`'s HTTPS requirement satisfiable without depending on a third-party
/// shared certificate (see ARCHITECTURE.md for the full reasoning). Apple ships no
/// certificate-authority/signing API on iOS — `SecCertificateCreateWithData` only *parses* an
/// existing DER certificate — so the certificates themselves are hand-built DER (`DER.swift`)
/// signed with a real, on-device-generated EC P-256 key via `SecKeyCreateSignature`.
///
/// The CA is valid 10 years and lives entirely in this device's Keychain; nothing here depends
/// on any external service.
public struct CertificateAuthority: Sendable {
    public struct Failure: SideforgeError {
        public let userFacingMessage: String
        public let technicalDetail: String?
    }

    private let caKeyTag: Data
    private let leafKeyTag: Data
    private let caLabel: String
    private let leafLabel: String

    public init(tagPrefix: String = "com.sideforge.app.install") {
        self.caKeyTag = Data((tagPrefix + ".ca-key").utf8)
        self.leafKeyTag = Data((tagPrefix + ".leaf-key").utf8)
        self.caLabel = tagPrefix + ".ca-cert"
        self.leafLabel = tagPrefix + ".leaf-cert"
    }

    /// Reuses the existing CA if this device already has one (Keychain-persisted across
    /// launches — generation only ever needs to happen once, so the user is never asked to
    /// reinstall the trust profile), but always mints a *fresh* leaf certificate signed by it.
    /// Leaf regeneration is cheap (one EC keygen + one signature, no user interaction) and
    /// necessary: Apple enforces a maximum ~398-day validity period for TLS leaf certificates
    /// (confirmed empirically — see `regenerateLeaf`'s doc comment), so a leaf can't simply
    /// share the CA's 10-year lifetime the way it might seem to at first.
    public func loadOrCreateMaterials() throws -> InstallMaterials {
        let (caPrivateKey, caCertDER) = try ensureCA()
        let leafIdentity = try regenerateLeaf(caPrivateKey: caPrivateKey)
        return InstallMaterials(caCertificateDER: caCertDER, leafIdentity: leafIdentity)
    }

    /// Returns just the CA certificate, without touching the leaf. Unlike
    /// `loadOrCreateMaterials()`, safe to call repeatedly (e.g. to preview the trust profile)
    /// even while a leaf identity handed out by an earlier call is still in active use — calling
    /// `loadOrCreateMaterials()` again would regenerate and delete that leaf out from under it.
    public func loadOrCreateCACertificate() throws -> Data {
        try ensureCA().certificateDER
    }

    /// Removes every Keychain item this type owns. Exposed for tests; real callers have no
    /// reason to ever throw away a perfectly good 10-year certificate.
    public func deleteExistingMaterials() {
        SecItemDelete([kSecClass: kSecClassKey, kSecAttrApplicationTag: caKeyTag] as CFDictionary)
        SecItemDelete([kSecClass: kSecClassKey, kSecAttrApplicationTag: leafKeyTag] as CFDictionary)
        SecItemDelete([kSecClass: kSecClassCertificate, kSecAttrLabel: caLabel] as CFDictionary)
        SecItemDelete([kSecClass: kSecClassCertificate, kSecAttrLabel: leafLabel] as CFDictionary)
    }

    /// Distinctive and unique per `CertificateAuthority` instance (via `tagPrefix`) — doubles as
    /// the search key `queryIdentity(subjectCommonName:)` uses to find *this* identity among
    /// every identity the Keychain holds, since identity search by key/cert attribute tags
    /// proved unreliable (see `queryIdentity`'s doc comment).
    private var caSubjectCommonName: String { caLabel }
    private var leafSubjectCommonName: String { leafLabel }

    // MARK: - CA (persisted, reused across launches)

    private func ensureCA() throws -> (privateKey: SecKey, certificateDER: Data) {
        if
            let caIdentity = try queryIdentity(subjectCommonName: caSubjectCommonName),
            let existing = try? existingCAKeyAndCertificate(from: caIdentity)
        {
            return existing
        }
        return try generateCA()
    }

    private func existingCAKeyAndCertificate(from identity: SecIdentity) throws -> (privateKey: SecKey, certificateDER: Data) {
        var certificateRef: SecCertificate?
        guard
            SecIdentityCopyCertificate(identity, &certificateRef) == errSecSuccess,
            let certificate = certificateRef,
            let certificateDER = SecCertificateCopyData(certificate) as Data?
        else {
            throw Failure(userFacingMessage: "Couldn't read the local certificate authority.", technicalDetail: nil)
        }
        var privateKeyRef: SecKey?
        guard SecIdentityCopyPrivateKey(identity, &privateKeyRef) == errSecSuccess, let privateKey = privateKeyRef else {
            throw Failure(userFacingMessage: "Couldn't read the local certificate authority's key.", technicalDetail: nil)
        }
        return (privateKey, certificateDER)
    }

    private func generateCA() throws -> (privateKey: SecKey, certificateDER: Data) {
        SecItemDelete([kSecClass: kSecClassKey, kSecAttrApplicationTag: caKeyTag] as CFDictionary)
        SecItemDelete([kSecClass: kSecClassCertificate, kSecAttrLabel: caLabel] as CFDictionary)

        let caPrivateKey = try generatePrivateKey(tag: caKeyTag)
        let caPublicPoint = try externalRepresentation(of: caPrivateKey)
        let caSKI = Array(Insecure.SHA1.hash(data: Data(caPublicPoint)))

        let notBefore = Date()
        let notAfter = Calendar(identifier: .gregorian).date(byAdding: .year, value: 10, to: notBefore) ?? notBefore

        // X.509 best practice is a random, unpredictable serial number, not a sequential
        // counter — and Keychain's own de-duplication for kSecClassCertificate items keys off
        // (issuer, serial number), not the label, so a fixed serial would collide with any
        // other certificate this same issuer name has ever produced.
        let caTBS = X509.buildTBSCertificate(
            serialNumber: Int.random(in: 1..<Int.max),
            issuerCommonName: caSubjectCommonName,
            subjectCommonName: caSubjectCommonName,
            notBefore: notBefore,
            notAfter: notAfter,
            subjectPublicKeyRawPoint: caPublicPoint,
            isCA: true,
            subjectKeyID: caSKI,
            authorityKeyID: nil,
            subjectAltName: nil
        )
        let caCertDER = X509.buildCertificate(tbs: caTBS, signature: try sign(tbs: caTBS, with: caPrivateKey))
        try addCertificateToKeychain(der: caCertDER, label: caLabel)
        return (caPrivateKey, caCertDER)
    }

    // MARK: - Leaf (regenerated fresh on every call)

    /// The leaf is never persisted/reused across calls — only generated fresh, every time,
    /// signed by the (persisted, reused) CA. Apple enforces a maximum ~398-day validity period
    /// for TLS leaf/server certificates (CA/Browser Forum policy; root CAs are exempt) —
    /// confirmed empirically via a real `SecTrustEvaluateWithError` failure
    /// ("certificate is not standards compliant" / "Certificate exceeds maximum temporal
    /// validity period") when the leaf shared the CA's 10-year validity. Regenerating on every
    /// call sidesteps tracking/detecting leaf expiry entirely (which would hit the same
    /// `kSecOIDX509V1ValidityNotAfter`-unavailable-on-iOS limitation found in
    /// `VaultKit/P12Importer.swift`) — leaf generation is cheap and needs no user interaction,
    /// since it's still signed by the same long-lived, already-trusted CA.
    private func regenerateLeaf(caPrivateKey: SecKey) throws -> SecIdentity {
        SecItemDelete([kSecClass: kSecClassKey, kSecAttrApplicationTag: leafKeyTag] as CFDictionary)
        SecItemDelete([kSecClass: kSecClassCertificate, kSecAttrLabel: leafLabel] as CFDictionary)

        let caPublicPoint = try externalRepresentation(of: caPrivateKey)
        let caSKI = Array(Insecure.SHA1.hash(data: Data(caPublicPoint)))

        let leafPrivateKey = try generatePrivateKey(tag: leafKeyTag)
        let leafPublicPoint = try externalRepresentation(of: leafPrivateKey)
        let leafSKI = Array(Insecure.SHA1.hash(data: Data(leafPublicPoint)))

        let notBefore = Date()
        let notAfter = Calendar(identifier: .gregorian).date(byAdding: .day, value: 365, to: notBefore) ?? notBefore

        let leafTBS = X509.buildTBSCertificate(
            serialNumber: Int.random(in: 1..<Int.max),
            issuerCommonName: caSubjectCommonName,
            subjectCommonName: leafSubjectCommonName,
            notBefore: notBefore,
            notAfter: notAfter,
            subjectPublicKeyRawPoint: leafPublicPoint,
            isCA: false,
            subjectKeyID: leafSKI,
            authorityKeyID: caSKI,
            subjectAltName: (ipv4: [127, 0, 0, 1], dnsName: "localhost")
        )
        let leafCertDER = X509.buildCertificate(tbs: leafTBS, signature: try sign(tbs: leafTBS, with: caPrivateKey))
        try addCertificateToKeychain(der: leafCertDER, label: leafLabel)
        return try queryIdentityAfterStoring(subjectCommonName: leafSubjectCommonName)
    }

    /// Keychain's cert+key → `SecIdentity` pairing isn't always visible to a `kSecClassIdentity`
    /// query made immediately after the certificate's `SecItemAdd` returns — confirmed
    /// empirically under concurrent load (this propagation delay was previously masked by the
    /// incidental pause `generatePrivateKey`'s own retry-with-backoff introduced; serializing key
    /// generation removed that pause and exposed this as a separate, genuine race). A short
    /// retry accounts for that lag; if the identity still isn't there after a few attempts,
    /// something is actually wrong.
    private func queryIdentityAfterStoring(subjectCommonName: String) throws -> SecIdentity {
        for attempt in 0..<5 {
            if let identity = try queryIdentity(subjectCommonName: subjectCommonName) {
                return identity
            }
            if attempt < 4 {
                Thread.sleep(forTimeInterval: 0.05 * Double(attempt + 1))
            }
        }
        throw Failure(
            userFacingMessage: "Couldn't set up the local installer certificate.",
            technicalDetail: "Keychain did not pair the generated leaf certificate with its private key into a SecIdentity"
        )
    }

    // MARK: - Security framework plumbing

    /// Keychain key generation can fail transiently under contention (confirmed empirically:
    /// several concurrent `SecKeyCreateRandomKey` calls reliably produce OSStatus -25300,
    /// "failed to generate CDSA key") — not specific to this code, a general Keychain
    /// characteristic worth being defensive about even outside tests. `keyGenerationLock` keeps
    /// this process from ever making more than one such call at a time (retrying alone wasn't
    /// enough once several test suites started exercising `CertificateAuthority` concurrently —
    /// eliminating the concurrent calls in the first place is more reliable than racing them),
    /// with a short retry-with-backoff still in place underneath for whatever contention comes
    /// from *outside* this process (other apps, the Keychain daemon itself). Plain `NSLock`
    /// rather than `OSAllocatedUnfairLock.withLock` — the latter requires its closure's return
    /// value to be `Sendable`, and `SecKey` isn't.
    private static let keyGenerationLock = NSLock()

    private func generatePrivateKey(tag: Data) throws -> SecKey {
        let attributes: [String: Any] = [
            kSecAttrKeyType as String: kSecAttrKeyTypeECSECPrimeRandom,
            kSecAttrKeySizeInBits as String: 256,
            kSecPrivateKeyAttrs as String: [
                kSecAttrIsPermanent as String: true,
                kSecAttrApplicationTag as String: tag,
            ],
        ]

        Self.keyGenerationLock.lock()
        defer { Self.keyGenerationLock.unlock() }

        var lastError: Unmanaged<CFError>?
        for attempt in 0..<3 {
            var error: Unmanaged<CFError>?
            if let privateKey = SecKeyCreateRandomKey(attributes as CFDictionary, &error) {
                return privateKey
            }
            lastError = error
            if attempt < 2 {
                Thread.sleep(forTimeInterval: 0.15 * Double(attempt + 1))
            }
        }
        throw Failure(
            userFacingMessage: "Couldn't generate a local certificate key.",
            technicalDetail: lastError.map { String(describing: $0.takeRetainedValue()) }
        )
    }

    private func externalRepresentation(of privateKey: SecKey) throws -> [UInt8] {
        guard let publicKey = SecKeyCopyPublicKey(privateKey) else {
            throw Failure(userFacingMessage: "Couldn't derive the certificate's public key.", technicalDetail: nil)
        }
        var error: Unmanaged<CFError>?
        guard let data = SecKeyCopyExternalRepresentation(publicKey, &error) as Data? else {
            throw Failure(
                userFacingMessage: "Couldn't read the certificate's public key.",
                technicalDetail: error.map { String(describing: $0.takeRetainedValue()) }
            )
        }
        return [UInt8](data)
    }

    private func sign(tbs: [UInt8], with privateKey: SecKey) throws -> [UInt8] {
        var error: Unmanaged<CFError>?
        guard let signature = SecKeyCreateSignature(
            privateKey,
            .ecdsaSignatureMessageX962SHA256,
            Data(tbs) as CFData,
            &error
        ) as Data? else {
            throw Failure(
                userFacingMessage: "Couldn't sign the local certificate.",
                technicalDetail: error.map { String(describing: $0.takeRetainedValue()) }
            )
        }
        return [UInt8](signature)
    }

    private func addCertificateToKeychain(der: Data, label: String) throws {
        guard let certificate = SecCertificateCreateWithData(nil, der as CFData) else {
            throw Failure(userFacingMessage: "Generated an invalid certificate.", technicalDetail: nil)
        }
        SecItemDelete([kSecClass: kSecClassCertificate, kSecAttrLabel: label] as CFDictionary)
        let query: [String: Any] = [
            kSecClass as String: kSecClassCertificate,
            kSecValueRef as String: certificate,
            kSecAttrLabel as String: label,
        ]
        let status = SecItemAdd(query as CFDictionary, nil)
        guard status == errSecSuccess else {
            throw Failure(userFacingMessage: "Couldn't store the local certificate.", technicalDetail: "SecItemAdd status \(status)")
        }
    }

    /// Finding *our* identity turned out not to be as simple as querying `kSecClassIdentity`
    /// filtered by a key's `kSecAttrApplicationTag` — confirmed empirically: that query
    /// reliably returned an unrelated pre-existing identity from the keychain (e.g. a real
    /// developer certificate already present) rather than filtering correctly or failing.
    /// Enumerating every identity and matching by its certificate's own subject (which
    /// `caSubjectCommonName`/`leafSubjectCommonName` make unique per `CertificateAuthority`
    /// instance) is what actually works reliably — used for the leaf, and for the CA too, since
    /// the CA also has a matching private key in the Keychain (needed to sign the leaf) and so
    /// is *also* an identity, not just a plain certificate.
    private func queryIdentity(subjectCommonName: String) throws -> SecIdentity? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassIdentity,
            kSecReturnRef as String: true,
            kSecMatchLimit as String: kSecMatchLimitAll,
        ]
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        switch status {
        case errSecSuccess:
            guard let identities = result as? [SecIdentity] else { return nil }
            for identity in identities {
                var certificateRef: SecCertificate?
                guard SecIdentityCopyCertificate(identity, &certificateRef) == errSecSuccess, let certificate = certificateRef else {
                    continue
                }
                if SecCertificateCopySubjectSummary(certificate) as String? == subjectCommonName {
                    return identity
                }
            }
            return nil
        case errSecItemNotFound:
            return nil
        default:
            throw Failure(
                userFacingMessage: "Couldn't read the local certificate identity.",
                technicalDetail: "SecItemCopyMatching status \(status)"
            )
        }
    }
}
