import Foundation

/// Reverse-DNS bundle identifier check for the Sign sheet's override field. Catching a typo here
/// is much kinder than letting signing "succeed" and installing an app iOS then refuses to launch.
enum BundleIdentifierValidator {
    /// Dot-separated, every segment non-empty and made of letters, digits, or hyphens. No
    /// wildcards (those belong in provisioning profiles, not in an app's own identifier).
    static func isValid(_ identifier: String) -> Bool {
        guard !identifier.isEmpty, identifier.count <= 155 else { return false }
        let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-")
        return identifier.split(separator: ".", omittingEmptySubsequences: false).allSatisfy { segment in
            !segment.isEmpty && segment.unicodeScalars.allSatisfy { allowed.contains($0) }
        }
    }
}
