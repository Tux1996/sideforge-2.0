# Architecture

## Goals

- **Modular, not monolithic.** No single giant app target. Each concern (catalog parsing, downloading, static analysis, signing, installation, secure storage, UI) is a separate local Swift package with an explicit, protocol-shaped public API.
- **Dependency injection over singletons.** Concrete implementations are constructed once, at the app's composition root, and handed to consumers as protocol values through SwiftUI's environment or plain initializers. No module reaches for global mutable state.
- **Security-critical modules are isolated and testable.** `SigningKit`, `VaultKit`, and `InstallKit` in particular are designed so their business logic can be unit tested without touching the Keychain, a real certificate, or a real device.
- **Guard is independent of Signing.** Static analysis must be able to run on an IPA before the user has picked — or even owns — a signing identity. `GuardKit` has no dependency on `SigningKit`. `SigningKit` may depend on `GuardKit`'s inspectors (e.g. to reuse Mach-O/signature inspection for post-signing verification), but never the reverse.

## Module graph

```
SideforgeCore  (models, persistence, networking primitives, logging, errors — no dependencies)
   ↑
   ├── VaultKit        (Keychain, LocalAuthentication, certificate/profile storage)
   ├── GuardKit         (static analysis: archive/Mach-O/plist/entitlement/permission/
   │                      network-indicator inspection, risk scoring — no SigningKit dep)
   ├── DownloadKit      (download manager, state machine)
   └── CatalogKit       (source providers → normalized CatalogApp)
   ↑
SigningKit  (deps: SideforgeCore, VaultKit, GuardKit)
   ↑
InstallKit  (deps: SideforgeCore)
   ↑
SideforgeUI  (deps: all of the above — SwiftUI views only, no business logic of its own)
   ↑
SideforgeApp  (the @main app target: composition root + Assets.xcassets + Info.plist)
```

Each arrow is a Swift package dependency declared in `Package.swift`; there is no way for a lower module to import a higher one — the build fails if that direction is attempted. `Packages/<Module>/Sources/<Module>` holds the implementation; `Packages/<Module>/Tests/<Module>Tests` holds Swift Testing suites.

### SideforgeCore

Shared vocabulary every other module depends on:

- **Models** — `CatalogApp`, `CatalogSource`, `SourceTrust`, `IPAManifest`, `ProvenanceRecord`, `LibraryEntry` (SwiftData `@Model`), `PipelineState`.
- **Persistence** — thin SwiftData/FileManager boundary; business logic elsewhere never touches SwiftData types directly, it goes through a small repository protocol.
- **Networking** — a typed, minimal URLSession wrapper other modules build on (no third-party HTTP client).
- **Logging** — one `OSLog`-backed `Logger` per subsystem, exposed via `Log.<subsystem>`. Nothing sensitive (P12 passwords, private keys, full entitlement dumps) is ever logged — see SECURITY.md.
- **Errors** — `SideforgeError`, a structured error protocol every module's own error enum conforms to, so the UI can always show an explanation instead of `Error -1`.
- **Utilities** — small, dependency-free helpers (hashing convenience, byte formatting).
- **Activity** — `ActivityRecord`, `ActivityKind`, and an `@Observable @MainActor` `ActivityStore` that other modules post progress events into. Phase 1's store is in-memory; persistence is added when DownloadKit/SigningKit have real work to report.

### VaultKit

Owns everything that touches a private key or biometric prompt: `SecureCredentialStore` (Keychain-backed, never plaintext), `CertificateVault` (imported `.p12`/`.mobileprovision` metadata + secure references — `KeychainCertificateVault` is the real, on-device implementation, storing files under `SideforgeStorage`'s `Vault/` directory and a small JSON metadata index, passwords in `SecureCredentialStore`), `BiometricAuthenticating` (LocalAuthentication wrapper for "require Face ID before signing"). No other module talks to `Security`/`LocalAuthentication` directly.

### GuardKit

Sideforge's static analysis engine. `RiskEngine` turns a list of rule-based `GuardFinding`s into a `GuardReport` with an explainable score and one of `RiskClassification`'s cases — **never** a bare "safe." `MalwareRuleScanner` is a protocol today; a YARA-backed implementation is Phase 7 work (see ROADMAP.md). Guard's inspectors work on raw bytes/plists/Mach-O structures and never require a signing identity to run.

`MachOInspector` reads a Mach-O's load commands directly (linked/weak dylibs, `LC_RPATH`, code-signature presence, `LC_ENCRYPTION_INFO_64`'s encryption flag) and `EntitlementsExtractor` parses the embedded code-signature `CS_SuperBlob` to read real entitlements — both are independent reimplementations against the public Mach-O/code-signature format, *not* shared code with `SigningKit`'s vendored Zsign (GuardKit cannot depend on SigningKit; the format constants are simply also documented in `SigningKit/Vendor/Zsign/Sources/ZsignC/common/mach-o.h`, which is how this format knowledge was originally confirmed). `FrameworkInspector`, `PermissionAnalyzer`, and `DomainAnalyzer` round out spec items 9–12 — each reports observable facts (a tweak-framework name, a declared permission, a URL-shaped string) and leaves the malice judgment to `RiskEngine`'s explicit scoring rules, never baking a verdict into the fact itself.

### SigningKit

`AppSigningEngine` is the only thing the rest of Sideforge knows about signing:

```swift
protocol AppSigningEngine {
    func sign(application: URL, configuration: SigningConfiguration) async throws -> SigningResult
    func verify(application: URL) async throws -> SignatureVerification
}
```

`ZsignSigningEngine` is the concrete implementation, wrapping the vendored `Zsign-Package` dependency (see THIRD_PARTY_NOTICES.md for provenance and the open licensing question on its Swift wrapper layer). Swapping in a different signing engine later means writing a new `AppSigningEngine` conformance — nothing above this layer changes.

### InstallKit

```swift
protocol AppInstaller: Sendable {
    var identifier: String { get }
    var displayName: String { get }
    func install(_ package: SignedPackage) async throws -> InstallHandoff
}
enum InstallHandoff: Sendable { case openURL(URL) }
```

**Real constraint, not an implementation detail**: iOS gives a non-jailbroken, sideloaded app no private API to silently install another `.ipa`. The mechanism every comparable tool (AltStore, SideStore, Feather) actually uses is: serve the signed IPA plus an OTA `manifest.plist` over HTTPS from somewhere the device can reach, then open `itms-services://?action=download-manifest&url=...` and let iOS's built-in OTA installer take over. `AppInstaller.install(_:)` therefore returns an `InstallHandoff` rather than performing the handoff itself — actually opening the URL is a UI-layer action (`openURL`) that InstallKit, having no UIKit/SwiftUI dependency, correctly has no business doing.

**`ManifestInstaller`** (Phase 4) is the real implementation, built from pieces `itms-services`'s HTTPS requirement forces to exist:

- **`CertificateAuthority`**: Apple ships no certificate-authority/signing API on iOS (`SecCertificateCreateWithData` only *parses* an existing DER certificate), so this hand-builds a minimal self-signed X.509v3 root CA and a CA-issued TLS leaf certificate from scratch (`DER.swift` + `X509.swift`: just the ASN.1 primitives actually needed), signed with a real on-device-generated EC P-256 key via `SecKeyCreateSignature`. The CA is persisted in Keychain and reused indefinitely (10-year validity — root CAs are exempt from Apple's TLS certificate-lifetime policy). The **leaf is regenerated fresh on every call** rather than persisted: Apple enforces a ~398-day maximum validity for TLS *leaf* certificates (confirmed empirically via a real `SecTrustEvaluateWithError` rejection), and regenerating avoids ever having to detect/track that expiry (which iOS provides no reliable API for either — see `VaultKit/P12Importer.swift`'s equivalent gap).
- **`LocalHTTPSServer`**: a loopback-only (`127.0.0.1`) HTTPS server built on `Network.framework`'s `NWListener`/`NWProtocolTLS`, with just enough hand-rolled HTTP/1.1 (GET-only, no Range, no keep-alive) to serve a small, freely-updatable table of routes. Not a general web server — one listener at a time, torn down and rebuilt on every `start`.
- **`TrustProfileGenerator`** / **`OTAManifest`**: build the `.mobileconfig` trust profile and the OTA `manifest.plist`, both real `Codable`-backed plists (`PropertyListEncoder`, `.xml` format), not string templating.
- **`itms-services://?action=download-manifest&url=...`** for app installs; a plain `https://.../*.mobileconfig` URL served with `Content-Type: application/x-apple-aspen-config` for the one-time trust setup.

**A non-obvious, empirically-discovered gotcha worth documenting explicitly**: `QLPreviewController` (SwiftUI's `.quickLookPreview`) does **not** offer an "Install Profile" action for an arbitrary local `.mobileconfig` file — only Safari (or Mail) loading a URL with the correct `application/x-apple-aspen-config` content type triggers that flow. `InstallationSettingsView` therefore hands a *URL* to `openURL` (routed to Safari, since Sideforge claims no universal link for `127.0.0.1`), not a local file to QuickLook.

**A second one**: `openURL` backgrounds Sideforge almost immediately once Safari (or the OS installer) takes over, and iOS suspends backgrounded apps within seconds — which kills `LocalHTTPSServer`'s listener mid-request unless the handoff is wrapped in a `UIApplication.beginBackgroundTask` (see `SideforgeUI/BackgroundHandoff.swift`). Without it, the failure mode isn't a certificate warning, it's Safari reporting "the server stopped responding" — confirmed by hitting it directly during development.

**Real, unresolved verification gap**: neither the OTA install handoff nor the `.mobileconfig` trust-profile install can be exercised end-to-end in the iOS Simulator — there is no OS-level installer daemon or profile-install UI there, matching the same class of limitation as `itms-services` generally. `InstallKit`'s own test suite proves every component correct in isolation (certificate generation/validation against real `openssl`/`SecTrustEvaluateWithError`, the HTTPS server's real TLS round-trip, the manifest/profile content-types and structure); whether a real device's Settings app actually completes the profile install, or a real device's OTA installer actually completes an app install, can only be verified by a user on their own hardware.

### DownloadKit / CatalogKit

`CatalogKit` normalizes AltStore (AltSource) feeds, GitHub Releases, direct IPA URLs, local file imports, and Sideforge Sources into one `CatalogApp` shape via a `SourceProvider` protocol — the UI never branches on where an app came from. Real as of Phase 5:

- **`AltSourceProvider`**: real AltSource JSON parsing — schema verified live against real feeds (`AltSourceio/AltSource`, `Randomblock1/altstore`, `apps.sidestore.io`) before implementing, not assumed. Accepts both the current `versions[]`-array format and the still-widely-used legacy flat-fields format; even the per-entry release-notes key name (`versionDescription` per AltStore's own docs vs. `localizedDescription`, confirmed live on `apps.sidestore.io`) isn't consistent across real feeds, so both are accepted. `LenientArray<Element>` decodes each array element independently and drops ones that fail, so one malformed app entry doesn't blank a whole feed — its naive `try? container.decode` implementation infinite-loops (confirmed empirically: `JSONDecoder`'s unkeyed container does not advance its cursor when `decode` throws), so it instead wraps each element in an always-succeeding decoder that swallows the error internally, which is what actually advances the cursor.
- **`GitHubReleasesSourceProvider`**: scans a repo's real Releases API (`GET /repos/{owner}/{repo}/releases`, schema confirmed live) for `.ipa` assets, one `CatalogApp` per asset (a release can legitimately ship more than one, e.g. `LiveContainer.ipa` + `LiveContainer+SideStore.ipa`). No auth token support — unauthenticated GitHub API calls are limited to 60/hour, a real, documented, and currently unaddressed limitation.
- **`SideforgeSourceProvider`**: Sideforge's own format, reusing AltSource's per-app shape under a `{schemaVersion, apps, signature}` envelope. **Unsigned in this phase** — `signature` is decoded but never verified; ROADMAP.md places real signature verification in Phase 7, so a Sideforge Source carries no more inherent trust today than any other HTTPS feed.
- **`JSONSourceRepository`**: persists the user's added `CatalogSource`s to `Cache/sources.json`, same JSON-index pattern as `VaultKit/KeychainCertificateVault.swift`.
- **`URLSessionDownloadManager`** (`DownloadKit`): the real `DownloadManager` — a dedicated `URLSession` plus a small `NSObject`-conforming delegate class bridging callbacks into the actor (same shape as `InstallKit/LocalHTTPSServer.swift`'s connection handling). Verifies SHA-256 against `CatalogApp.declaredSHA256` when a source declares one. **Foreground only**: a true OS-level `URLSessionConfiguration.background` session needs `UIApplicationDelegateAdaptor`/`handleEventsForBackgroundURLSession` wiring whose correctness can't be verified in this environment — a deliberate, documented gap, not an oversight.

`SideforgeUI`'s `DiscoverView` aggregates every added source's apps into one searchable list (a source that fails to fetch shows an inline note rather than hiding every other app); `CatalogAppDetailView` drives a download and then feeds the result through the exact same `IPAImportInspection` → `ImportedAppView` → `SignSheet` path a local file import uses — no separate code path for catalog-sourced apps.

### SideforgeUI

SwiftUI only. Four root destinations — Discover, Library, Activity, Settings — each a thin view over state owned by observable types constructed at the composition root and passed down, gated behind a first-launch `OnboardingView` (`@AppStorage("hasCompletedOnboarding")`, Phase 6).

**`DesignSystem/`** (Phase 6): a real, small design system, not custom-drawn chrome —
- `RiskStyle.swift`/`SourceTrustStyle.swift`: computed-only extensions on `GuardKit.RiskClassification`/`SideforgeCore.SourceTrust` giving each a `color`/`systemImage`. Risk colors are deliberately conventional traffic-light semantics (green → red, via `Assets.xcassets` colorsets `RiskLow`…`RiskKnownThreat`/`RiskIncomplete`) rather than brand-distinctive — a security risk indicator is the one place instant comprehension should beat identity.
- `AppIconView.swift`: a deterministic gradient + initials placeholder (real `.ipa` icon extraction — `Assets.car` parsing — still has no public API, an unresolved gap since Phase 2). `AppIconStyle`'s `initials`/`gradientColors`/`stableHash` are pulled out as pure functions specifically so they're unit-testable; `stableHash` exists because `String.hashValue` is randomized per process launch (confirmed real Swift behavior), which would otherwise give the same app a different color every relaunch.
- `RiskBadge.swift`/`GuardScoreGauge.swift`: the concrete "Guard report" visual-quality items — a colored pill and a circular score ring, both pure presentation over the real `GuardReport` `RiskEngine` already computes.
- `CardBackground.swift`: a `.cardStyle()` modifier using SwiftUI's own `.regularMaterial` rather than `Color(uiColor:)` — deliberately UIKit-free so the file (and so the whole `SideforgeUI` target) stays buildable wherever pure-Swift tooling needs it, unlike `BackgroundHandoff.swift`, which is genuinely iOS-only.

`SideforgeUI` has no `swift test` support (unlike every backend package) because of that real `UIKit` dependency in `BackgroundHandoff.swift` — its first test target, `SideforgeUITests` (covering `AppIconStyle`'s pure logic), is wired directly into `project.yml`/the Xcode scheme instead, verified via the same `xcodebuild test` path as `SideforgeAppTests`.

### SideforgeApp

The actual Xcode app target. `SideforgeAppApp` (`@main`) is the composition root: it constructs the concrete `VaultKit`/`GuardKit`/`ActivityStore` instances and injects them into `SideforgeUI`'s root view via the SwiftUI environment. It owns `Assets.xcassets` and `Info.plist`; it contains no business logic.

## Storage layout

```
Sideforge/
├── Originals/     # unmodified downloaded/imported IPAs
├── Signed/        # Sideforge-signed IPAs — never overwrites Originals/
├── Imports/        # user-picked files awaiting processing
├── Reports/        # persisted GuardReport JSON
├── Cache/          # re-derivable data (thumbnails, parsed manifests)
├── Temporary/     # extraction workspaces, cleaned aggressively
├── Vault/          # non-secret certificate/profile metadata + copied .p12/.mobileprovision files
└── Rules/          # bundled + user YARA-equivalent rule packages (Phase 7)
```

`SideforgeCore.SideforgeStorage` resolves this tree (rooted at `Application Support/Sideforge/`) and creates every subdirectory up front. Certificates and private key material never live in this tree in plaintext — `.p12`/`.mobileprovision` files in `Vault/` are the imported files themselves (not secrets on their own), but their passwords live only in Keychain via `SecureCredentialStore`. See VaultKit above and SECURITY.md.

## Operation / Activity model

Every long-running action (download, Guard scan, sign, install) is represented as an `ActivityRecord` with a `PipelineState`. Modules never talk to the UI directly; they post state transitions to `ActivityStore`, and `SideforgeUI` observes it. This is what lets a user navigate away from a screen without losing progress.

## ZIP handling (Phase 2)

Apple ships no public ZIP read/write API on iOS, and the vendored Zsign engine only signs an already-extracted `.app` folder (its own doc comment: "Signs a folder"), not a raw `.ipa` — its zip/unzip code (`archive.cpp`/minizip) was deliberately not vendored (see `SigningKit/Vendor/Zsign/NOTICE.md`). So Sideforge owns both directions itself: `SideforgeCore.ZIPReader` (central directory parsing, store/deflate via `Compression`'s `COMPRESSION_ZLIB`, the size/entry-count/path-traversal limits spec item 7 requires) and `SideforgeCore.ZIPWriter` (repackaging a signed `.app` folder back into a `.ipa`). This is a small, own implementation rather than a third-party dependency — deliberate, see the Phase 2 commit. Verified against a real independent implementation (`/usr/bin/zip`), not just round-tripped against itself — see `ZIPReaderWriterRoundTripTests.readsArchiveProducedBySystemZipTool`.

## Core IPA pipeline (Phase 2) and Guard (Phase 3)

`GuardKit.ArchiveInspector` + `PlistInspector` extract an IPA and parse its manifest; `StructuralInspector` ties every inspector together (`MachOInspector`, `EntitlementsExtractor`, `FrameworkInspector`, `PermissionAnalyzer`, `DomainAnalyzer`) into the real `GuardFinding` set spec items 7–12 ask for — the only thing still not real is rule-based malware matching (YARA, Phase 7), and the report says so via an explicit informational finding rather than implying a deeper scan happened. `SigningKit.SigningPipeline` orchestrates `Extract → Sign → Verify → Repackage → SHA-256` end to end, reporting progress to `ActivityStore`, and computes a real entitlement diff (spec item 10) by running `EntitlementsExtractor` against the app both before and after signing. Ad-hoc signing (no certificate required) is exercised end-to-end by real integration tests (`SigningPipelineTests.adHocSigningSucceedsEndToEnd`, `.computesRealEntitlementDiffAcrossSigning`) against `clang`-compiled and `codesign`-signed fixtures; certificate-based signing uses the same pipeline but can only be verified by a user with their own Apple Developer certificate.
