import SideforgeCore
import SwiftUI

/// The app's entire navigation shell — spec item 30's four root destinations. `SideforgeApp`'s
/// composition root constructs this with the real, concrete dependencies; nothing in this
/// package ever constructs its own singletons.
public struct SideforgeRootView: View {
    private let activityStore: ActivityStore
    private let dependencies: SideforgeDependencies
    @AppStorage("hasCompletedOnboarding") private var hasCompletedOnboarding = false
    /// Shown once per cold launch (not persisted) — unlike `hasCompletedOnboarding`, the splash
    /// is a launch moment, not a one-time-ever flow.
    @State private var isShowingSplash = true
    @AppStorage(AppearanceSettings.colorSchemeKey) private var colorSchemeRaw = AppearanceSettings.ColorSchemePreference.system.rawValue
    /// An .ipa handed to Sideforge from outside (Files "Open in…", a Safari download, AirDrop).
    @State private var openedImport: ImportedAppState?
    @State private var isInspectingOpenedFile = false
    @State private var openErrorMessage: String?

    public init(activityStore: ActivityStore, dependencies: SideforgeDependencies) {
        self.activityStore = activityStore
        self.dependencies = dependencies
        ExpiryReminders.shared.activate()
    }

    public var body: some View {
        Group {
            if isShowingSplash {
                SplashView {
                    withAnimation(.easeInOut(duration: 0.3)) {
                        isShowingSplash = false
                    }
                }
                .transition(.opacity)
            } else if hasCompletedOnboarding {
                tabs
                .transition(.opacity)
            } else {
                OnboardingView {
                    hasCompletedOnboarding = true
                }
                .transition(.opacity)
            }
        }
        .environment(activityStore)
        .environment(\.sideforgeDependencies, dependencies)
        .preferredColorScheme(AppearanceSettings.ColorSchemePreference(rawValue: colorSchemeRaw)?.resolved)
        .onOpenURL { url in handleOpenedFile(url) }
        .overlay {
            if isInspectingOpenedFile {
                ProgressView("Inspecting…")
                    .padding(24)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
        }
        .sheet(item: $openedImport) { state in
            NavigationStack {
                ImportedAppView(state: state)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("Done") { openedImport = nil }
                        }
                    }
            }
        }
        .alert(
            "Couldn't Open File",
            isPresented: Binding(get: { openErrorMessage != nil }, set: { if !$0 { openErrorMessage = nil } })
        ) {
            Button("OK") { openErrorMessage = nil }
        } message: {
            Text(openErrorMessage ?? "")
        }
    }

    /// Runs an externally-opened .ipa through the exact same import + Guard inspection a file
    /// picked inside Discover gets — "Open in Sideforge" is a shortcut to that flow, never a
    /// separate, less-checked path around it.
    private func handleOpenedFile(_ url: URL) {
        guard url.isFileURL, url.pathExtension.lowercased() == "ipa" else { return }
        isInspectingOpenedFile = true
        Task {
            defer { isInspectingOpenedFile = false }
            let didAccess = url.startAccessingSecurityScopedResource()
            defer { if didAccess { url.stopAccessingSecurityScopedResource() } }
            do {
                openedImport = try await IPAImportInspection.inspect(sourceFileURL: url, dependencies: dependencies)
                // iOS hands over a copy in this app's own Documents/Inbox; the import has its own
                // copy in Originals/ now, so don't leave a second full-size one behind.
                if url.path.contains("/Inbox/") {
                    try? FileManager.default.removeItem(at: url)
                }
            } catch {
                openErrorMessage = (error as? any SideforgeError)?.userFacingMessage ?? error.localizedDescription
            }
        }
    }
}

extension SideforgeRootView {
    /// On iOS 18+ the tab bar adapts to a sidebar on iPad and other wide layouts; iOS 17 has no
    /// such style, so it keeps the classic bottom `tabItem` bar there.
    @ViewBuilder
    fileprivate var tabs: some View {
        if #available(iOS 18.0, *) {
            TabView {
                Tab("Discover", systemImage: "safari") { DiscoverView() }
                Tab("Library", systemImage: "square.stack") { LibraryView() }
                Tab("Activity", systemImage: "arrow.triangle.2.circlepath") { ActivityView() }
                Tab("Settings", systemImage: "gearshape") { SettingsView() }
            }
            .tabViewStyle(.sidebarAdaptable)
        } else {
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
        }
    }
}
