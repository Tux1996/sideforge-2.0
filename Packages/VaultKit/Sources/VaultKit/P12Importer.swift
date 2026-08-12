import Foundation
import Security
import SideforgeCore

/// Metadata read out of a `.p12`/`.pfx` via `SecPKCS12Import`. This only inspects the
/// certificate for display purposes — see `SigningCertificate`'s doc comment for why Sideforge
/// doesn't persist a `SecIdentity` into the system Keychain.
public struct P12CertificateMetadata: Sendable, Hashable {
    public let subjectSummary: String
    public let teamIdentifier: String?
    public let serialNumber: String?
    public let expirationDate: Date?
}

public enum P12Importer {
    public struct Failure: SideforgeError {
        public let userFacingMessage: String
        public let technicalDetail: String?
    }

    public static func readCertificateMetadata(p12Data: Data, password: String) throws -> P12CertificateMetadata {
        let options: [String: Any] = [kSecImportExportPassphrase as String: password]
        var rawItems: CFArray?
        let status = SecPKCS12Import(p12Data as CFData, options as CFDictionary, &rawItems)

        guard status == errSecSuccess else {
            let message = status == errSecAuthFailed
                ? "That password doesn't match this certificate."
                : "Couldn't read this certificate file."
            throw Failure(userFacingMessage: message, technicalDetail: "SecPKCS12Import status \(status)")
        }

        guard
            let items = rawItems as? [[String: Any]],
            let firstItem = items.first,
            let identityRef = firstItem[kSecImportItemIdentity as String]
        else {
            throw Failure(
                userFacingMessage: "This file doesn't contain a signing identity.",
                technicalDetail: "SecPKCS12Import returned no kSecImportItemIdentity"
            )
        }

        // Security framework's documented contract for kSecImportItemIdentity guarantees this
        // is a SecIdentity when SecPKCS12Import succeeds — see the Keychain Services header.
        let identity = identityRef as! SecIdentity

        var certificate: SecCertificate?
        let certStatus = SecIdentityCopyCertificate(identity, &certificate)
        guard certStatus == errSecSuccess, let certificate else {
            throw Failure(
                userFacingMessage: "Couldn't read the certificate inside this signing identity.",
                technicalDetail: "SecIdentityCopyCertificate status \(certStatus)"
            )
        }

        let summary = SecCertificateCopySubjectSummary(certificate) as String? ?? "Unknown Certificate"
        let teamIdentifier = firstItem[kSecImportItemLabel as String] as? String
        let (expirationDate, serialNumber) = readValidityAndSerial(from: certificate)

        return P12CertificateMetadata(
            subjectSummary: summary,
            teamIdentifier: teamIdentifier,
            serialNumber: serialNumber,
            expirationDate: expirationDate
        )
    }

    /// Best-effort — returns `nil` fields rather than throwing, since Sideforge can still show a
    /// usable certificate entry without a serial number or a parsed expiration date.
    ///
    /// `SecCertificateCopyValues` and the named `kSecOIDX509V1*` OID constants used to read a
    /// certificate's validity/serial fields compile and work on macOS but are unavailable to
    /// Swift on iOS in this SDK — confirmed by actually building this target for the iOS
    /// Simulator, not assumed from documentation (Apple's prose claims iOS 10.3+ availability;
    /// the header contract in practice doesn't expose these to Swift on iOS). Real expiration
    /// date/serial number extraction needs a DER/X.509 parse instead of this API on iOS — that's
    /// Phase 2 work (it belongs with `GuardKit`'s Mach-O/plist parsing, which already has to do
    /// its own binary-format parsing without relying on iOS-only convenience APIs). Returning
    /// `nil` here rather than a value obtained a different way on each platform keeps this
    /// function's behavior identical across macOS and iOS in the meantime.
    private static func readValidityAndSerial(from certificate: SecCertificate) -> (expirationDate: Date?, serialNumber: String?) {
        (nil, nil)
    }
}
