import SwiftUI

/// Real `.ipa` icon extraction (`Assets.car` parsing) has no public API and stays an explicitly
/// out-of-scope gap — see ARCHITECTURE.md — so a locally-imported or already-signed app (no
/// `iconURL` to speak of) always gets the honest gradient+initials placeholder below. Catalog
/// apps are different: `CatalogApp.iconURL` is real, publisher-hosted metadata already decoded
/// from the source's own feed JSON (`AltSourceApp`/`SideforgeSourceFeed`, Phase 5) — a plain
/// image download, nothing to do with `Assets.car`. When one is present, this loads and shows it
/// via `AsyncImage`, falling back to the placeholder while loading *or* if the URL 404s/fails to
/// decode — never a broken-image glyph, and never a silent blank space either.
struct AppIconView: View {
    let name: String
    var size: CGFloat = 56
    var iconURL: URL?

    var body: some View {
        // 0.2237 is the real ratio iOS uses for its own app icon corner radius (a superellipse
        // approximation) — using it here makes the placeholder read as a genuine app icon shape.
        let shape = RoundedRectangle(cornerRadius: size * 0.2237, style: .continuous)

        Group {
            if let iconURL {
                AsyncImage(url: iconURL) { phase in
                    switch phase {
                    case let .success(image):
                        image.resizable().scaledToFill()
                    default:
                        placeholder
                    }
                }
            } else {
                placeholder
            }
        }
        .frame(width: size, height: size)
        .clipShape(shape)
        .accessibilityHidden(true)
    }

    private var placeholder: some View {
        let colors = AppIconStyle.gradientColors(for: name)
        return LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing)
            .overlay {
                Text(AppIconStyle.initials(from: name))
                    .font(.system(size: size * 0.4, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white)
                    .minimumScaleFactor(0.5)
                    .padding(size * 0.1)
            }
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
