import Foundation

/// What kind of operation an `ActivityRecord` represents. Drives which icon/detail row
/// `SideforgeUI`'s Activity screen renders — the record itself stays UI-agnostic.
public enum ActivityKind: String, Codable, Sendable {
    case download
    case guardScan
    case signing
    case installation
}
