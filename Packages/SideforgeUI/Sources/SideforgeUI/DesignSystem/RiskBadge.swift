import GuardKit
import SwiftUI

/// A colored pill for `RiskClassification` — used everywhere a Guard verdict shows up (app
/// detail, eventually Library once it persists a score). Never renders anything implying "safe";
/// `RiskClassification` itself has no such case (see SECURITY.md).
struct RiskBadge: View {
    let classification: RiskClassification

    var body: some View {
        // An `HStack`, not `Label`: inside a `List` row `Label` reserves a wide fixed column for
        // its icon, which pushed the text far from its glyph.
        HStack(spacing: 6) {
            Image(systemName: classification.systemImage)
                .accessibilityHidden(true)
            Text(classification.displayName)
        }
        .font(.subheadline.weight(.semibold))
        .foregroundStyle(classification.color)
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(classification.color.opacity(0.15), in: Capsule())
    }
}
