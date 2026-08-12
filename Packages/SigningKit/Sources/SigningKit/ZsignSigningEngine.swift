import Foundation
import SideforgeCore
import Zsign

/// Wraps the vendored `Zsign-Package` behind `AppSigningEngine`. Nothing outside this file
/// imports `Zsign` directly — see ARCHITECTURE.md and, for the provenance/licensing detail on
/// this dependency, THIRD_PARTY_NOTICES.md.
public struct ZsignSigningEngine: AppSigningEngine {
    public struct Failure: SideforgeError {
        public let userFacingMessage: String
        public let technicalDetail: String?
    }

    public init() {}

    public func sign(application: URL, configuration: SigningConfiguration) async throws -> SigningResult {
        guard configuration.hasSigningIdentity else {
            throw Failure(
                userFacingMessage: "Choose a certificate before signing, or enable ad-hoc signing.",
                technicalDetail: nil
            )
        }

        try applyDylibChanges(in: application, configuration: configuration)

        let success = await Task.detached(priority: .userInitiated) {
            Zsign.sign(
                appPath: application.path,
                provisionPath: configuration.provisioningProfilePath ?? "",
                p12Path: configuration.p12Path,
                p12Password: configuration.p12Password,
                entitlementsPath: configuration.entitlementsFilePath ?? "",
                customIdentifier: configuration.bundleIdentifierOverride ?? "",
                customName: configuration.displayNameOverride ?? "",
                customVersion: configuration.versionOverride ?? "",
                adhoc: configuration.isAdHoc,
                removeProvision: configuration.removeExistingProvisioning
            )
        }.value

        guard success else {
            Log.signing.error("Zsign.sign failed for \(application.lastPathComponent, privacy: .public)")
            throw Failure(
                userFacingMessage: "Signing failed. Double-check your certificate password and provisioning profile.",
                technicalDetail: "Zsign.sign returned false for \(application.path)"
            )
        }

        let signedSHA256 = isRegularFile(application) ? try? Hashing.sha256(ofFileAt: application) : nil
        var warnings: [String] = []
        if signedSHA256 == nil {
            warnings.append("Signed an application bundle in place. Repackaging into a hashed .ipa happens in SigningPipeline (Phase 2).")
        }

        return SigningResult(
            signedApplicationURL: application,
            signedSHA256: signedSHA256,
            warnings: warnings
        )
    }

    public func verify(application: URL) async throws -> SignatureVerification {
        let executableURL = try Self.mainExecutableURL(inAppBundle: application)
        let isSigned = Zsign.checkSigned(appExecutable: executableURL.path)
        return SignatureVerification(
            isValid: isSigned,
            issues: isSigned ? [] : ["No valid code signature found on \(executableURL.lastPathComponent)."]
        )
    }

    // MARK: - Dylib injection/removal

    /// `Zsign.sign` itself doesn't take dylib injection/removal parameters — those are separate
    /// calls that operate directly on the main executable, applied before signing so the
    /// modified load commands are covered by the signature that follows.
    private func applyDylibChanges(in application: URL, configuration: SigningConfiguration) throws {
        guard !configuration.dylibIdentifiersToRemove.isEmpty || !configuration.dylibPathsToInject.isEmpty else { return }

        let executableURL = try Self.mainExecutableURL(inAppBundle: application)

        if !configuration.dylibIdentifiersToRemove.isEmpty {
            _ = Zsign.removeDylibs(appExecutable: executableURL.path, using: configuration.dylibIdentifiersToRemove)
        }
        for dylibPath in configuration.dylibPathsToInject {
            _ = Zsign.injectDyLib(appExecutable: executableURL.path, with: dylibPath)
        }
    }

    static func mainExecutableURL(inAppBundle appURL: URL) throws -> URL {
        let infoPlistURL = appURL.appendingPathComponent("Info.plist")
        guard
            let data = try? Data(contentsOf: infoPlistURL),
            let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
            let executableName = plist["CFBundleExecutable"] as? String
        else {
            throw Failure(
                userFacingMessage: "Couldn't find this app's executable.",
                technicalDetail: "Missing or unreadable Info.plist at \(infoPlistURL.path)"
            )
        }
        return appURL.appendingPathComponent(executableName)
    }

    private func isRegularFile(_ url: URL) -> Bool {
        (try? url.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == false
    }
}
