import SideforgeCore
import SwiftUI
import UniformTypeIdentifiers
import VaultKit

/// Real certificate management — spec item 5. Import a `.p12`, see its parsed metadata, remove
/// it. Requiring Face ID before signing (spec item 5's optional biometric gate) is Phase 6 UI
/// work; the underlying `BiometricAuthenticating` protocol already exists.
struct CertificatesView: View {
    @Environment(\.sideforgeDependencies) private var dependencies
    @State private var certificates: [SigningCertificate] = []
    @State private var isImporting = false
    @State private var pendingP12URL: URL?
    @State private var password = ""
    @State private var isPresentingPasswordPrompt = false
    @State private var errorMessage: String?

    private static let p12ContentType = UTType(filenameExtension: "p12") ?? .data

    var body: some View {
        List {
            if certificates.isEmpty {
                ContentUnavailableView {
                    Label("No Certificates", systemImage: "checkmark.seal")
                } description: {
                    Text("Import a .p12 to sign apps with your own identity.")
                }
            } else {
                ForEach(certificates) { certificate in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(certificate.displayName).font(.headline)
                        Text(certificate.subjectSummary).font(.caption).foregroundStyle(.secondary)
                        if let expirationDate = certificate.expirationDate {
                            Text(certificate.isExpired ? "Expired \(expirationDate.formatted(date: .abbreviated, time: .omitted))" : "Expires \(expirationDate.formatted(date: .abbreviated, time: .omitted))")
                                .font(.caption2)
                                .foregroundStyle(certificate.isExpired ? .red : .secondary)
                        }
                    }
                    .swipeActions {
                        Button("Delete", role: .destructive) {
                            Task { await remove(certificate) }
                        }
                    }
                }
            }
        }
        .navigationTitle("Certificates")
        .toolbar {
            Button {
                isImporting = true
            } label: {
                Label("Import", systemImage: "plus")
            }
        }
        .fileImporter(isPresented: $isImporting, allowedContentTypes: [Self.p12ContentType]) { result in
            if case .success(let url) = result {
                pendingP12URL = url
                isPresentingPasswordPrompt = true
            }
        }
        .alert("Certificate Password", isPresented: $isPresentingPasswordPrompt) {
            SecureField("Password", text: $password)
            Button("Cancel", role: .cancel) {
                pendingP12URL = nil
                password = ""
            }
            Button("Import") { Task { await importCertificate() } }
        } message: {
            Text("Enter the password for this .p12 file.")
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
        certificates = (try? await dependencies.certificateVault.certificates()) ?? []
    }

    private func importCertificate() async {
        guard let dependencies, let url = pendingP12URL else { return }
        defer {
            pendingP12URL = nil
            password = ""
        }

        let didAccess = url.startAccessingSecurityScopedResource()
        defer { if didAccess { url.stopAccessingSecurityScopedResource() } }

        do {
            let data = try Data(contentsOf: url)
            _ = try await dependencies.certificateVault.importCertificate(
                p12Data: data,
                password: password,
                displayName: url.deletingPathExtension().lastPathComponent
            )
            await reload()
        } catch {
            errorMessage = (error as? any SideforgeError)?.userFacingMessage ?? error.localizedDescription
        }
    }

    private func remove(_ certificate: SigningCertificate) async {
        guard let dependencies else { return }
        try? await dependencies.certificateVault.removeCertificate(id: certificate.id)
        await reload()
    }
}
