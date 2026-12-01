import SideforgeCore
import SwiftUI

/// A source-trust glyph and name, tightly spaced and coloured by trust. SwiftUI's own `Label`
/// inside a `List` row reserves a wide fixed column for its icon, which left a large gap between a
/// small glyph and its text; a plain `HStack` keeps them together at any size.
struct TrustLabel: View {
    let trust: SourceTrust
    var text: String?
    var font: Font = .caption2

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: trust.systemImage)
                .imageScale(.small)
                .accessibilityHidden(true)
            Text(text ?? trust.displayName)
                .lineLimit(1)
        }
        .font(font)
        .foregroundStyle(trust.color)
    }
}
