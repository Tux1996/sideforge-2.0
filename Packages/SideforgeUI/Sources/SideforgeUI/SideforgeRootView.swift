import SideforgeCore
import SwiftUI

/// The app's entire navigation shell — spec item 30's four root destinations. `SideforgeApp`'s
/// composition root constructs this with the real, concrete dependencies; nothing in this
/// package ever constructs its own singletons.
public struct SideforgeRootView: View {
    private let activityStore: ActivityStore
    private let dependencies: SideforgeDependencies
    @AppStorage("hasCompletedOnboarding") private var hasCompletedOnboarding = false

    public init(activityStore: ActivityStore, dependencies: SideforgeDependencies) {
        self.activityStore = activityStore
        self.dependencies = dependencies
    }

    public var body: some View {
        Group {
            if hasCompletedOnboarding {
                // iOS 17-compatible `tabItem` API. The newer `Tab(_:systemImage:)` builder needs
                // iOS 18 — worth revisiting once the deployment target moves past 17.
                TabView {
                    DiscoverView()
                        .tabItem { Label("Discover", systemImage: "safari") }
                    LibraryView()
                        .tabItem { Label("Library", systemImage: "square.stack") }
                    ActivityView()
                        .tabItem { Label("Activity", systemImage: "arrow.triangle.2.circlepath") }
                    SettingsView()
                        .tabItem { Label("Settings", systemImage: "gearshape") }
                }
            } else {
                OnboardingView {
                    hasCompletedOnboarding = true
                }
            }
        }
        .environment(activityStore)
        .environment(\.sideforgeDependencies, dependencies)
    }
}
