import GuardKit
import SwiftUI

/// A circular Guard score ring — the concrete "Guard report" visual-quality item ROADMAP.md's
/// Phase 6 calls out by name. Purely a presentation of `GuardReport.score`/`classification`,
/// which `RiskEngine` already computes for real; this adds no new scoring logic.
struct GuardScoreGauge: View {
    let score: Int
    let classification: RiskClassification
    var size: CGFloat = 88

    /// What's currently drawn. Starts at zero and animates up to `fraction` on appear, so the
    /// ring "fills in" instead of just being there.
    @State private var displayedFraction: Double = 0

    private var fraction: Double {
        max(0, min(1, Double(score) / 100))
    }

    var body: some View {
        ZStack {
            Circle()
                .stroke(classification.color.opacity(0.15), lineWidth: size * 0.09)
            Circle()
                .trim(from: 0, to: displayedFraction)
                .stroke(classification.color, style: StrokeStyle(lineWidth: size * 0.09, lineCap: .round))
                .rotationEffect(.degrees(-90))
            VStack(spacing: 0) {
                Text("\(score)")
                    .font(.system(size: size * 0.32, weight: .bold, design: .rounded))
                    .contentTransition(.numericText(value: Double(score)))
                Text("/ 100")
                    .font(.system(size: size * 0.12))
                    .foregroundStyle(.secondary)
            }
        }
        .frame(width: size, height: size)
        .onAppear {
            withAnimation(.easeOut(duration: 0.9)) { displayedFraction = fraction }
        }
        .onChange(of: fraction) { _, newValue in
            withAnimation(.easeOut(duration: 0.4)) { displayedFraction = newValue }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Guard score \(score) out of 100, \(classification.displayName)")
    }
}
