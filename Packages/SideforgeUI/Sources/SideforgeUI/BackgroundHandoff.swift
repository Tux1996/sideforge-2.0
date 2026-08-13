import UIKit

/// Opening a URL via `openURL` backgrounds Sideforge almost immediately (Safari, or the OS OTA
/// installer, becomes the foreground app) — but the URL being opened points back at Sideforge's
/// own local HTTPS server (`InstallKit.LocalHTTPSServer`), which only keeps serving requests as
/// long as this process is actually running. iOS suspends backgrounded apps within seconds
/// unless a background task extends that window — confirmed empirically in the Simulator: without
/// this, the fetch doesn't fail with a certificate warning, it fails with "Safari couldn't open
/// the page because the server stopped responding," because the process was frozen mid-request.
///
/// Call this immediately before every `openURL` that hands a `127.0.0.1` URL to another app.
/// Ended only by the system's own expiration handler (roughly a 30-second grace period) rather
/// than a fixed sleep after starting it — that avoids guessing a duration that might cut off a
/// slower fetch.
@discardableResult
func beginLocalServerHandoffBackgroundTask() -> UIBackgroundTaskIdentifier {
    // The expiration handler closure needs to reference the identifier returned by the very
    // `beginBackgroundTask` call it's passed to — a plain `var` captured before that assignment
    // completes trips Swift 6's "sending risks a data race" check. A small reference-type box
    // sidesteps it: the closure captures the box itself, and `box.id` is filled in afterward.
    // Phase 8 concurrency review: `@unchecked` is justified here, not just asserted — both
    // writers of `box.id` run on the main thread. `beginBackgroundTask` itself is called (and
    // returns, completing the assignment below) from this function's caller, always a SwiftUI
    // view action (implicitly main-actor); Apple documents the expiration handler as always
    // invoked on the main thread too. There's no actual concurrent access, only a mutation
    // pattern the type system can't prove is single-threaded on its own.
    final class Box: @unchecked Sendable {
        var id: UIBackgroundTaskIdentifier = .invalid
    }
    let box = Box()
    box.id = UIApplication.shared.beginBackgroundTask(withName: "com.sideforge.app.local-server-handoff") {
        UIApplication.shared.endBackgroundTask(box.id)
    }
    return box.id
}
