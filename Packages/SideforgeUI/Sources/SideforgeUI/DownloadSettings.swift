import Foundation

/// `URLSessionDownloadManager` (`DownloadKit`) already accepts a `URLSessionConfiguration` at
/// construction — no `DownloadKit` changes needed to make this real. `AppDependencies` reads
/// this once at launch to set `httpMaximumConnectionsPerHost` before building the manager, so
/// (like every `URLSession`-level setting) a change here takes effect from the next launch, not
/// instantly — the manager/session is a singleton built once at the composition root, not
/// something this screen can reach into and reconfigure live.
public enum DownloadSettings {
    private static let maxConcurrentDownloadsKey = "downloads.maxConcurrentDownloads"
    public static let defaultMaxConcurrentDownloads = 3
    public static let maxConcurrentDownloadsRange = 1...6

    public static var maxConcurrentDownloads: Int {
        get {
            let stored = UserDefaults.standard.integer(forKey: maxConcurrentDownloadsKey)
            return maxConcurrentDownloadsRange.contains(stored) ? stored : defaultMaxConcurrentDownloads
        }
        set { UserDefaults.standard.set(newValue, forKey: maxConcurrentDownloadsKey) }
    }
}
