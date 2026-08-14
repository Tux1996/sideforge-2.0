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
                    HStack(spacing: 12) {
                        Image(systemName: certificate.isExpired ? "xmark.seal.fill" : "checkmark.seal.fill")
                            .font(.title3)
                            .foregroundStyle(expiryColor(for: certificate))
                            .accessibilityHidden(true) // redundant with the "Expired/Expires" text below
                        VStack(alignment: .leading, spacing: 2) {
                            Text(certificate.displayName).font(.headline)
                            Text(certificate.subjectSummary).font(.caption).foregroundStyle(.secondary)
                            if let expirationDate = certificate.expirationDate {
                                Text(certificate.isExpired ? "Expired \(expirationDate.formatted(date: .abbreviated, time: .omitted))" : "Expires \(expirationDate.formatted(date: .abbreviated, time: .omitted))")
                                    .font(.caption2)
                                    .foregroundStyle(expiryColor(for: certificate))
                            }
                        }
                    }
                    .padding(.vertical, 2)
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
            // The certificate's own subject summary (e.g. "Apple Development: MAURICE L
            // CUNNINGHAM") makes a far more useful default name than the .p12's filename — most
            // export flows (Keychain Access included) don't name the file after the identity
            // inside it, so falling back to the filename here would routinely show something as
            // unhelpful as "Certificates" instead of who the certificate actually belongs to.
            let metadata = try P12Importer.readCertificateMetadata(p12Data: data, password: password)
            _ = try await dependencies.certificateVault.importCertificate(
                p12Data: data,
                password: password,
                displayName: metadata.subjectSummary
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

    /// Red once actually expired, amber inside a 30-day warning window, green otherwise — real
    /// data the model already computes (`isExpired`/`expirationDate`), just given a visual
    /// treatment that doesn't require reading the date text to notice a cert needs attention.
    private func expiryColor(for certificate: SigningCertificate) -> Color {
        guard let expirationDate = certificate.expirationDate else { return .secondary }
        if certificate.isExpired { return .red }
        let daysRemaining = Calendar.current.dateComponents([.day], from: .now, to: expirationDate).day ?? .max
        return daysRemaining < 30 ? .orange : .green
    }
}
