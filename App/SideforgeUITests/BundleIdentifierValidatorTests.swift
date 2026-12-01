import Testing

@testable import SideforgeUI

struct BundleIdentifierValidatorTests {
    @Test func acceptsOrdinaryReverseDNSIdentifiers() {
        #expect(BundleIdentifierValidator.isValid("com.example.app"))
        #expect(BundleIdentifierValidator.isValid("com.example.My-App2"))
        #expect(BundleIdentifierValidator.isValid("app"))
    }

    @Test func rejectsEmptySegmentsAndStrayDots() {
        #expect(!BundleIdentifierValidator.isValid(""))
        #expect(!BundleIdentifierValidator.isValid(".com.example"))
        #expect(!BundleIdentifierValidator.isValid("com..example"))
        #expect(!BundleIdentifierValidator.isValid("com.example."))
    }

    @Test func rejectsWildcardsSpacesAndOtherCharacters() {
        #expect(!BundleIdentifierValidator.isValid("com.example.*"))
        #expect(!BundleIdentifierValidator.isValid("com.example app"))
        #expect(!BundleIdentifierValidator.isValid("com.exämple.app"))
        #expect(!BundleIdentifierValidator.isValid("com.example_app"))
    }
}
