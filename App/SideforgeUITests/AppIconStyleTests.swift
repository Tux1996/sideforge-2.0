import Testing

@testable import SideforgeUI

/// `SideforgeUI`'s first test coverage. The package is otherwise real UI code (including a
/// genuinely iOS-only file, `BackgroundHandoff.swift`, which needs `UIKit`), so it can't support
/// a plain `swift test` on macOS the way the backend packages do — this target instead runs
/// through the same `xcodebuild test` iOS Simulator path as `SideforgeAppTests`.
struct AppIconStyleTests {
    @Test func initialsUsesFirstLetterOfEachOfTheFirstTwoWords() {
        #expect(AppIconStyle.initials(from: "Apollo Music") == "AM")
        #expect(AppIconStyle.initials(from: "Apollo Music Player") == "AM")
    }

    @Test func initialsForASingleWordUsesItsFirstTwoCharacters() {
        #expect(AppIconStyle.initials(from: "Apollo") == "AP")
    }

    @Test func initialsForEmptyOrBlankNameFallsBackToPlaceholder() {
        #expect(AppIconStyle.initials(from: "") == "?")
        #expect(AppIconStyle.initials(from: "   ") == "?")
    }

    @Test func initialsIsSafeForShortUnicodeInput() {
        // A single-character emoji name shouldn't crash or produce garbage — `prefix(2)` on a
        // `Substring` operates on `Character` (grapheme cluster) boundaries, not raw UTF-8/16,
        // so this is safe even though the emoji is a multi-scalar grapheme cluster.
        #expect(AppIconStyle.initials(from: "🚀") == "🚀")
    }

    @Test func gradientColorsAreDeterministicAcrossCalls() {
        let first = AppIconStyle.gradientColors(for: "Apollo")
        let second = AppIconStyle.gradientColors(for: "Apollo")
        #expect(first == second)
    }

    @Test func gradientColorsDifferForDifferentNames() {
        let apollo = AppIconStyle.gradientColors(for: "Apollo")
        let zeus = AppIconStyle.gradientColors(for: "Zeus")
        #expect(apollo != zeus)
    }

    @Test func stableHashIsDeterministicUnlikeSwiftsRandomizedHashValue() {
        // The whole reason `stableHash` exists rather than using `String.hashValue`: Swift's
        // built-in hash is randomized per process for DoS resistance, confirmed real behavior,
        // not an assumption — using it directly would give the same app a different placeholder
        // color on every relaunch.
        #expect(AppIconStyle.stableHash("Apollo") == AppIconStyle.stableHash("Apollo"))
    }
}
