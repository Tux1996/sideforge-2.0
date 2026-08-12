import Foundation
import Testing

@testable import VaultKit

struct P12ImporterTests {
    // A real happy-path test needs an actual generated PKCS#12 fixture (private key + cert),
    // which belongs with the rest of the malformed/valid-certificate fixture suite in Phase 3/8
    // (see spec item 38's "corrupt certificates" / "wrong P12 passwords" testing goals). This
    // covers the error path, which is real, self-contained behavior worth locking down now.
    @Test func malformedDataThrowsWithUserFacingMessage() {
        let garbage = Data("not a real p12 file".utf8)
        #expect(throws: P12Importer.Failure.self) {
            try P12Importer.readCertificateMetadata(p12Data: garbage, password: "irrelevant")
        }
    }
}
