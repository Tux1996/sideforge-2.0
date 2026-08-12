import Foundation

/// Every error type surfaced to the UI across Sideforge conforms to this so a screen can
/// always show an explanation and a recovery option instead of a bare error code.
public protocol SideforgeError: Error, CustomStringConvertible {
    /// Short, user-facing summary. Never a raw error code or `nil`/`Optional(...)` dump.
    var userFacingMessage: String { get }

    /// Optional next step the user can take ("Re-import the IPA", "Check your certificate password").
    var recoverySuggestion: String? { get }

    /// Technical detail retained for diagnostics/export, never shown inline in the primary UI.
    var technicalDetail: String? { get }
}

extension SideforgeError {
    public var recoverySuggestion: String? { nil }
    public var technicalDetail: String? { nil }
    public var description: String { userFacingMessage }
}
