import CryptoKit
import Foundation

/// Verifies a Sideforge Source's signature against a trust-on-first-use publisher key the user
/// already pasted in when adding the source (see `CatalogSource.publisherPublicKeyBase64`'s doc
/// comment for why this isn't auto-fetched from the same host being verified).
public enum SideforgeSourceVerifier {
    public enum Result: Sendable, Equatable {
        /// The signature matched the stored key.
        case verified
        /// No key is stored for this source, or the feed didn't serve a signature to check —
        /// nothing to verify against, not a failure.
        case missing
        /// A signature was present and a key is stored, but they don't match.
        case invalid
    }

    public static func verify(feedBytes: Data, signatureBase64: String?, publicKeyBase64: String?) -> Result {
        guard let publicKeyBase64, let signatureBase64,
              let publicKeyData = Data(base64Encoded: publicKeyBase64),
              let signatureData = Data(base64Encoded: signatureBase64),
              let publicKey = try? Curve25519.Signing.PublicKey(rawRepresentation: publicKeyData)
        else {
            return .missing
        }
        return publicKey.isValidSignature(signatureData, for: feedBytes) ? .verified : .invalid
    }
}
