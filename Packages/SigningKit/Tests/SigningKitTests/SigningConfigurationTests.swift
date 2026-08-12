import Foundation
import Testing

@testable import SigningKit

struct SigningConfigurationTests {
    @Test func adHocHasSigningIdentityWithoutCertificate() {
        let configuration = SigningConfiguration(isAdHoc: true)
        #expect(configuration.hasSigningIdentity)
    }

    @Test func nonAdHocRequiresBothP12PathAndPassword() {
        #expect(!SigningConfiguration().hasSigningIdentity)
        #expect(!SigningConfiguration(p12Path: "/tmp/cert.p12").hasSigningIdentity)
        #expect(!SigningConfiguration(p12Password: "hunter2").hasSigningIdentity)
        #expect(SigningConfiguration(p12Path: "/tmp/cert.p12", p12Password: "hunter2").hasSigningIdentity)
    }
}
