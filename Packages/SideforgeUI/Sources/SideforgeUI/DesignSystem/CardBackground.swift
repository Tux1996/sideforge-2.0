import SwiftUI

/// One consistent surface treatment for content that isn't a `List` row — hero headers,
/// onboarding pages. Not a wholesale replacement for `List`/`Section`, which stay the right shape
/// for dense scannable data (Certificates, Entitlements, Permissions).
///
/// Uses SwiftUI's own `.regularMaterial` rather than `Color(uiColor: .secondarySystemBackground)`
/// — a `Material` is pure SwiftUI (no `UIKit` import), which keeps this file, and so the whole
/// target, buildable on macOS too. That's what lets `SideforgeUITests` run via a plain `swift
/// test` like every other package here, rather than only through the full iOS Simulator build.
extension View {
    func cardStyle(cornerRadius: CGFloat = 16) -> some View {
        padding(16)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
    }
}
