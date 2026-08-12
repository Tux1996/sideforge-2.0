import SwiftUI

/// The Sideforge brand palette, backed by named colors in `Assets.xcassets` — not decorative
/// system colors. Every highlight surface (buttons, toggles, progress, links, icon accents)
/// draws from this one cohesive orange-and-metal family rather than a rainbow of arbitrary
/// system colors; `AccentColor` itself is "Sideforge Orange" (`#FF5A00` light / `#FFA200` dark).
/// Risk-classification colors (`RiskStyle.swift`) are the deliberate exception — those stay
/// conventional traffic-light semantics, not brand colors, since a security indicator is the one
/// place instant comprehension should beat identity.
extension Color {
    /// `#FF7A00` — hover states, secondary highlights.
    static let moltenHighlight = Color("MoltenHighlight")
    /// `#FF3D00` — strong accents, important indicators.
    static let hotMetal = Color("HotMetal")
    /// `#D94700` — secondary accents, borders, icons.
    static let ember = Color("Ember")
    /// `#8F2D00` — pressed states, dark gradients, depth.
    static let deepEmber = Color("DeepEmber")
    /// `#FFA200` — glows, positive highlights, special effects.
    static let forgeGlow = Color("ForgeGlow")
}
