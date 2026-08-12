import Foundation

/// The real shape of `GET /repos/{owner}/{repo}/releases` — confirmed live against
/// `api.github.com/repos/LiveContainer/LiveContainer/releases` before implementing, not assumed.
/// Only the fields Sideforge actually uses are declared; GitHub's response has many more.
struct GitHubRelease: Decodable {
    let tagName: String
    let name: String?
    let body: String?
    let draft: Bool
    let prerelease: Bool
    let assets: [GitHubReleaseAsset]

    private enum CodingKeys: String, CodingKey {
        case tagName = "tag_name"
        case name, body, draft, prerelease, assets
    }
}

struct GitHubReleaseAsset: Decodable {
    let name: String
    let browserDownloadURL: URL
    let size: Int64

    private enum CodingKeys: String, CodingKey {
        case name
        case browserDownloadURL = "browser_download_url"
        case size
    }

    var isIPA: Bool {
        name.lowercased().hasSuffix(".ipa")
    }
}
