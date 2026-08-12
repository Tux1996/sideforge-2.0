import Foundation
import Testing

@testable import GuardKit

struct HashAnalyzerTests {
    @Test func matchingHashProducesPositiveFinding() {
        let finding = HashAnalyzer.verifyIntegrity(
            actualSHA256: "ABCD1234",
            declaredSHA256: "abcd1234"
        )
        #expect(finding?.polarity == .positive)
        #expect(finding?.scoreImpact == 0)
    }

    @Test func mismatchedHashProducesCriticalNegativeFinding() {
        let finding = HashAnalyzer.verifyIntegrity(
            actualSHA256: "aaaa",
            declaredSHA256: "bbbb"
        )
        #expect(finding?.polarity == .negative)
        #expect(finding?.severity == .critical)
        #expect(finding?.scoreImpact == -100)
        #expect(finding?.title == "Source Integrity Failure")
    }

    @Test func noDeclaredHashProducesNoFinding() {
        let finding = HashAnalyzer.verifyIntegrity(actualSHA256: "aaaa", declaredSHA256: nil)
        #expect(finding == nil)
    }
}

struct NullMalwareRuleScannerTests {
    @Test func returnsNoFindings() async throws {
        let scanner = NullMalwareRuleScanner()
        let findings = try await scanner.scan(binaryAt: URL(filePath: "/dev/null"))
        #expect(findings.isEmpty)
    }
}
