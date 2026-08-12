import SwiftUI

/// Shown once at every cold launch, briefly, before the onboarding/tab shell — the real branded
/// intro screen (wordmark, tagline, attribution). Deliberately not implemented as the OS-level
/// Launch Screen: Apple's own HIG is explicit that a Launch Screen should look like an empty
/// version of the app's first real screen and disappear as fast as possible, not carry a
/// wordmark/tagline/attribution — content this rich belongs in real SwiftUI, shown right after
/// the (near-instant, unavoidable) system launch screen hands off.
struct SplashView: View {
    var onFinish: () -> Void

    /// Long enough to read, short enough not to feel like a stall — matches the kind of interval
    /// real apps use for a branded splash rather than a guessed-at arbitrary number.
    private static let displayDuration: Duration = .seconds(1.4)

    var body: some View {
        Image("SplashBackground")
            .resizable()
            .scaledToFill()
            .ignoresSafeArea()
            .task {
                try? await Task.sleep(for: Self.displayDuration)
                onFinish()
            }
    }
}
