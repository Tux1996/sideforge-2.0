import SwiftUI

/// Real entries mirroring `THIRD_PARTY_NOTICES.md` — not a generated license-plist placeholder.
/// Includes the Zsign wrapper-layer provenance flag honestly rather than omitting it because it's
/// unresolved; SECURITY.md and `THIRD_PARTY_NOTICES.md` carry the full detail this only summarizes.
struct OpenSourceLicensesView: View {
    private struct Notice: Identifiable {
        let id = UUID()
        let name: String
        let license: String
        let detail: String
    }

    private static let notices: [Notice] = [
        Notice(
            name: "Zsign (vendored from claration/Zsign-Package)",
            license: "MIT (core) — wrapper layer unresolved",
            detail: "The C++ signing core is MIT, © zhlynn. Its Swift/Obj-C++ wrapper files originated in the GPL-3.0-licensed Feather project, and it hasn't been established that they were relicensed when merged into this fork. Vendored anyway per an explicit, documented maintainer decision — see THIRD_PARTY_NOTICES.md."
        ),
        Notice(
            name: "OpenSSL (via krzyzanowskim/OpenSSL)",
            license: "Apache License 2.0",
            detail: "A prebuilt-binary distribution of OpenSSL, a dependency of the vendored Zsign signing core for certificate/PKCS#12 handling. Linked only through SigningKit's vendored ZsignC target."
        ),
        Notice(
            name: "XcodeGen",
            license: "MIT",
            detail: "Generates Sideforge.xcodeproj from project.yml. Build-time only — not linked into the app."
        ),
    ]

    var body: some View {
        List {
            ForEach(Self.notices, id: \Notice.id) { (notice: Notice) in
                VStack(alignment: .leading, spacing: 4) {
                    Text(notice.name).font(.headline)
                    Text(notice.license).font(.caption.weight(.medium)).foregroundStyle(Color.accentColor)
                    Text(notice.detail).font(.caption).foregroundStyle(.secondary)
                }
                .padding(.vertical, 4)
            }
        }
        .navigationTitle("Open Source Licenses")
        .navigationBarTitleDisplayMode(.inline)
    }
}
