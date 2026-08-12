import Foundation

/// Sideforge's own source format — Sideforge's, so there's no external schema to verify against.
/// Reuses `AltSourceApp`'s exact per-app shape rather than reinventing proven fields; the only
/// difference is the envelope, which reserves room for Phase 7's real signature verification.
///
/// **Unsigned in this phase.** `signature` is decoded but never checked — ROADMAP.md places
/// "cryptographically signed Sideforge Sources" in Phase 7. Until then a Sideforge Source
/// carries no more inherent trust than any other HTTPS-fetched community feed; `CatalogSource
/// .trust` reflects that (not automatically `.official`/`.verifiedCommunity` just because it's
/// this format).
struct SideforgeSourceFeed: Decodable {
    let schemaVersion: Int
    let apps: [AltSourceApp]
    let signature: String?

    private enum CodingKeys: String, CodingKey {
        case schemaVersion, apps, signature
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        schemaVersion = try container.decodeIfPresent(Int.self, forKey: .schemaVersion) ?? 1
        apps = try container.decode(LenientArray<AltSourceApp>.self, forKey: .apps).elements
        signature = try container.decodeIfPresent(String.self, forKey: .signature)
    }
}
