import Foundation
import SideforgeCore

/// The real `AppInstaller`: serves `package`'s IPA and a matching OTA manifest over a local,
/// on-device HTTPS server (`LocalHTTPSServer`, TLS terminated with `CertificateAuthority`'s
/// generated identity) and hands back the `itms-services://` URL that triggers iOS's own OTA
/// installer — the only non-jailbroken mechanism available (see ARCHITECTURE.md). Also serves
/// (via the same mechanism) the one-time `.mobileconfig` trust profile Safari needs to install
/// Sideforge's local CA — see `trustProfileInstallURL()`.
public actor ManifestInstaller: AppInstaller {
    public struct Failure: SideforgeError {
        public let userFacingMessage: String
        public let technicalDetail: String?
    }

    public nonisolated let identifier = "com.sideforge.installer.manifest"
    public nonisolated let displayName = "Local OTA Install"

    private static let manifestRoute = "/sideforge-manifest.plist"
    private static let trustProfileRoute = "/sideforge-trust.mobileconfig"

    private let certificateAuthority: CertificateAuthority
    private let server: LocalHTTPSServer

    public init(certificateAuthority: CertificateAuthority = CertificateAuthority(), server: LocalHTTPSServer = LocalHTTPSServer()) {
        self.certificateAuthority = certificateAuthority
        self.server = server
    }

    public func install(_ package: SignedPackage) async throws -> InstallHandoff {
        let materials = try certificateAuthority.loadOrCreateMaterials()
        let baseURL = try await server.start(identity: materials.leafIdentity)

        let ipaRoute = "/" + package.ipaURL.lastPathComponent
        await server.setFileRoute(ipaRoute, contentType: "application/octet-stream", fileURL: package.ipaURL)
        let ipaURL = baseURL.appendingPathComponent(package.ipaURL.lastPathComponent)

        let manifestData = try OTAManifest.makeManifest(
            ipaURL: ipaURL,
            bundleIdentifier: package.bundleIdentifier,
            bundleVersion: package.version,
            title: package.displayName
        )
        await server.setRoute(Self.manifestRoute, contentType: "application/xml", data: manifestData)
        let manifestURL = baseURL.appendingPathComponent("sideforge-manifest.plist")

        return .openURL(Self.itmsServicesURL(manifestURL: manifestURL))
    }

    /// The CA certificate the running server's identity chains to — SideforgeUI needs this to
    /// check whether the trust profile is already installed.
    /// Uses `loadOrCreateCACertificate()` rather than `loadOrCreateMaterials()` deliberately: the
    /// latter would regenerate (and delete) whatever leaf identity a prior `install(_:)` call is
    /// still actively serving TLS with.
    public func currentTrustAnchor() throws -> Data {
        try certificateAuthority.loadOrCreateCACertificate()
    }

    /// A `https://127.0.0.1:<port>/...` URL serving the `.mobileconfig` trust profile with the
    /// `application/x-apple-aspen-config` content type Safari looks for to trigger its "Install
    /// Profile" flow (Settings → General → VPN & Device Management). This is the *only* real way
    /// to launch profile installation from a sideloaded app — confirmed there is no API to invoke
    /// it directly, and `QLPreviewController` (SwiftUI's `.quickLookPreview`) does not offer an
    /// install action for an arbitrary local file, only Safari/Mail handling a properly
    /// content-typed download do. The caller must hand this URL to `openURL`, which routes an
    /// `https://` URL to Safari since Sideforge has no universal-link claim on `127.0.0.1`.
    ///
    /// Like `install(_:)` and `checkTrustStatus()`, this tears down whatever local server a prior
    /// call started (only one runs at a time — see `LocalHTTPSServer`).
    public func trustProfileInstallURL() async throws -> URL {
        let materials = try certificateAuthority.loadOrCreateMaterials()
        let mobileConfig = try TrustProfileGenerator.makeMobileConfig(caCertificateDER: materials.caCertificateDER)
        let baseURL = try await server.start(identity: materials.leafIdentity)
        await server.setRoute(Self.trustProfileRoute, contentType: "application/x-apple-aspen-config", data: mobileConfig)
        return baseURL.appendingPathComponent("sideforge-trust.mobileconfig")
    }

    /// Whether this device already trusts Sideforge's local CA — checked the only real way
    /// possible: start the local server, make a request to it with a plain, *default*-trust
    /// `URLSession` (no custom trust override), and see whether the system accepts the
    /// certificate. If the one-time `.mobileconfig` trust profile hasn't been installed yet, the
    /// system rejects it and this returns `false`.
    ///
    /// Only one local server can run at a time (see `LocalHTTPSServer`), so — like `install(_:)`
    /// — calling this tears down whatever server a prior call started. Don't call it while an
    /// `install(_:)` handoff to iOS's OTA installer is still in flight; doing so would pull the
    /// server out from under that in-progress download.
    public func checkTrustStatus() async -> Bool {
        guard let materials = try? certificateAuthority.loadOrCreateMaterials() else { return false }
        guard let baseURL = try? await server.start(identity: materials.leafIdentity) else { return false }

        let pingRoute = "/sideforge-trust-check"
        await server.setRoute(pingRoute, contentType: "text/plain", data: Data("ok".utf8))
        let pingURL = baseURL.appendingPathComponent(String(pingRoute.dropFirst()))

        let isTrusted: Bool
        if
            let (_, response) = try? await URLSession.shared.data(from: pingURL),
            (response as? HTTPURLResponse)?.statusCode == 200
        {
            isTrusted = true
        } else {
            isTrusted = false
        }

        await server.stop()
        return isTrusted
    }

    static func itmsServicesURL(manifestURL: URL) -> URL {
        var components = URLComponents()
        components.scheme = "itms-services"
        components.host = ""
        components.queryItems = [
            URLQueryItem(name: "action", value: "download-manifest"),
            URLQueryItem(name: "url", value: manifestURL.absoluteString),
        ]
        guard let url = components.url else {
            preconditionFailure("itms-services URL construction from a well-formed manifest URL cannot fail")
        }
        return url
    }
}
