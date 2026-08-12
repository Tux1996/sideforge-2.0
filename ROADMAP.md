# Roadmap

Sideforge is built in vertical slices, not all at once. Each phase must leave the project in a compiling, testable state before the next begins.

## Phase 1 — Foundation ✅

- Modular package architecture (`SideforgeCore`, `VaultKit`, `GuardKit`, `SigningKit`, `InstallKit`, `DownloadKit`, `CatalogKit`, `SideforgeUI`)
- Core models, protocols, and the Activity/operation state model
- Documentation (this file, ARCHITECTURE.md, SECURITY.md, THIRD_PARTY_NOTICES.md)
- Zsign-Package vendored (pinned commit) behind `AppSigningEngine`
- Four-tab navigation shell, compiling app target, initial test infrastructure

## Phase 2 — Core IPA Pipeline ✅

`Import → Hash → Extract → Inspect → Sign → Verify → Repackage`, real end-to-end. Shipped: an
own `ZIPReader`/`ZIPWriter` (Apple has no public ZIP API on iOS; the vendored Zsign engine only
signs an already-extracted folder, not a raw `.ipa` — see ARCHITECTURE.md), real
`ArchiveInspector`/`PlistInspector`/`StructuralInspector` (safe extraction with size/file-count/
path-traversal limits, real `IPAManifest` parsing, basic structural Guard findings), a real
`KeychainCertificateVault` (`.p12`/`.mobileprovision` import, list, remove), and `SigningPipeline`
orchestrating the full extract→sign→verify→repackage→hash sequence with live `ActivityStore`
progress. Minimal but functional UI: real file import on Discover, a real app-detail screen, a
Sign sheet, real Certificates/Provisioning Profiles screens in Settings, a real Library.

Ad-hoc signing (no certificate needed) is proven end-to-end by an automated integration test
against a `clang`-compiled Mach-O (`SigningPipelineTests.adHocSigningSucceedsEndToEnd`) — the
closest thing to a real proof of spec item 46's "first working milestone" achievable without a
real Apple Developer certificate. Certificate-based signing uses the identical pipeline but needs
a user's own certificate to verify manually.

**Deliberately not done in Phase 2** (moved to their already-designated phases rather than rushed): the entitlement diff (spec item 10 — needed real Mach-O entitlement-blob extraction, which didn't exist yet; closed in Phase 3, below); app icon rendering (`Assets.car` parsing has no public API and is a real, separately-scoped problem, still not done); Advanced Signing Mode's extra knobs (Phase 6 UI).

## Phase 3 — Guard ✅

Structural analysis and plist analysis (done in Phase 2), plus everything else spec items 8–12
ask for, all real and independently reimplemented against the public Mach-O/code-signature
format (`GuardKit` cannot depend on `SigningKit`'s vendored Zsign — see ARCHITECTURE.md):
`MachOInspector` now walks real load commands (linked/weak dylibs, `LC_RPATH`, code-signature
presence, `LC_ENCRYPTION_INFO_64` — a still-FairPlay-encrypted binary now correctly drives
`GuardReport.isIncomplete`, since Sideforge genuinely can't analyze or safely re-sign one);
`EntitlementsExtractor` parses the embedded code-signature `CS_SuperBlob` to read real
entitlements; `FrameworkInspector` flags known tweak/injection framework names as an observable
fact, never "malware"; `PermissionAnalyzer` and `DomainAnalyzer` extract permissions and
URL/hostname/IP-shaped strings, both explicitly labeled as facts, not proof of behavior. This
closes Phase 2's deferred entitlement diff: `SigningPipeline` now extracts real entitlements
before and after signing and computes an actual `EntitlementDiff`
(`SigningPipelineTests.computesRealEntitlementDiffAcrossSigning` proves it against a real
`codesign`-signed fixture). `ImportedAppView` gained real Permissions/Entitlements/Frameworks/
Network Indicators sections; `SignSheet`'s success message summarizes the entitlement diff.

**Testing note**: `GuardKit` cannot depend on `SigningKit` to produce a signed fixture, so its
tests shell out to `/usr/bin/codesign` directly (same "real system tool builds the fixture"
pattern as Phase 2's `/usr/bin/zip` interop test) — independent proof against Apple's own
codesigning tool, not just this codebase's own encoding of the format.

**Deliberately not done in Phase 3**: YARA/rule-based malware matching and reputation/hash
lookups — both explicitly Phase 7, and the Guard report says so via an honest informational
finding rather than implying they ran.

## Phase 4 — Installation ✅

A real `ManifestInstaller` (see ARCHITECTURE.md for the full design): `InstallKit` hand-builds its own X.509 certificate authority (`CertificateAuthority` — Apple ships no certificate-signing API on iOS) and a loopback-only HTTPS server (`LocalHTTPSServer`, `Network.framework`) that serves the OTA `manifest.plist` + signed IPA for `itms-services://?action=download-manifest`, and the `.mobileconfig` trust profile for the one-time on-device trust setup `itms-services`'s HTTPS requirement forces. `AppInstaller.install(_:)` now returns a real `InstallHandoff.openURL` for `SideforgeUI` to open; `LibraryView` gained a real "Install" swipe action, `SettingsView`'s Installation row a real trust-status check and "Install Trust Profile" flow, both wired into `ActivityStore`.

**Two non-obvious things discovered and fixed during this phase, not assumed away:**
- `QLPreviewController`/`.quickLookPreview` does **not** offer an "Install Profile" action for an arbitrary local `.mobileconfig` file — confirmed via testing and corroborating research. Only Safari (or Mail) loading a URL with `Content-Type: application/x-apple-aspen-config` triggers that flow, so the trust profile is served over the same local HTTPS server and handed to `openURL` (→ Safari) instead of previewed locally.
- `openURL` backgrounds Sideforge almost immediately, and iOS suspends backgrounded apps within seconds — which kills the local server mid-request unless the handoff is wrapped in a `UIApplication.beginBackgroundTask` (confirmed empirically: without it, the failure is "the server stopped responding," not a certificate warning).

**Real, unresolved verification gap, stated plainly**: neither the OTA app-install handoff nor the trust-profile install can be exercised end-to-end in the iOS Simulator — there's no OS-level installer daemon or profile-install UI there. `InstallKit`'s test suite (12 tests) proves every component correct in isolation, including a real TLS round-trip and the exact `application/x-apple-aspen-config` content-type Safari requires; whether a real device's Settings app and OTA installer actually complete on tapping through is something only a user on real hardware can confirm.

## Phase 5 — Catalog ✅

Real `SourceProvider`s replacing Phase 1's `UnimplementedSourceProvider` stubs, all schema-verified live before implementing rather than assumed: `AltSourceProvider` (real AltSource JSON, both the current `versions[]`-array format and the still-common legacy flat-fields format), `GitHubReleasesSourceProvider` (real GitHub Releases API scanning for `.ipa` assets), `SideforgeSourceProvider` (Sideforge's own format, reusing AltSource's per-app shape — unsigned in this phase, real signature verification is Phase 7's "cryptographically signed Sideforge Sources"). `JSONSourceRepository` persists added sources; `URLSessionDownloadManager` (`DownloadKit`) is the first real `DownloadManager` — real progress, real SHA-256 verification against a source's declared checksum, foreground-only (see below). `SideforgeUI`'s Discover screen aggregates every source into one searchable list; a new `CatalogAppDetailView` downloads and feeds the result through the same `IPAImportInspection` → Guard → Sign pipeline a local file import already used — no separate code path for catalog-sourced apps.

**Two real, non-obvious things found and fixed while building this, not assumed away:**
- The obvious way to write a "skip malformed array entries" JSON decoder (`try? container.decode(...)` in a `while !container.isAtEnd` loop) infinite-loops — confirmed empirically that `JSONDecoder`'s unkeyed container doesn't advance its cursor when `decode` throws. `LenientArray`'s fix wraps each element in a decoder that never itself throws (catching the error internally), which is what actually advances the cursor.
- AltStore's own documentation says a `versions[]` entry's release-notes key is `versionDescription` — a live, real, currently-used source (`apps.sidestore.io`) uses `localizedDescription` there instead. `AltSourceFeed` accepts both rather than trusting the documented name alone.

**Deliberately not done in Phase 5**: GitHub API authentication (unauthenticated calls are capped at 60/hour — a real, currently-unaddressed limitation); true OS-level background downloads (`URLSessionConfiguration.background` needs `UIApplicationDelegateAdaptor`/`handleEventsForBackgroundURLSession` wiring whose correctness can't be verified in this environment, so `URLSessionDownloadManager` is foreground-only, documented as such rather than shipped unverified); Sideforge Source signature verification (Phase 7).

**Verified live, not just via automated tests**: added a real GitHub Releases source (`LiveContainer/LiveContainer`) in the Simulator, confirmed Discover listed real live release data, downloaded a real ~35MB `.ipa` end-to-end, and watched it flow automatically into the existing Guard structural analysis (real bundle identifier, SHA-256, and a real 85/100 risk score) — unlike Phase 4's install flow, this entire vertical slice is fully exercisable in the Simulator.

## Phase 6 — Premium UI ✅

A real design system (`SideforgeUI/DesignSystem/`), not custom-drawn chrome: a distinctive accent (deliberately not blue, unlike most competitors), a deterministic gradient+initials `AppIconView` placeholder (real `.ipa` icon extraction still has no public API — an honest placeholder, not a fake real icon), conventional traffic-light `RiskBadge`/`GuardScoreGauge` colors (a security risk indicator is the one place identity shouldn't win over instant comprehension), and a `.cardStyle()` surface treatment. Applied across Discover, Library, Activity, the app-detail screen (hero header + `GuardScoreGauge`, `DisclosureGroup`s for Permissions/Frameworks/Network Indicators), Certificates (expiry color-coding), Settings (icon-chip rows, real About/Open Source Licenses screens replacing two placeholders), Sources, and a new 3-page onboarding flow.

**Rebranded to the real "Sideforge" identity** (forge/anvil, molten-metal orange — `ForgePalette.swift`: `AccentColor` is "Sideforge Orange" `#FF5A00`/`#FFA200`, plus `moltenHighlight`/`hotMetal`/`ember`/`deepEmber`/`forgeGlow` named colors backed by `Assets.xcassets`) after an initial indigo-violet placeholder palette. Every highlight surface — Settings' icon chips, onboarding tints, buttons, badges — now draws from this one cohesive orange-and-metal family instead of an arbitrary system-color rainbow; risk-classification colors are the deliberate, documented exception (stay traffic-light). The real app icon (a forged "S" on an anvil) replaced the unset `AppIcon.appiconset` placeholder.

Signing configuration finally exposes Basic (`bundleIdentifierOverride`/`displayNameOverride`) and Advanced (`versionOverride`/`buildNumberOverride`/`entitlementsFilePath`/`removeExistingProvisioning`/dylib inject-remove) modes in `SignSheet` — every one of these fields existed on `SigningConfiguration` since Phase 1 but was never exposed in UI. Closing that gap surfaced one real, previously-silent bug: `buildNumberOverride` was never actually forwarded to signing (`ZsignSigningEngine` has no parameter for it, unlike every other override) — fixed in `SigningPipeline` by patching the extracted bundle's `Info.plist` directly before signing, proven by a new test asserting the override lands in the *signed* IPA.

**Two real, non-obvious things found while building this:**
- The `[OpenSourceLicensesView.Notice]` → `ForEach` compiler error chain (`Binding<C>` couldn't be inferred) was a genuine Swift overload-resolution ambiguity, not a typo — resolved by fully qualifying the element type and key path (`ForEach(Self.notices, id: \Notice.id) { (notice: Notice) in`) rather than the usual `\.id` shorthand.
- `SideforgeUI` can't support a plain `swift test` the way the backend packages do — it has a genuinely iOS-only file (`BackgroundHandoff.swift`, real `UIApplication` usage for Phase 4's install handoff), so its first test target (`SideforgeUITests`, covering `AppIconView`'s pure initials/gradient logic — including why `String.hashValue` can't be used for a deterministic per-app color, since Swift randomizes it per process launch) is wired into the Xcode project directly and runs via the same `xcodebuild test` path as `SideforgeAppTests`, not via `swift test`.

**Verified live in the Simulator**: the full onboarding flow (all 3 pages, correct accent/risk colors, correct completion gating via `@AppStorage`) and the redesigned Settings screen (icon-chip rows) were walked through and screenshotted. The remaining screens (Library/Discover rows, app-detail hero, Sign sheet Advanced mode, Certificates expiry coloring) use the identical `AppIconView`/`RiskBadge`/color-asset mechanisms already confirmed rendering correctly there, and all build successfully, but weren't individually walked through this session — a real, stated verification gap, not glossed over.

## Phase 7 — Advanced Security

YARA (or an equivalent rule engine) integration behind `MalwareRuleScanner`, reputation providers (hash-only by default, opt-in deep upload, never silent), the Security Diff feature for updates, cryptographically signed Sideforge Sources, optional private-server deep analysis.

## Phase 8 — Hardening

Threat modeling pass, fuzz/malformed-IPA testing, concurrency review, memory review, storage review, accessibility audit, privacy audit, dependency and license audit.
