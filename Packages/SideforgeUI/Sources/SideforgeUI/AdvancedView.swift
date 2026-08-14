import SideforgeCore
import SwiftUI

struct AdvancedView: View {
    @Environment(\.sideforgeDependencies) private var dependencies
    @Environment(ActivityStore.self) private var activityStore
    @State private var requireBiometricsBeforeSigning = AdvancedSettings.requireBiometricsBeforeSigning
    @State private var isPresentingClearActivityConfirmation = false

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

            Section {
                Button("Clear Completed Activity", role: .destructive) {
                    isPresentingClearActivityConfirmation = true
                }
                .disabled(activityStore.records.allSatisfy { !$0.state.isTerminal })
            } footer: {
                Text("Removes finished downloads, scans, signs, and installs from the Activity tab. In-progress operations are never affected.")
            }
        }
        .navigationTitle("Advanced")
        .confirmationDialog("Clear Completed Activity?", isPresented: $isPresentingClearActivityConfirmation, titleVisibility: .visible) {
            Button("Clear Completed Activity", role: .destructive) { activityStore.clearCompleted() }
        }
    }
}
