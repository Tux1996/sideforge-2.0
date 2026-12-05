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

Sideforge's static analysis engine. `RiskEngine` turns a list of rule-based `GuardFinding`s into a `GuardReport` with an explainable score and one of `RiskClassification`'s cases — **never** a bare "safe." Guard's inspectors work on raw bytes/plists/Mach-O structures and never require a signing identity to run. `MalwareRuleScanner`'s real implementation, `GuardReportDiff`/`GuardReportStore` (the Security Diff feature), and `ReputationProvider` are Phase 7 work — see below.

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

**Real constraint, not an implementation detail**: iOS gives a non-jailbroken, sideloaded app no private API to silently install another `.ipa`. The mechanism every comparable tool (AltStore, SideStore, Feather) actually uses is: serve the signed IPA plus an OTA `manifest.plist` over HTTPS from somewhere the device can reach, then open `itms-services://?action=download-manifest&url=...` and let iOS's built-in OTA installer take over. `AppInstaller.install(_:)` therefore returns an `InstallHandoff` rather than performing the handoff itself — actually opening the URL is a UI-layer action that InstallKit, having no UIKit/SwiftUI dependency, correctly has no business doing.

**The original Phase 4 design — a self-issued on-device root CA (`CertificateAuthority`, hand-rolled X.509v3 via `DER.swift`/`X509.swift`) plus a loopback `LocalHTTPSServer` and a user-installed `.mobileconfig` trust profile — was built, fully tested in isolation, and confirmed *not to work* via real-device testing.** `itms-services` refuses to fetch from a certificate that isn't chained to Apple's factory-trusted root list; a certificate the user has manually trusted via Certificate Trust Settings satisfies every other purpose (Safari, a plain `URLSession` request from Sideforge itself) but not this specific OS-level install flow — confirmed by live `devicectl --console` logging showing zero inbound connections ever reaching the local server, across multiple clean test runs, regardless of hostname (`127.0.0.1` vs. `localhost`, both tried) or two independently-fixed real bugs along the way. Research (this project's own earlier prototype, `Tux1996/sideforge`, and Feather's current source) confirms this is a known platform constraint other sideloading tools all route around by *not* using a self-signed CA at all — not something fixable by changing how Sideforge builds its certificate.

**`RelayInstaller`** (superseding `ManifestInstaller`) is the real implementation now: it uploads the signed IPA to a user-configured relay server over a real, publicly-trusted-HTTPS connection, and installs from the `itms-services://` URL that server hands back.

- The relay server is the user's own infrastructure, not something Sideforge operates — configured in Settings → Installation (`RelayInstallSettingsView`) as a base URL (`UserDefaults`) and a shared secret (`VaultKit.SecureCredentialStore`, alongside the VirusTotal API key).
- `RelayInstaller.install(_:)` builds a hand-rolled `multipart/form-data` request (`MultipartFormDataBuilder` — no third-party HTTP client dependency, same "hand-roll a focused, tested implementation against a real spec" pattern as the ZIP reader/writer and the now-removed DER/X.509 encoder) to `POST {baseURL}/api/ota/upload-signed`, with the shared secret in an `X-Sideforge-Relay-Secret` header, and decodes back `{fileName, manifestUrl, itmsUrl}`.
- The reference deployment (documented in the relay server's own README, not this repo) is a small addition to `Tux1996/sideforge`'s existing Fastify backend — already reachable over Tailscale Serve with an automatic Let's Encrypt certificate, the same real, publicly-trusted-HTTPS origin `itms-services` requires. That backend's role for Sideforge 2.0 is deliberately narrow: relaying an already-signed, already-Guard-scanned IPA for install, nothing else — catalog browsing, Guard analysis, and signing all still happen entirely on-device in Sideforge 2.0 itself, unaffected by this.
- `checkTrustStatus()`/trust-profile install, `CertificateAuthority`, `LocalHTTPSServer`, `TrustProfileGenerator`, and `OTAManifest` (the Swift-side manifest builder — the relay server builds its own now) were deleted along with `ManifestInstaller`, not left in place unused: real-device testing proved they can never work for this purpose, and this project's standing convention is to delete confirmed-dead code rather than carry it forward "just in case."

**Real, remaining verification gap**: the OTA install handoff still can't be exercised in the iOS Simulator — no OS-level installer daemon exists there, unchanged from every earlier phase's note on this. `InstallKit`'s test suite proves `RelayInstaller`'s request construction, multipart body structure, and response handling correct via a stub HTTP client; whether a real relay server, reachable and correctly configured, actually completes a real install can only be verified by the user on their own device against their own infrastructure.

### DownloadKit / CatalogKit

`CatalogKit` normalizes AltStore (AltSource) feeds, GitHub Releases, direct IPA URLs, local file imports, and Sideforge Sources into one `CatalogApp` shape via a `SourceProvider` protocol — the UI never branches on where an app came from. Real as of Phase 5:

- **`AltSourceProvider`**: real AltSource JSON parsing — schema verified live against real feeds (`AltSourceio/AltSource`, `Randomblock1/altstore`, `apps.sidestore.io`) before implementing, not assumed. Accepts both the current `versions[]`-array format and the still-widely-used legacy flat-fields format; even the per-entry release-notes key name (`versionDescription` per AltStore's own docs vs. `localizedDescription`, confirmed live on `apps.sidestore.io`) isn't consistent across real feeds, so both are accepted. `LenientArray<Element>` decodes each array element independently and drops ones that fail, so one malformed app entry doesn't blank a whole feed — its naive `try? container.decode` implementation infinite-loops (confirmed empirically: `JSONDecoder`'s unkeyed container does not advance its cursor when `decode` throws), so it instead wraps each element in an always-succeeding decoder that swallows the error internally, which is what actually advances the cursor.
- **`GitHubReleasesSourceProvider`**: scans a repo's real Releases API (`GET /repos/{owner}/{repo}/releases`, schema confirmed live) for `.ipa` assets, one `CatalogApp` per asset (a release can legitimately ship more than one, e.g. `LiveContainer.ipa` + `LiveContainer+SideStore.ipa`). No auth token support — unauthenticated GitHub API calls are limited to 60/hour, a real, documented, and currently unaddressed limitation.
- **`SideforgeSourceProvider`**: Sideforge's own format, reusing AltSource's per-app shape under a `{schemaVersion, apps, signature}` envelope. As of Phase 7, `verifySource(_:)` checks a real `Curve25519` signature — see below; a source with no stored publisher key or no `.sig` response still carries no more inherent trust than any other HTTPS feed.
- **`JSONSourceRepository`**: persists the user's added `CatalogSource`s to `Cache/sources.json`, same JSON-index pattern as `VaultKit/KeychainCertificateVault.swift`.
- **`URLSessionDownloadManager`** (`DownloadKit`): the real `DownloadManager` — a dedicated `URLSession` plus a small `NSObject`-conforming delegate class bridging callbacks into the actor. Verifies SHA-256 against `CatalogApp.declaredSHA256` when a source declares one. **Foreground only**: a true OS-level `URLSessionConfiguration.background` session needs `UIApplicationDelegateAdaptor`/`handleEventsForBackgroundURLSession` wiring whose correctness can't be verified in this environment — a deliberate, documented gap, not an oversight.

`SideforgeUI`'s `DiscoverView` aggregates every added source's apps into one searchable list (a source that fails to fetch shows an inline note rather than hiding every other app); `CatalogAppDetailView` drives a download and then feeds the result through the exact same `IPAImportInspection` → `ImportedAppView` → `SignSheet` path a local file import uses — no separate code path for catalog-sourced apps.

### SideforgeUI

SwiftUI only. Four root destinations — Discover, Library, Activity, Settings — each a thin view over state owned by observable types constructed at the composition root and passed down, gated behind a first-launch `OnboardingView` (`@AppStorage("hasCompletedOnboarding")`, Phase 6).

**`DesignSystem/`** (Phase 6): a real, small design system, not custom-drawn chrome —
- `RiskStyle.swift`/`SourceTrustStyle.swift`: computed-only extensions on `GuardKit.RiskClassification`/`SideforgeCore.SourceTrust` giving each a `color`/`systemImage`. Risk colors are deliberately conventional traffic-light semantics (green → red, via `Assets.xcassets` colorsets `RiskLow`…`RiskKnownThreat`/`RiskIncomplete`) rather than brand-distinctive — a security risk indicator is the one place instant comprehension should beat identity.
- `AppIconView.swift`: a deterministic gradient + initials placeholder (real `.ipa` icon extraction — `Assets.car` parsing — still has no public API, an unresolved gap since Phase 2). `AppIconStyle`'s `initials`/`gradientColors`/`stableHash` are pulled out as pure functions specifically so they're unit-testable; `stableHash` exists because `String.hashValue` is randomized per process launch (confirmed real Swift behavior), which would otherwise give the same app a different color every relaunch.
- `RiskBadge.swift`/`GuardScoreGauge.swift`: the concrete "Guard report" visual-quality items — a colored pill and a circular score ring, both pure presentation over the real `GuardReport` `RiskEngine` already computes.
- `CardBackground.swift`: a `.cardStyle()` modifier using SwiftUI's own `.regularMaterial` rather than `Color(uiColor:)` — deliberately UIKit-free so the file (and so the whole `SideforgeUI` target) stays buildable wherever pure-Swift tooling needs it, unlike `LibraryView.swift`, which imports `UIKit` directly (see below) and is genuinely iOS-only.

`SideforgeUI` has no `swift test` support (unlike every backend package) because of that real `UIKit` dependency — `LibraryView.swift` calls `UIApplication.shared.open(_:options:completionHandler:)` directly rather than SwiftUI's `openURL` environment action, which is unreliable for special URL schemes like `itms-services://` on recent iOS versions (confirmed via developer reports and empirically, during the Install relay-server work: `UIApplication.shared.open` without an explicit completion handler silently no-ops the same way). `SideforgeUI`'s first test target, `SideforgeUITests` (covering `AppIconStyle`'s pure logic), is wired directly into `project.yml`/the Xcode scheme instead, verified via the same `xcodebuild test` path as `SideforgeAppTests`.

**Settings completion** (post-Phase-8): six previously-placeholder Settings screens became real — `SigningDefaultsView`, `AppearanceView`, `StorageView`, `DownloadsView`, `SideforgeGuardSettingsView`, `PrivacyView` — each backed by a small settings-value type (`SigningDefaultsSettings`/`GuardSettings`/`DownloadSettings`: plain `UserDefaults`, read fresh at the point of use; `AppearanceSettings`: `@AppStorage`, live-reactive, since color scheme must apply instantly app-wide unlike the others). None of these touch `GuardKit`/`DownloadKit`/`SigningKit` internals — every effect is either composition-root wiring (`AppDependencies` reads `DownloadSettings` once to configure `URLSessionDownloadManager`'s session) or reuses an already-tested lower-layer API (`SignSheet` layers a pinned cert/profile preference on top of `SigningKit`'s existing default-selection heuristic, never replacing it). `PrivacyActivityLog` (JSON-backed, `Cache/`, capped at 50 entries) closes a gap SECURITY.md's Phase 7 edit had flagged as not yet implemented, made real alongside a previously-unwired "Check Reputation" action on `ImportedAppView` — `SideforgeDependencies.currentReputationProvider()` existed since Phase 7 but had no caller anywhere in the app until this.

**Install: relay-server pivot** (post-Phase-8): see the `InstallKit` section above for the full account — `ManifestInstaller`'s self-issued on-device CA, built and fully tested in Phase 4, was confirmed via real-device testing to be fundamentally incompatible with `itms-services`, not merely buggy. `RelayInstaller` replaces it; Settings → Installation (`RelayInstallSettingsView`, replacing `InstallationSettingsView`) now configures a user-owned relay server instead of showing a trust-profile status. `SideforgeDependencies.installer` (a stored, exactly-one-instance `ManifestInstaller`) became `currentInstaller()`, a computed-fresh-per-call method returning `nil` when unconfigured — the same pattern `currentReputationProvider()` already established, now with two call sites instead of one.

**UX pass** (post-Phase-8, three batches): the review-driven improvements that turned the screens from "functional" into "complete":

- *Library lifecycle.* `SideforgeCore.LibraryFiles` is the one place that knows how a `LibraryEntry` maps to files (`Signed/`, `Originals/`, `Reports/`). Deleting an entry removes them; re-signing deletes the previous signed IPA; Settings → Storage → "Remove Orphaned Files" cleans anything unreferenced (skipping files touched in the last 24 h so an import in progress is never removed). Before this, `Signed/` and `Originals/` only ever grew.
- *Honest Activity.* `PipelineState.handedOff` is the last thing Sideforge can truthfully say about an install (iOS's installer was opened; whether the user confirmed it is invisible to us) — distinct from `.installed`. `ActivityRecord.isFinished` marks each *kind* of record finished at its own last step, so finished download/scan/sign rows are clearable too. Failure reasons are shown.
- *Signing expiry.* `LibraryEntry` records `signingExpiresAt` (earlier of certificate and profile expiry), the catalog `iconURL`, and the Guard verdict. `SigningExpiry` (pure, tested) drives the Library's "Expires in N days" line; Re-sign reopens the stored original (`IPAImportInspection` no longer deletes a file it's asked to import from its own destination).
- *Setup status.* `SetupStatus` (pure, tested) reports what's missing before signing/installing work; the Library's "Get Ready" card and Settings' row subtitles read from it.
- *Open in Sideforge.* `.ipa` is declared as a document type (`project.yml` `info:` properties, merged with the generated plist) and `SideforgeRootView.onOpenURL` runs the file through the identical import + Guard inspection as Discover — a shortcut into that flow, never around it.
- *Install progress.* `AppInstaller.install(_:progress:)`; `RelayInstaller` reports upload progress and pre-checks `/health` so an unreachable relay fails in seconds.
- *Discover.* `CatalogKit.CatalogCache` (per-source, under `Cache/catalog/`, disposable) gives stale-while-revalidate: cached apps show instantly, sources refresh concurrently, a failing source keeps its cached apps. `SideforgeCore.VersionComparator` (numeric, `v`-prefix- and pre-release-aware) powers "Update available" against the Library. Detail screens show screenshots, size, and a minimum-iOS warning.
- *Guard report.* Findings are ordered worst-first (`FindingOrdering`), carry severity glyphs, and the Sign button is pinned.
- *Polish.* iOS 18+ gets `.sidebarAdaptable` tabs (a sidebar on iPad; iOS 17 keeps the bottom bar), the Guard score ring animates in, install handoff/errors have haptics, release notes render their Markdown, and `TrustLabel`/`RiskBadge` use an `HStack` instead of `Label` (inside a `List` row, `Label` reserves a wide icon column that left a large gap).
- *Expiry reminders.* `ExpiryReminderPlanner` (pure, tested) decides when to notify (48 h and 12 h before `signingExpiresAt`, skipping times already past); `SideforgeUI.ExpiryReminders` schedules them as local notifications on sign, cancels on delete, and re-plans everything at launch. Permission is requested lazily (first sign, or Settings → Advanced → Send Test Reminder). Nothing leaves the device.
- *One-tap update.* When `CatalogLibraryMatcher` reports a newer catalog version, the detail screen leads with "Update to X": download → the usual Guard inspection → `ImportedAppView(autoPresentSign:)` opens the Sign sheet itself (after the high-risk confirmation, with the Security Diff interstitial still shown if the new scan differs from the installed one). It saves taps, not checks — no step of the normal flow is skipped.
- *Less clutter.* `GitHubReleasesSourceProvider.latestPerApp` collapses a repository's release history to one entry per app — the newest stable build, falling back to the newest pre-release only if an app never had a stable one. Discover's empty state also shows the Get Ready checklist, and a large import can be cancelled (checked between copy, scan and result; a cancelled import removes its half-imported copy from `Originals/`).
- *Devices.* Settings → Devices reads the UDIDs already parsed from imported provisioning profiles (`DeviceCoverage`, pure and tested) and shows which profiles cover each phone, with user-chosen names. iOS has no public API for an app's own UDID, so "this phone" is whatever the user tells it (one tap on the matching row, or paste); with that set, the profile list and the Sign sheet warn when the chosen profile doesn't list this phone — the "profile cannot be installed on this device" error caught before signing. It's read-only by design: registering a device needs an Apple Developer login Sideforge doesn't use.
- *Discover search.* The field is pinned under the title. `CatalogSearchIndex` (pure, tested) pre-folds each app's text once, requires every typed word to match, and ranks name matches above developer, source and bundle-ID matches; filtering waits for a 150 ms pause in typing, and each new result set gets a fresh `List` so it opens at the top. Large feeds repeat bundle identifiers, so providers pass results through `uniquingIDs()` to keep row identity unique.
- *Version grouping.* `CatalogAppGroup` (CatalogKit, tested) collapses entries that share a source, bundle identifier and name into one Discover row showing the newest by `VersionComparator`. It is never silent: a notice heads the list, grouped rows carry an "N versions grouped" badge, and the detail screen opens every build (`CatalogVersionsView`). Entries without a bundle identifier, differently named builds and other sources' copies stay separate. Search matches against every build, then lists each app once.
- *Dead download links.* `URLSessionDownloadManager` fails a download whose reply is an error status, or a web page that isn't a ZIP, instead of saving it as an IPA; `DownloadTask.failureReason` carries the explanation to the detail screen and Activity.
- *Recommended sources.* Besides SideStore's own feeds, `RecommendedSources.all` carries feeds published by app developers themselves (on AltStore's Trusted Sources page, or hosted on or linked from the project's own site or repository). Offered from Discover's empty state and both Add menus; they start `.unverified` like any other source.
- *Bug fixed along the way:* "Clear Cache" used to delete the whole of `Cache/`, including `sources.json` (the user's added sources) and the privacy log. `SideforgeStorage.clearDisposableCache()` now keeps `persistentCacheFileNames`.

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

`GuardKit.ArchiveInspector` + `PlistInspector` extract an IPA and parse its manifest; `StructuralInspector` ties every inspector together (`MachOInspector`, `EntitlementsExtractor`, `FrameworkInspector`, `PermissionAnalyzer`, `DomainAnalyzer`, and as of Phase 7 `MalwareRuleScanner`) into the real `GuardFinding` set spec items 7–12 ask for. `SigningKit.SigningPipeline` orchestrates `Extract → Sign → Verify → Repackage → SHA-256` end to end, reporting progress to `ActivityStore`, and computes a real entitlement diff (spec item 10) by running `EntitlementsExtractor` against the app both before and after signing. Ad-hoc signing (no certificate required) is exercised end-to-end by real integration tests (`SigningPipelineTests.adHocSigningSucceedsEndToEnd`, `.computesRealEntitlementDiffAcrossSigning`) against `clang`-compiled and `codesign`-signed fixtures; certificate-based signing uses the same pipeline but can only be verified by a user with their own Apple Developer certificate.

## Advanced Security (Phase 7)

### Rule-based malware matching — `GuardKit/RuleEngine/`

`MalwareRuleScanner`'s real implementation, `RuleBasedMalwareRuleScanner`, is a hand-rolled, **YARA-inspired, not YARA-compatible** engine: `MalwareRule`s (JSON) declare byte/ASCII-string `RulePattern`s and a `.all`/`.anyOfCount(n)` match requirement; matching uses Foundation's own `Data.range(of:)` (a real public API exists here, unlike ZIP/DER/Mach-O, so no hand-rolled search was written) over a memory-mapped read of the binary. `libyara` is a large C library with no SwiftPM distribution and no realistic path to vendor/verify in this environment — ROADMAP.md's own "YARA (or an equivalent rule engine)" wording leaves the exact engine open, and this follows the same pattern as this codebase's other hand-rolled formats: a focused, own, tested implementation against the real need, not a vendored dependency. This is stated plainly, not glossed over, in SECURITY.md.

`RuleFileLoader.loadRules(from:)` reads every `*.json` file in `SideforgeStorage.Directory.rules` (reserved since Phase 1), tolerating one malformed rule or file without failing the whole load — the same philosophy `CatalogKit.LenientArray` already uses. `BundledMalwareRules` ships 2–3 explicitly-illustrative starter rules (not a real malware database — Sideforge has no corpus to build one from) as a Swift string constant, written out as an ordinary file the first time `Rules/` is empty (composition root, `SideforgeAppApp.swift`) so it's visible/editable/deletable exactly like a user-imported rule file, not invisibly baked into the binary.

`StructuralInspector.inspect` (now `async throws`) scans the main executable and every discovered framework/dylib with the loaded scanner, merging per-rule matches across binaries into one finding per rule id (`mergeRuleFindings`, the same shape as the pre-existing `mergeIndicators`). It always appends one honest trailing finding: `"...-ran"` naming how many rules were checked (even on zero matches, so "checked, found nothing" is never confused with "didn't check"), or `"...-no-rules-loaded"` when the directory is empty.

### Security Diff — `GuardReportDiff` + `GuardReportStore`

`GuardReportDiff.compute(previous:current:)` mirrors `EntitlementDiff`'s exact shape: findings are diffed by `id` into added/removed/changed/unchanged, comparing only `severity`/`scoreImpact`/`indicatesKnownThreat` (not `evidence`/`explanation` text, which legitimately varies scan-to-scan without being security-relevant). `GuardReportStore` persists a `GuardReport` to `SideforgeStorage.Directory.reports` (reserved since Phase 1) keyed by the signed artifact's SHA-256; `LibraryEntry.installedGuardReportPath` remembers which report belongs to what's currently installed.

`SignSheet.sign()` is the trigger point: before signing, if the app is already in the Library and has a prior report, it computes the diff and — if non-empty — shows `SecurityDiffView` as an interstitial (headline: newly-added negative findings; then resolved negative findings; then changed entries; a top banner with the score delta) before the user commits to signing the update. This surfaced a real, previously-latent bug: `LibraryEntry.id` is `@Attribute(.unique)` on the bundle identifier, so re-signing an already-installed app was always at risk of a duplicate-insert conflict — `sign()` now fetches the existing entry first and mutates it in place (SwiftData objects are reference types; re-`insert`ing an already-tracked object is a legal no-op that just persists the mutation) rather than constructing a new one.

### Cryptographically signed Sideforge Sources — `CatalogKit`

`SideforgeSourceSigner`/`SideforgeSourceVerifier` use `CryptoKit.Curve25519.Signing` (native, no third-party dependency) over the **raw fetched feed bytes**, not a re-serialized or in-document-blanked version — the signature is delivered as a sibling `<feedURL>.sig` resource. This avoids a brace-depth-aware scanner that would otherwise be needed to blank a `signature` field inside the JSON without risking corruption on a coincidentally-named nested field — real, easy-to-get-subtly-wrong parsing for no real security benefit over just signing everything.

Trust is **trust-on-first-use**: `CatalogSource.publisherPublicKeyBase64` is set by the user pasting the publisher's key when adding a `.sideforgeSource` (`AddSourceSheet`) — the SSH `known_hosts` model, not an auto-fetch from the same untrusted host being verified. `SourcesView`'s "Verify" swipe action calls `SideforgeSourceProvider.verifySource(_:)`, which can only ever **raise** `SourceTrust` up to `.verifiedCommunity` (never `.official`, never a downgrade) on a match; a mismatch or missing signature is surfaced via `SourceVerificationStatus` without silently changing trust either way.

### Reputation providers — `ReputationProvider`

`ReputationProvider` (`GuardKit`) is hash-only by design — its one method takes a SHA-256, never a file. `VirusTotalReputationProvider` (`GuardKit/Reputation/`, using its own small `ReputationHTTPClient` DI seam — deliberately not `CatalogKit.HTTPClient`, since `GuardKit` and `CatalogKit` are dependency siblings and a shared protocol name risks ambiguity in any file importing both) calls VT's public API v3 hash-lookup endpoint with a user-supplied key (never bundled) stored via `SecureCredentialStore`. `ReputationThresholdPolicy` is the one place a detection ratio can set `indicatesKnownThreat: true` — requiring both a minimum ratio *and* a minimum absolute engine count, so a tiny-denominator result (e.g. "2 of 3") can never alone brand something a known threat. `PrivateServerAnalysisProvider` is the same contract against a user-configured base URL (Settings → Reputation Providers), Sideforge's own minimal schema since no third-party private-analysis-server API exists to match. **Deliberately not implemented this phase**: any "deep upload" (posting the actual binary) — both providers are hash-lookup only, which already satisfies ROADMAP.md's "hash-only by default."

### Settings surfaces

`SecurityRulesView` (Settings → Security) manages `Rules/` — loaded count, per-file diagnostics, import/delete. `ReputationProvidersView` (Settings → Reputation Providers) is the provider picker + API key/server-URL entry. Both always read fresh from disk/`UserDefaults`/Keychain rather than caching state on `SideforgeDependencies` (a plain struct snapshotted once at the composition root — see its own doc comment) — `ReputationSettings` is a small `UserDefaults`-backed namespace for exactly this reason.

## Hardening (Phase 8)

Not a new feature area — an audit-and-fix pass across what already existed, done by reading real code and writing real regression tests, not by inspection alone. Two genuine bugs were found and fixed:

- **A real crash-on-malformed-input bug**: `SideforgeCore/Archive/LittleEndian.swift`'s `Data.readString(at:length:)` sliced `self[base..<(base+length)]` with no bounds check, and `ZIPReader.readCentralDirectory` passed it a `fileNameLength` read straight from the archive's own (potentially adversarial) bytes without checking it actually fit in the remaining buffer — a crafted `.ipa` could trap the process outright (`Data`'s subscript on an out-of-range `Range` is a fatal precondition failure, not a catchable error). Confirmed empirically before fixing: reverting the fix and running the new `oversizedFileNameLengthThrowsRatherThanCrashing` test crashed the test process with SIGTRAP, exactly as predicted. Fixed by making `readString` itself bounds-safe (returns `String?`); `ZIPReaderFuzzTests` adds both a deterministic regression test and a systematic truncation/byte-flip sweep over a real fixture archive. Every other parser that reads potentially-adversarial bytes (`MachOInspector`, `MachOLoadCommands`, `EntitlementsExtractor`, `PlistInspector`, `ArchiveInspector`, `InstallKit.LocalHTTPSServer`'s request-line reader) was already correctly bounds-checked before this phase — confirmed, not assumed, by `GuardKit`'s equivalent `MalformedInputFuzzTests` sweep. Neither fuzz suite is literal AFL-style fuzzing (no such tooling is available in this environment) — both are deterministic, seeded, bounded corruption sweeps, described honestly as that.
- **A real, unbounded storage leak**: `SideforgeUI/IPAImportInspection.swift` — the shared inspection path both local-file import and every catalog download go through — extracted a full app bundle into a fresh `SideforgeStorage.makeTemporaryWorkspace()` on every call but never cleaned it up, unlike `SigningKit/SigningPipeline.swift`'s identical (and correct) pattern. Every app a user imported or even just browsed-and-downloaded left a full extracted copy under `Temporary/` forever. Fixed with the same `defer { try? FileManager.default.removeItem(at: workspace) }` pattern `SigningPipeline` already used; verified live in the Simulator (`Temporary/` inspected before/after an import via `xcrun simctl`), since `SideforgeUI` has no `swift test` support to write an automated regression test against.

**Concurrency review**: all four `@unchecked Sendable`/`nonisolated(unsafe)` escape hatches in the codebase were read against their actual mutation patterns (not just their declarations) and confirmed genuinely safe — `DownloadKit.SessionDelegate` holds only a `weak var` and captures locals into its bridging `Task`s; `InstallKit.InstallMaterials` is immutable (`let`-only) `Data`/`SecIdentity`; `SideforgeDependenciesKey.defaultValue` is an immutable `nil` constant; `BackgroundHandoff.Box.id` is written and read only from the main thread (its caller's SwiftUI action closure and `UIApplication`'s documented main-thread expiration-handler behavior), now stated explicitly in its own doc comment rather than left implicit. No fixes were needed — Swift 6 strict concurrency (on throughout this codebase since Phase 1) already catches most real issues at compile time; this pass exists to confirm the deliberate escape hatches are correct, not to find new ones.

**Memory review**: no retain cycles found in the codebase's few reference-type/closure-heavy areas — `InstallKit.LocalHTTPSServer`'s connection handler already correctly uses `[weak self]`, `DownloadKit`'s delegate-to-actor bridging already only captures a weak reference and local value types. `SideforgeCore.ActivityStore.clearCompleted()` exists but is never called from any UI — a real, low-severity, deliberately undeferred-into-a-feature gap (activity records are small value types; unbounded growth would need thousands of operations in one session to matter), documented rather than either silently ignored or over-fixed with a new "Clear Activity" UI feature this phase didn't otherwise call for.

**Accessibility audit**: scoped to the handful of real gaps found, not a rewrite of every screen. `AppIconView`/`GuardScoreGauge` already had correct custom VoiceOver handling from Phase 6. Fixed: `SecurityDiffView`'s decorative arrow between the two risk badges is now `.accessibilityHidden(true)`, and the "Previous risk → current risk" comparison is grouped into one VoiceOver announcement instead of five disconnected stops; `ImportedAppView`'s per-framework signed/unsigned indicator — previously conveyed by icon shape and color alone, with no text equivalent anywhere in the row — now has an explicit `.accessibilityLabel`; purely decorative icons already redundant with adjacent text (`CertificatesView`'s expiry icon, `SourcesView`'s source-kind icon, `OnboardingView`'s page icon) are now `.accessibilityHidden(true)` to cut VoiceOver noise rather than announce a meaningless "seal, image."

**Privacy and dependency/license audit**: both came back clean on inspection rather than turning up new gaps — see SECURITY.md for the full detail (secret-logging discipline confirmed correct, no missing Info.plist usage strings, `THIRD_PARTY_NOTICES.md` re-verified accurate against every package's actual dependencies). The one standing open item — the Zsign Swift/Obj-C++ wrapper layer's unresolved license provenance, flagged since Phase 1 — is still unresolved; it needs a maintainer to contact the upstream authors, not further code auditing.
