import Foundation
import GuardKit
import SideforgeCore

/// Orchestrates spec item 22's full pipeline: `Extract → Sign → Verify → Repackage → SHA-256`,
/// reporting progress to `ActivityStore` at each step (spec item 33). Never overwrites
/// `Originals/` — the signed result always lands in `Signed/`, a new file.
///
/// Computes a real entitlement diff (spec item 10) by extracting entitlements from the code
/// signature both before and after signing via `GuardKit.EntitlementsExtractor` — the piece
/// Phase 2 deliberately deferred because it needed real Mach-O entitlement-blob parsing, which
/// didn't exist yet. `entitlementDiff` is `nil` only when neither side has any entitlements to
/// compare (e.g. an unsigned original and an ad-hoc sign with no entitlements file).
public actor SigningPipeline {
    public struct Failure: SideforgeError {
        public let userFacingMessage: String
        public let technicalDetail: String?
    }

    public struct Output: Sendable {
        public let signedIPAURL: URL
        public let signedSHA256: String
        public let verification: SignatureVerification
        public let warnings: [String]
        public let entitlementDiff: EntitlementDiff?
    }

    private let signingEngine: AppSigningEngine
    private let entitlementManager: EntitlementManager
    private let storage: SideforgeStorage
    private let activityStore: ActivityStore?

    public init(
        signingEngine: AppSigningEngine,
        entitlementManager: EntitlementManager = DefaultEntitlementManager(),
        storage: SideforgeStorage,
        activityStore: ActivityStore? = nil
    ) {
        self.signingEngine = signingEngine
        self.entitlementManager = entitlementManager
        self.storage = storage
        self.activityStore = activityStore
    }

    public func sign(
        originalIPAAt originalIPAURL: URL,
        outputName: String,
        configuration: SigningConfiguration
    ) async throws -> Output {
        let sanitizedName = outputName.replacingOccurrences(of: "/", with: "-")
        let activityID = await activityStore?.begin(
            ActivityRecord(appName: sanitizedName, kind: .signing, state: .signing, statusDescription: "Extracting…")
        )

        do {
            let workspace = try storage.makeTemporaryWorkspace()
            defer { try? FileManager.default.removeItem(at: workspace) }

            let extraction = try ArchiveInspector.extractApplicationBundle(fromIPAAt: originalIPAURL, to: workspace)
            // Reuses `ZsignSigningEngine`'s CFBundleExecutable lookup — a plain Info.plist
            // read with no Zsign-specific behavior, not worth a second implementation.
            let executableURL = try ZsignSigningEngine.mainExecutableURL(inAppBundle: extraction.appBundleURL)
            let originalEntitlements = EntitlementsExtractor.extractEntitlements(fromExecutableAt: executableURL)

            if let buildNumberOverride = configuration.buildNumberOverride, !buildNumberOverride.isEmpty {
                try Self.applyBuildNumberOverride(buildNumberOverride, toAppBundleAt: extraction.appBundleURL)
            }

            await post(activityID, statusDescription: "Signing…", fractionCompleted: 0.3)
            let signingResult = try await signingEngine.sign(application: extraction.appBundleURL, configuration: configuration)

            await post(activityID, statusDescription: "Verifying…", fractionCompleted: 0.7)
            let verification = try await signingEngine.verify(application: extraction.appBundleURL)
            guard verification.isValid else {
                throw Failure(
                    userFacingMessage: "Signing completed, but the resulting signature didn't verify.",
                    technicalDetail: verification.issues.joined(separator: "; ")
                )
            }

            let signedEntitlements = EntitlementsExtractor.extractEntitlements(fromExecutableAt: executableURL)
            let entitlementDiff: EntitlementDiff? =
                if originalEntitlements != nil || signedEntitlements != nil {
                    entitlementManager.diff(original: originalEntitlements ?? [:], signed: signedEntitlements ?? [:])
                } else {
                    nil
                }

            await post(activityID, statusDescription: "Repackaging…", fractionCompleted: 0.9)
            let signedIPAURL = storage.url(for: .signed)
                .appendingPathComponent("\(sanitizedName)-\(UUID().uuidString.prefix(8)).ipa")
            try ZIPWriter.write(directory: workspace, to: signedIPAURL)
            let signedSHA256 = try Hashing.sha256(ofFileAt: signedIPAURL)

            await post(activityID, state: .signed, statusDescription: "Signed", fractionCompleted: 1)

            return Output(
                signedIPAURL: signedIPAURL,
                signedSHA256: signedSHA256,
                verification: verification,
                warnings: signingResult.warnings,
                entitlementDiff: entitlementDiff
            )
        } catch {
            let message = (error as? any SideforgeError)?.userFacingMessage ?? String(describing: error)
            await post(activityID, state: .failed, failureReason: message)
            throw error
        }
    }

    /// `ZsignSigningEngine` forwards every other override (`bundleIdentifierOverride`,
    /// `displayNameOverride`, `versionOverride`, entitlements, dylib changes) directly to a real
    /// Zsign signing call, which patches `Info.plist` as part of signing — confirmed by reading
    /// `ZsignSigningEngine.swift`. Zsign's API has no equivalent parameter for `CFBundleVersion`
    /// (the build number), so `buildNumberOverride` was declared on `SigningConfiguration` since
    /// Phase 1 but silently never applied. Patched here directly, *before* signing, so the
    /// override is actually part of what gets signed — not a post-hoc edit that would invalidate
    /// the signature.
    private static func applyBuildNumberOverride(_ buildNumber: String, toAppBundleAt appBundleURL: URL) throws {
        let infoPlistURL = appBundleURL.appendingPathComponent("Info.plist")
        let data = try Data(contentsOf: infoPlistURL)
        var format = PropertyListSerialization.PropertyListFormat.xml
        guard
            var plist = try PropertyListSerialization.propertyList(
                from: data,
                options: [.mutableContainersAndLeaves],
                format: &format
            ) as? [String: Any]
        else {
            throw Failure(
                userFacingMessage: "Couldn't read the app's Info.plist to apply the build number override.",
                technicalDetail: nil
            )
        }
        plist["CFBundleVersion"] = buildNumber
        let updatedData = try PropertyListSerialization.data(fromPropertyList: plist, format: format, options: 0)
        try updatedData.write(to: infoPlistURL, options: .atomic)
    }

    /// Takes plain `Sendable` values rather than a mutation closure — a closure created inside
    /// this actor and handed to `ActivityStore.update` (main-actor-isolated) trips Swift 6's
    /// strict-concurrency "sending risks data race" check, since the closure would otherwise be
    /// considered `self`-isolated. Building the mutation closure here, capturing only these
    /// already-`Sendable` parameters, avoids that entirely.
    private func post(
        _ id: ActivityRecord.ID?,
        state: PipelineState? = nil,
        statusDescription: String? = nil,
        fractionCompleted: Double? = nil,
        failureReason: String? = nil
    ) async {
        guard let id else { return }
        await activityStore?.update(id: id) { record in
            if let state { record.state = state }
            if let statusDescription { record.statusDescription = statusDescription }
            if let fractionCompleted { record.fractionCompleted = fractionCompleted }
            if let failureReason { record.failureReason = failureReason }
        }
    }
}
