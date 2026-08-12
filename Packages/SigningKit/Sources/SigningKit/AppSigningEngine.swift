import Foundation

/// The only thing the rest of Sideforge knows about signing. `ZsignSigningEngine` is the
/// concrete implementation today; swapping in a different signing engine later means writing a
/// new conformance here — nothing above this layer changes. See ARCHITECTURE.md.
public protocol AppSigningEngine: Sendable {
    func sign(application: URL, configuration: SigningConfiguration) async throws -> SigningResult
    func verify(application: URL) async throws -> SignatureVerification
}
