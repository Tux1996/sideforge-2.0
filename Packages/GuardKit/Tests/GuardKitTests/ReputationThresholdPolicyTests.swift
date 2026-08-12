import Foundation
import Testing

@testable import GuardKit

struct ReputationThresholdPolicyTests {
    private let policy = ReputationThresholdPolicy()

    @Test func zeroDetectionsProducesPositiveFinding() {
        let result = ReputationResult(providerName: "VirusTotal", detectionCount: 0, totalEngines: 70)
        let finding = policy.finding(for: result)
        #expect(finding.polarity == .positive)
        #expect(finding.indicatesKnownThreat == false)
    }

    @Test func smallSampleHighRatioDoesNotQualifyAsKnownThreat() {
        // 2 of 3 is 66% but well under the absolute engine-count floor — must never brand known-threat.
        let result = ReputationResult(providerName: "VirusTotal", detectionCount: 2, totalEngines: 3)
        let finding = policy.finding(for: result)
        #expect(finding.indicatesKnownThreat == false)
        #expect(finding.polarity == .negative)
    }

    @Test func largeSampleLowRatioDoesNotQualifyAsKnownThreat() {
        let result = ReputationResult(providerName: "VirusTotal", detectionCount: 3, totalEngines: 70)
        let finding = policy.finding(for: result)
        #expect(finding.indicatesKnownThreat == false)
    }

    @Test func largeSampleHighRatioQualifiesAsKnownThreat() {
        let result = ReputationResult(providerName: "VirusTotal", detectionCount: 40, totalEngines: 70)
        let finding = policy.finding(for: result)
        #expect(finding.indicatesKnownThreat == true)
        #expect(finding.severity == .critical)
    }

    @Test func exactlyAtBothFloorsQualifies() {
        let result = ReputationResult(providerName: "VirusTotal", detectionCount: 10, totalEngines: 20)
        let finding = policy.finding(for: result)
        #expect(finding.indicatesKnownThreat == true)
    }

    @Test func evidenceStatesRawRatio() {
        let result = ReputationResult(providerName: "VirusTotal", detectionCount: 5, totalEngines: 70)
        let finding = policy.finding(for: result)
        #expect(finding.evidence == "5 of 70 engines (VirusTotal)")
    }
}
