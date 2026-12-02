import SideforgeCore
import SwiftUI
import UniformTypeIdentifiers
import VaultKit

/// Real provisioning profile management — spec item 5. Import a `.mobileprovision`, see its
/// parsed metadata (team, application identifier, devices, expiration, provisioning type),
/// remove it.
struct ProvisioningProfilesView: View {
    @Environment(\.sideforgeDependencies) private var dependencies
    @State private var profiles: [ProvisioningProfileInfo] = []
    @State private var isImporting = false
    @State private var errorMessage: String?

    private static let profileContentType = UTType(filenameExtension: "mobileprovision") ?? .data

    var body: some View {
        List {
            if profiles.isEmpty {
                ContentUnavailableView {
                    Label("No Provisioning Profiles", systemImage: "doc.badge.gearshape")
                } description: {
                    Text("Import a .mobileprovision to sign apps for specific devices or distribution.")
                }
            } else {
                ForEach(profiles) { profile in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(profile.name).font(.headline)
                        Text(profile.provisioningType.displayName).font(.caption).foregroundStyle(.secondary)
                        if let applicationIdentifier = profile.applicationIdentifier {
                            Text(applicationIdentifier).font(.caption2).foregroundStyle(.secondary)
                        }
                        if !profile.provisionedDeviceUDIDs.isEmpty {
                            let count = profile.provisionedDeviceUDIDs.count
                            let coversThisPhone = DeviceSettings.thisDeviceUDID.flatMap { DeviceCoverage.profile(profile, coversUDID: $0) }
                            Text("\(count) device\(count == 1 ? "" : "s")" + (coversThisPhone == true ? " · includes this phone" : coversThisPhone == false ? " · doesn't include this phone" : ""))
                                .font(.caption2)
                                .foregroundStyle(coversThisPhone == false ? .red : .secondary)
                        }
                        if let expirationDate = profile.expirationDate {
                            Text(profile.isExpired ? "Expired \(expirationDate.formatted(date: .abbreviated, time: .omitted))" : "Expires \(expirationDate.formatted(date: .abbreviated, time: .omitted))")
                                .font(.caption2)
                                .foregroundStyle(profile.isExpired ? .red : .secondary)
                        }
                    }
                    .swipeActions {
                        Button("Delete", role: .destructive) {
                            Task { await remove(profile) }
                        }
                    }
                }
            }
        }
        .navigationTitle("Provisioning Profiles")
        .toolbar {
            Button {
                isImporting = true
            } label: {
                Label("Import", systemImage: "plus")
            }
        }
        .fileImporter(isPresented: $isImporting, allowedContentTypes: [Self.profileContentType]) { result in
            Task { await handleImportResult(result) }
        }
        .task { await reload() }
        .alert(
            "Import Failed",
            isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })
        ) {
            Button("OK") { errorMessage = nil }
        } message: {
            Text(errorMessage ?? "")
        }
    }

    private func reload() async {
        guard let dependencies else { return }
        profiles = (try? await dependencies.certificateVault.provisioningProfiles()) ?? []
    }

    private func handleImportResult(_ result: Result<URL, Error>) async {
        guard let dependencies else { return }
        do {
            let url = try result.get()
            let didAccess = url.startAccessingSecurityScopedResource()
            defer { if didAccess { url.stopAccessingSecurityScopedResource() } }
            let data = try Data(contentsOf: url)
            _ = try await dependencies.certificateVault.importProvisioningProfile(data: data)
            await reload()
        } catch {
            errorMessage = (error as? any SideforgeError)?.userFacingMessage ?? error.localizedDescription
        }
    }

    private func remove(_ profile: ProvisioningProfileInfo) async {
        guard let dependencies else { return }
        try? await dependencies.certificateVault.removeProvisioningProfile(id: profile.id)
        await reload()
    }
}
