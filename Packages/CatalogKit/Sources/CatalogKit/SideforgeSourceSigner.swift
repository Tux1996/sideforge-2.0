import CryptoKit
import Foundation

/// Signs a Sideforge Source feed — a maintainer-only tool, never called by the app at runtime
/// (the app only ever verifies, via `SideforgeSourceVerifier`). Uses `CryptoKit.Curve25519
/// .Signing` — native, no third-party dependency, already used elsewhere in this codebase for
/// other asymmetric crypto (`InstallKit.CertificateAuthority`'s EC P-256 work).
///
/// Signs the **raw fetched feed bytes** exactly as a client receives them, not a re-serialized
/// or field-blanked version of the JSON. Blanking a `signature` field inside the document before
/// signing would require brace-depth-aware scanning to avoid corrupting on a coincidentally-
/// named nested field — real, easy-to-get-subtly-wrong parsing for no real security benefit over
/// simply signing everything and delivering the signature as a sibling resource instead (see
/// `SideforgeSourceVerifier`).
public enum SideforgeSourceSigner {
    public static func sign(feedBytes: Data, privateKey: Curve25519.Signing.PrivateKey) throws -> String {
        try privateKey.signature(for: feedBytes).base64EncodedString()
    }
}
