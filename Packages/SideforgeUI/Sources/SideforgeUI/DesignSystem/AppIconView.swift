import SwiftUI

/// Real `.ipa` icon extraction (`Assets.car` parsing) has no public API and stays an explicitly
/// out-of-scope gap — see ARCHITECTURE.md. This is an honest placeholder, not a fake real icon: a
/// deterministic gradient + initials, the same pattern Contacts/Xcode use for their own fallback
/// avatars. "Deterministic" matters — the same app name must always get the same color, so it's
/// recognizable across screens/launches, not decorative noise.
struct AppIconView: View {
    let name: String
    var size: CGFloat = 56

    var body: some View {
        let colors = AppIconStyle.gradientColors(for: name)
        // 0.2237 is the real ratio iOS uses for its own app icon corner radius (a superellipse
        // approximation) — using it here makes the placeholder read as a genuine app icon shape.
        RoundedRectangle(cornerRadius: size * 0.2237, style: .continuous)
            .fill(LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing))
            .overlay {
                Text(AppIconStyle.initials(from: name))
                    .font(.system(size: size * 0.4, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white)
                    .minimumScaleFactor(0.5)
                    .padding(size * 0.1)
            }
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

/// Pulled out from the view as pure functions specifically so they're unit-testable —
/// `SideforgeUI`'s first test coverage (view rendering itself isn't practical to unit test, but
/// this deterministic logic is, and getting it wrong would be visibly broken).
enum AppIconStyle {
    static func initials(from name: String) -> String {
        let words = name.split(separator: " ").filter { !$0.isEmpty }
        guard !words.isEmpty else { return "?" }
        if words.count == 1 {
            return String(words[0].prefix(2)).uppercased()
        }
        return String(words.prefix(2).compactMap(\.first)).uppercased()
    }

    static func gradientColors(for name: String) -> [Color] {
        let hash = stableHash(name)
        let hueA = Double(hash % 360) / 360.0
        let hueB = Double((hash / 360) % 360) / 360.0
        return [
            Color(hue: hueA, saturation: 0.55, brightness: 0.85),
            Color(hue: hueB, saturation: 0.65, brightness: 0.62),
        ]
    }

    /// `String.hashValue`/`Hashable` is deliberately randomized per process launch (DoS
    /// resistance) — confirmed this is real Swift behavior, not an assumption, since using it
    /// directly would silently break the "same app always gets the same color" requirement,
    /// giving every app a different color on every relaunch. FNV-1a over UTF-8 bytes instead,
    /// which is stable across runs and processes.
    static func stableHash(_ string: String) -> Int {
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        for byte in string.utf8 {
            hash ^= UInt64(byte)
            hash = hash &* 0x0000_0100_0000_01B3
        }
        return Int(hash % 100_000)
    }
}
