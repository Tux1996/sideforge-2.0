import Foundation
import LocalAuthentication
import SideforgeCore

/// Backs the "Require Face ID / Touch ID before signing" preference. Kept as a protocol so
/// SigningKit's pipeline logic can be tested without a real biometric prompt.
public protocol BiometricAuthenticating: Sendable {
    /// Whether the device can evaluate biometrics right now (enrolled + available). Does not
    /// itself trigger a prompt.
    func canAuthenticate() -> Bool

    /// Triggers the system biometric (or passcode fallback) prompt. Throws if the user cancels,
    /// authentication fails, or biometrics aren't available.
    func authenticate(reason: String) async throws
}

public struct LocalAuthenticationBiometricAuthenticator: BiometricAuthenticating {
    public struct Failure: SideforgeError {
        public let userFacingMessage: String
        public let technicalDetail: String?
    }

    public init() {}

    public func canAuthenticate() -> Bool {
        LAContext().canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil)
    }

    public func authenticate(reason: String) async throws {
        let context = LAContext()
        var evaluationError: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &evaluationError) else {
            throw Failure(
                userFacingMessage: "Face ID or Touch ID isn't available on this device.",
                technicalDetail: evaluationError?.localizedDescription
            )
        }

        do {
            let success = try await context.evaluatePolicy(
                .deviceOwnerAuthenticationWithBiometrics,
                localizedReason: reason
            )
            guard success else {
                throw Failure(userFacingMessage: "Authentication failed.", technicalDetail: nil)
            }
        } catch let failure as Failure {
            throw failure
        } catch {
            throw Failure(
                userFacingMessage: "Authentication was cancelled or failed.",
                technicalDetail: String(describing: error)
            )
        }
    }
}
