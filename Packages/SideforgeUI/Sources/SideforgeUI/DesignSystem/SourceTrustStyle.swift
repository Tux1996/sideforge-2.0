import SideforgeCore
import SwiftUI

/// Visual treatment for `SideforgeCore.SourceTrust`. Uses system colors directly rather than
/// custom assets — none of these need light/dark tuning beyond what the system palette already
/// provides, unlike the risk colors' need for a very specific, checked-for-comprehension palette.
extension SourceTrust {
    var color: Color {
        switch self {
        case .official: .accentColor
        case .verifiedCommunity: .teal
        case .community, .local: .gray
        case .unverified: .orange
        case .blocked: .red
        }
    }

    var systemImage: String {
        switch self {
        case .official: "checkmark.seal.fill"
        case .verifiedCommunity: "checkmark.seal"
        case .community: "person.2.fill"
        case .local: "folder.fill"
        case .unverified: "questionmark.circle.fill"
        case .blocked: "nosign"
        }
    }
}

extension CatalogSource.Kind {
    var systemImage: String {
        switch self {
        case .altSource: "tray.full"
        case .gitHubReleases: "chevron.left.forwardslash.chevron.right"
        case .directIPA: "link"
        case .localImport: "folder"
        case .sideforgeSource: "shield.checkerboard"
        }
    }
}
