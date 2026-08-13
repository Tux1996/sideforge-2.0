import SwiftUI

/// A `Picker` bound to the same `@AppStorage` key `SideforgeRootView` reads — see
/// `AppearanceSettings`'s doc comment for why that's the whole mechanism, no custom store needed.
struct AppearanceView: View {
    @AppStorage(AppearanceSettings.colorSchemeKey) private var colorSchemeRaw = AppearanceSettings.ColorSchemePreference.system.rawValue

    var body: some View {
        Form {
            Section {
                Picker("Appearance", selection: $colorSchemeRaw) {
                    ForEach(AppearanceSettings.ColorSchemePreference.allCases) { preference in
                        Text(preference.displayName).tag(preference.rawValue)
                    }
                }
                .pickerStyle(.inline)
                .labelsHidden()
            } footer: {
                Text("Takes effect immediately across the whole app.")
            }
        }
        .navigationTitle("Appearance")
    }
}
