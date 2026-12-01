import SwiftUI

struct AdvancedView: View {
    @Environment(\.sideforgeDependencies) private var dependencies
    @State private var requireBiometricsBeforeSigning = AdvancedSettings.requireBiometricsBeforeSigning

    private var biometricsAvailable: Bool {
        dependencies?.biometricAuthenticator.canAuthenticate() ?? false
    }

    var body: some View {
        Form {
            Section {
                Toggle("Require Face ID / Touch ID Before Signing", isOn: $requireBiometricsBeforeSigning)
                    .disabled(!biometricsAvailable)
                    .onChange(of: requireBiometricsBeforeSigning) { _, newValue in
                        AdvancedSettings.requireBiometricsBeforeSigning = newValue
                    }
            } footer: {
                if biometricsAvailable {
                    Text("Prompts for Face ID or Touch ID immediately before Sideforge signs an app — on top of, not instead of, whatever certificate you've chosen.")
                } else {
                    Text("Face ID/Touch ID isn't set up on this device, so this can't be turned on right now.")
                }
            }
        }
        .navigationTitle("Advanced")
    }
}
