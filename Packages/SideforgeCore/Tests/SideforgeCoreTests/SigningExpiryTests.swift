import Foundation
import Testing

@testable import SideforgeCore

struct SigningExpiryTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private func at(days: Double) -> Date { now.addingTimeInterval(days * 86_400) }

    @Test func urgencyBandsFollowTheDaysRemaining() {
        #expect(SigningExpiry.urgency(expiresAt: at(days: -1), now: now) == .expired)
        #expect(SigningExpiry.urgency(expiresAt: at(days: 1.5), now: now) == .critical)
        #expect(SigningExpiry.urgency(expiresAt: at(days: 3), now: now) == .warning)
        #expect(SigningExpiry.urgency(expiresAt: at(days: 30), now: now) == .ok)
    }

    @Test func descriptionsReadNaturally() {
        #expect(SigningExpiry.description(expiresAt: at(days: 6.5), now: now) == "Expires in 6 days")
        #expect(SigningExpiry.description(expiresAt: at(days: 1.2), now: now) == "Expires tomorrow")
        #expect(SigningExpiry.description(expiresAt: at(days: 0.3), now: now) == "Expires today")
        #expect(SigningExpiry.description(expiresAt: at(days: -0.2), now: now) == "Expired today")
        #expect(SigningExpiry.description(expiresAt: at(days: -1.5), now: now) == "Expired yesterday")
        #expect(SigningExpiry.description(expiresAt: at(days: -9), now: now) == "Expired 9 days ago")
    }

    @Test func earliestIgnoresNilAndPicksTheSoonest() {
        #expect(SigningExpiry.earliest(nil, nil) == nil)
        #expect(SigningExpiry.earliest(at(days: 10), nil) == at(days: 10))
        #expect(SigningExpiry.earliest(at(days: 10), at(days: 3)) == at(days: 3))
    }
}
