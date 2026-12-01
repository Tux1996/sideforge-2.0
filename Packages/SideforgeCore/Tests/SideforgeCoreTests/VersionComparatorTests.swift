import Foundation
import Testing

@testable import SideforgeCore

struct VersionComparatorTests {
    @Test func comparesNumericallyNotLexically() {
        #expect(VersionComparator.compare("1.10", "1.9") == .orderedDescending)
        #expect(VersionComparator.compare("2.0.1", "2.0.10") == .orderedAscending)
    }

    @Test func ignoresLeadingVAndTrailingZeros() {
        #expect(VersionComparator.compare("v1.2", "1.2") == .orderedSame)
        #expect(VersionComparator.compare("1.2", "1.2.0") == .orderedSame)
        #expect(VersionComparator.compare("1.2.0.0", "1.2") == .orderedSame)
    }

    @Test func preReleaseSortsBeforeItsRelease() {
        #expect(VersionComparator.compare("1.2-beta", "1.2") == .orderedAscending)
        #expect(VersionComparator.compare("1.2", "1.2-beta") == .orderedDescending)
        #expect(VersionComparator.compare("1.2-beta", "1.2-rc") == .orderedAscending)
    }

    @Test func extraNonZeroComponentIsNewer() {
        #expect(VersionComparator.compare("1.2.1", "1.2") == .orderedDescending)
        #expect(VersionComparator.compare("1.2", "1.2.1") == .orderedAscending)
    }

    @Test func isNewerOnlyForStrictlyHigherVersions() {
        #expect(VersionComparator.isNewer("1.3", than: "1.2"))
        #expect(!VersionComparator.isNewer("1.2", than: "1.2.0"))
        #expect(!VersionComparator.isNewer("1.1", than: "1.2"))
    }
}
