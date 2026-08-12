import CryptoKit
import Foundation
import Testing

@testable import CatalogKit

struct SideforgeSourceSignerVerifierTests {
    @Test func validSignatureVerifies() throws {
        let privateKey = Curve25519.Signing.PrivateKey()
        let feedBytes = Data(#"{"schemaVersion":1,"apps":[]}"#.utf8)

        let signatureBase64 = try SideforgeSourceSigner.sign(feedBytes: feedBytes, privateKey: privateKey)
        let result = SideforgeSourceVerifier.verify(
            feedBytes: feedBytes,
            signatureBase64: signatureBase64,
            publicKeyBase64: privateKey.publicKey.rawRepresentation.base64EncodedString()
        )

        #expect(result == .verified)
    }

    @Test func tamperedByteFailsVerification() throws {
        let privateKey = Curve25519.Signing.PrivateKey()
        let feedBytes = Data(#"{"schemaVersion":1,"apps":[]}"#.utf8)
        let signatureBase64 = try SideforgeSourceSigner.sign(feedBytes: feedBytes, privateKey: privateKey)

        let tamperedBytes = Data(#"{"schemaVersion":2,"apps":[]}"#.utf8)
        let result = SideforgeSourceVerifier.verify(
            feedBytes: tamperedBytes,
            signatureBase64: signatureBase64,
            publicKeyBase64: privateKey.publicKey.rawRepresentation.base64EncodedString()
        )

        #expect(result == .invalid)
    }

    @Test func wrongKeyFailsVerification() throws {
        let signingKey = Curve25519.Signing.PrivateKey()
        let otherKey = Curve25519.Signing.PrivateKey()
        let feedBytes = Data("hello".utf8)
        let signatureBase64 = try SideforgeSourceSigner.sign(feedBytes: feedBytes, privateKey: signingKey)

        let result = SideforgeSourceVerifier.verify(
            feedBytes: feedBytes,
            signatureBase64: signatureBase64,
            publicKeyBase64: otherKey.publicKey.rawRepresentation.base64EncodedString()
        )

        #expect(result == .invalid)
    }

    @Test func missingKeyOrSignatureIsMissingNotInvalid() {
        let feedBytes = Data("hello".utf8)
        #expect(SideforgeSourceVerifier.verify(feedBytes: feedBytes, signatureBase64: nil, publicKeyBase64: "irrelevant") == .missing)
        #expect(SideforgeSourceVerifier.verify(feedBytes: feedBytes, signatureBase64: "irrelevant", publicKeyBase64: nil) == .missing)
    }
}
