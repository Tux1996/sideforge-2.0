import SwiftUI

/// First-launch only (gated by `@AppStorage("hasCompletedOnboarding")` in `SideforgeRootView`).
/// Three pages: what Sideforge is (sideload-only framing), what Sideforge Guard actually is and
/// isn't (quoting SECURITY.md's own "no false security claims" policy rather than writing looser
/// marketing copy that would contradict it), and the sign/install flow.
struct OnboardingView: View {
    var onFinish: () -> Void

    @State private var page = 0

    private struct Page {
        let systemImage: String
        let tint: Color
        let title: String
        let body: String
    }

    private static let pages: [Page] = [
        Page(
            systemImage: "shippingbox.fill",
            tint: .accentColor,
            title: "Inspect it. Sign it.\nTrust it. Install it.",
            body: "Sideforge is a native, open-source tool for sideloading iOS apps: import an .ipa, check it with Sideforge Guard, and sign it with your own certificate — all on this device. Installing goes through a small relay server you run yourself."
        ),
        Page(
            systemImage: "shield.lefthalf.filled",
            tint: .hotMetal,
            title: "Sideforge Guard",
            body: "Every app gets a local, explainable risk report before you sign or install it. Sideforge never says an app is \"safe\" — static analysis has real limits, and every finding shows the evidence behind it."
        ),
        Page(
            systemImage: "checkmark.seal.fill",
            tint: .forgeGlow,
            title: "Your Certificates, Your Device",
            body: "Sign with your own Apple Developer certificate, or ad-hoc with none at all. To install, add your relay server in Settings → Installation — iOS only installs apps from a real, trusted HTTPS server. Sideforge is sideload-only, built for iOS as it actually works today."
        ),
    ]

    var body: some View {
        VStack(spacing: 0) {
            TabView(selection: $page) {
                ForEach(Array(Self.pages.enumerated()), id: \.offset) { index, pageContent in
                    VStack(spacing: 24) {
                        Spacer()
                        Image(systemName: pageContent.systemImage)
                            .font(.system(size: 64))
                            .foregroundStyle(pageContent.tint.gradient)
                            .accessibilityHidden(true) // redundant with the title text below
                        Text(pageContent.title)
                            .font(.title.bold())
                            .multilineTextAlignment(.center)
                        Text(pageContent.body)
                            .font(.body)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 32)
                        Spacer()
                        Spacer()
                    }
                    .tag(index)
                }
            }
            .tabViewStyle(.page)
            .indexViewStyle(.page(backgroundDisplayMode: .always))

            Button(page == Self.pages.count - 1 ? "Get Started" : "Next") {
                if page == Self.pages.count - 1 {
                    onFinish()
                } else {
                    withAnimation { page += 1 }
                }
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .padding(.horizontal, 32)
            .padding(.bottom, 24)
        }
    }
}
