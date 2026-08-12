import Foundation
import VaultKit

/// The signing-flow view onto `VaultKit.CertificateVault`'s certificates — picking a sensible
/// default for Basic Signing Mode (spec item 23: "Sideforge should intelligently choose
/// sensible defaults"), and exposing the full list for Advanced Mode.
public protocol CertificateManager: Sendable {
    func availableCertificates() async throws -> [SigningCertificate]
    /// The certificate Basic Signing Mode should preselect: the most-recently-added,
    /// non-expired certificate, or `nil` if none qualify.
    func defaultCertificate() async throws -> SigningCertificate?
}

/// Default policy: newest non-expired certificate wins; if all are expired, the newest expired
/// one is still returned so the UI can show *something* with an expiration warning rather than
/// a dead end.
public struct DefaultCertificateManager: CertificateManager {
    private let vault: CertificateVault

    public init(vault: CertificateVault) {
        self.vault = vault
    }

    public func availableCertificates() async throws -> [SigningCertificate] {
        try await vault.certificates()
    }

    public func defaultCertificate() async throws -> SigningCertificate? {
        let certificates = try await vault.certificates()
        if let newestValid = certificates.filter({ !$0.isExpired }).max(by: expirationOrdering) {
            return newestValid
        }
        return certificates.max(by: expirationOrdering)
    }

    private func expirationOrdering(_ lhs: SigningCertificate, _ rhs: SigningCertificate) -> Bool {
        (lhs.expirationDate ?? .distantPast) < (rhs.expirationDate ?? .distantPast)
    }
}
