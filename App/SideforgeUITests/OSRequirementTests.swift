import Testing
import SideforgeCore

@testable import SideforgeUI

struct OSRequirementTests {
    @Test func noDeclaredMinimumIsAlwaysMet() {
        #expect(OSRequirement.isMet(minimumOS: nil, currentOS: "17.0"))
        #expect(OSRequirement.isMet(minimumOS: "", currentOS: "17.0"))
    }

    @Test func minimumAtOrBelowTheCurrentVersionIsMet() {
        #expect(OSRequirement.isMet(minimumOS: "17.0", currentOS: "17.4.1"))
        #expect(OSRequirement.isMet(minimumOS: "17", currentOS: "17.0.0"))
    }

    @Test func minimumAboveTheCurrentVersionIsNotMet() {
        #expect(!OSRequirement.isMet(minimumOS: "18.0", currentOS: "17.6"))
        #expect(!OSRequirement.isMet(minimumOS: "17.10", currentOS: "17.9"))
    }
}
