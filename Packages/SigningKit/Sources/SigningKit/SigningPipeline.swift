import Foundation
import GuardKit
import SideforgeCore

/// Orchestrates spec item 22's full pipeline: `Extract → Sign → Verify → Repackage → SHA-256`,
/// reporting progress to `ActivityStore` at each step (spec item 33). Never overwrites
/// `Originals/` — the signed result always lands in `Signed/`, a new file.
///
/// **Scope note**: this does not yet call `EntitlementManager` to compute or apply an
/// entitlement diff (spec item 10). Doing that correctly needs the *original* app's real
/// entitlement values, not just which keys its embedded provisioning profile lists — that
/// requires parsing the code signature's embedded entitlements blob from the Mach-O itself,
/// which is Phase 3 (`GuardKit`'s Mach-O/entitlement analysis) work. Forcing an empty
/// entitlements file onto the signer in the meantime would actively break signed apps, so
/// `SigningConfiguration.entitlementsFilePath` is left under full caller control (nil by
/// default) rather than pretending to compute one now.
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
    }

    private let signingEngine: AppSigningEngine
    private let storage: SideforgeStorage
    private let activityStore: ActivityStore?

    public init(signingEngine: AppSigningEngine, storage: SideforgeStorage, activityStore: ActivityStore? = nil) {
        self.signingEngine = signingEngine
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
                warnings: signingResult.warnings
            )
        } catch {
            let message = (error as? any SideforgeError)?.userFacingMessage ?? String(describing: error)
            await post(activityID, state: .failed, failureReason: message)
            throw error
        }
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
