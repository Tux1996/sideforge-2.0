import SwiftUI

/// The app's color-scheme preference — the one Settings addition in this batch that genuinely
/// needs to take effect live, everywhere, the instant it changes (unlike the other Phase-7/8-
/// style settings, which are read fresh at an occasional trigger point). `@AppStorage` at both
/// the read site (`SideforgeRootView`) and the write site (`AppearanceView`'s `Picker`) sharing
/// this one key is what gives that — no custom store or environment plumbing needed, SwiftUI's
/// own `@AppStorage` already re-renders every view reading the key when it changes, the same
/// mechanism `hasCompletedOnboarding` already relies on in `SideforgeRootView`.
public enum AppearanceSettings {
    public static let colorSchemeKey = "appearance.colorSchemePreference"

    public enum ColorSchemePreference: String, CaseIterable, Identifiable {
        case system
        case light
        case dark

        public var id: String { rawValue }

        public var displayName: String {
            switch self {
            case .system: "System"
            case .light: "Light"
            case .dark: "Dark"
            }
        }

        /// `nil` means "follow the system," `ColorScheme`'s own documented meaning for
        /// `.preferredColorScheme(_:)`.
        public var resolved: ColorScheme? {
            switch self {
            case .system: nil
            case .light: .light
            case .dark: .dark
            }
        }
    }
}
