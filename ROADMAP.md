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

**Revised post-Phase-8**: real-device testing (live `devicectl --console` logging, multiple clean test runs) found that this entire design — however correctly built and tested in isolation — cannot actually work: `itms-services` refuses to fetch from a certificate that isn't chained to Apple's factory-trusted root list, and a user-installed trust-profile CA doesn't satisfy that, no matter the hostname. This isn't a bug in the above; it's a platform constraint discovered only once real end-to-end hardware testing became possible. `ManifestInstaller`, `CertificateAuthority`, `LocalHTTPSServer`, `TrustProfileGenerator`, and `OTAManifest` were deleted (not left in place unused) and replaced with `RelayInstaller`, which uploads the signed IPA to a user-configured relay server over a real, publicly-trusted-HTTPS connection — see ARCHITECTURE.md's `InstallKit` section for the full account, including why (this project's own earlier prototype and Feather both independently avoid self-signed CAs for this exact reason) and what changed in SideforgeUI (`RelayInstallSettingsView` replacing `InstallationSettingsView`).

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
- `SideforgeUI` can't support a plain `swift test` the way the backend packages do — it has a genuinely iOS-only dependency (`LibraryView.swift`'s real `UIApplication` usage for the install handoff), so its first test target (`SideforgeUITests`, covering `AppIconView`'s pure initials/gradient logic — including why `String.hashValue` can't be used for a deterministic per-app color, since Swift randomizes it per process launch) is wired into the Xcode project directly and runs via the same `xcodebuild test` path as `SideforgeAppTests`, not via `swift test`.

**Verified live in the Simulator**: the full onboarding flow (all 3 pages, correct accent/risk colors, correct completion gating via `@AppStorage`) and the redesigned Settings screen (icon-chip rows) were walked through and screenshotted. The remaining screens (Library/Discover rows, app-detail hero, Sign sheet Advanced mode, Certificates expiry coloring) use the identical `AppIconView`/`RiskBadge`/color-asset mechanisms already confirmed rendering correctly there, and all build successfully, but weren't individually walked through this session — a real, stated verification gap, not glossed over.

## Phase 7 — Advanced Security ✅

All five items from this phase's original scope, real and tested:

- **`MalwareRuleScanner`**: a hand-rolled, **YARA-inspired, not YARA-compatible**, JSON rule engine (`GuardKit/RuleEngine/`) — `libyara` is a large C library with no SwiftPM distribution and no realistic path to vendor/verify here, and ROADMAP's own wording ("YARA *or an equivalent rule engine*") left this open. Byte/ASCII-string pattern matching via `Data.range(of:)` (a real public API exists here, unlike the ZIP/DER/Mach-O work earlier phases hand-rolled), `.all`/`.anyOfCount(n)` match conditions, loaded from `Rules/` (reserved since Phase 1) with per-rule/per-file tolerance for malformed entries. Ships 2–3 explicitly-illustrative starter rules, not a fabricated malware database — Sideforge has no real corpus, and the feature's actual value is extensibility (community/user rule files), stated plainly rather than implied otherwise.
- **Reputation providers**: `ReputationProvider` is hash-only by contract (its one method takes a SHA-256, never a file). `VirusTotalReputationProvider` calls VT's public API v3 with a user-supplied key (Sideforge ships none of its own); `ReputationThresholdPolicy` requires both a minimum detection ratio *and* a minimum absolute engine count before a result can ever set `indicatesKnownThreat: true`, so a tiny-sample result can't alone brand something a known threat. `PrivateServerAnalysisProvider` is the same hash-only contract against a user-configured URL. **Deep upload (posting the actual binary) is deliberately not implemented** — both providers are hash-lookup only, which already satisfies "hash-only by default," and shipping upload half-built (no real per-use consent UX, no real server to test against for the private variant) was cut rather than rushed.
- **Security Diff**: `GuardReportDiff` (mirrors `EntitlementDiff`'s compute-not-hand-maintain shape) + `GuardReportStore` (persists reports to `Reports/`, also reserved since Phase 1). `SignSheet` shows a `SecurityDiffView` interstitial before signing an update when the fresh scan differs from what's currently installed. Surfaced and fixed a real, previously-latent bug in the process: re-signing an already-installed app risked a duplicate-row conflict against `LibraryEntry.id`'s unique constraint — `sign()` now upserts (fetch, mutate in place) instead of blind-inserting.
- **Cryptographically signed Sideforge Sources**: `Curve25519.Signing` (native `CryptoKit`, already used elsewhere in this codebase) over the raw fetched feed bytes, signature delivered as a sibling `<feedURL>.sig` resource rather than an in-document field requiring brace-depth-aware blanking. Trust-on-first-use — the user pastes the publisher's key when adding a source (`AddSourceSheet`), the SSH `known_hosts` model, not an auto-fetch from the same host being verified. A verified signature can only ever raise `SourceTrust` up to `.verifiedCommunity`, never to `.official`, never a downgrade on mismatch.
- **Optional private-server deep analysis**: folded into the same `ReputationProvider` protocol as `PrivateServerAnalysisProvider` rather than a parallel system, off/unconfigured by default, Settings-selectable.

**Deliberately not done in Phase 7** (cut, not rushed): deep-upload for both reputation providers (see above); a `.yar`-file-compatible parser (the JSON rule format is explicitly not YARA-compatible, stated in SECURITY.md); GitHub API authentication and true background downloads remain Phase 5's already-stated gaps.

**Two real, non-obvious things found while building this:**
- `StructuralInspector.inspect` had to become `async throws` to call `MalwareRuleScanner.scan` — a small, mechanical ripple (every call site already ran inside a `Task`), but `IPAImportInspection.inspect` also needed an explicit `@MainActor` annotation once it crossed that `async` boundary passing the non-`Sendable` `SideforgeDependencies`, or the compiler correctly flagged a real data-race risk.
- `GuardKit` and `CatalogKit` are dependency siblings (both depend only on `SideforgeCore`), so `VirusTotalReputationProvider`/`PrivateServerAnalysisProvider` live in `GuardKit` with their own small `ReputationHTTPClient` protocol rather than reusing `CatalogKit.HTTPClient` — a shared protocol name across sibling modules risks an ambiguous-reference error in any file that imports both (the composition root does).

**Verified live in the Simulator**: fresh-install first launch correctly seeded the bundled starter rules into `Rules/` and Settings → Security showed "2 rules loaded" with the honest YARA-inspired disclaimer; Settings → Reputation Providers' picker correctly switches between VirusTotal's API-key field and Private Server's URL field. A full click-through of importing a real IPA through Guard → Sign → Security Diff, and a real VirusTotal lookup, weren't individually walked through this session (no live API key available here) — the automated suite covers this instead, including a dedicated integration test (`wiredRuleScannerProducesFindingAndAnnouncesRuleCount`) proving a real rule match flows through `StructuralInspector` end to end.

## Phase 8 — Hardening ✅

Different in kind from every phase before it — not a new feature area, an audit-and-fix pass across what Phases 1–7 already shipped, done by reading real code and writing real regression tests before claiming anything was safe. All eight items from this phase's scope, and two real bugs found and fixed along the way:

- **Fuzz/malformed-IPA testing**: found and fixed a real crash — a ZIP central-directory entry with a declared file-name length longer than the remaining bytes trapped the process (`Data.readString(at:length:)` had no bounds check). Confirmed empirically before fixing (reverting and re-running the new regression test crashed with SIGTRAP, exactly as predicted), then fixed and covered by `ZIPReaderFuzzTests` (a deterministic regression test plus a truncation/byte-flip sweep over a real fixture archive). Every other parser touching potentially-adversarial bytes (Mach-O, entitlements, Info.plist) was already correctly bounds-checked — confirmed, not assumed, via `GuardKit.MalformedInputFuzzTests`' equivalent sweep. Neither suite is literal AFL-style fuzzing (unavailable in this environment) — both are honest, deterministic, seeded corruption sweeps.
- **Storage review**: found and fixed a real unbounded storage leak — every app import or catalog download left a full extracted app bundle under `Temporary/` forever, because `IPAImportInspection.swift` never cleaned up its extraction workspace (unlike `SigningPipeline`'s identical, correct pattern). Fixed with the same `defer`-based cleanup; verified live in the Simulator since `SideforgeUI` has no automated test target.
- **Threat modeling pass**: SECURITY.md's threat model updated with the two findings above, both now backed by real tests, not just design intent.
- **Concurrency review**: all four `@unchecked Sendable`/`nonisolated(unsafe)` sites in the codebase read against their actual mutation patterns and confirmed genuinely safe — no fixes needed, one clarifying comment added (`BackgroundHandoff.Box`, whose safety depends on call-site main-thread guarantees that weren't previously spelled out).
- **Memory review**: no retain cycles found (the few reference-type/closure-heavy areas already correctly use `[weak self]`/weak captures). `ActivityStore.clearCompleted()` exists but is never called from any UI — a real, low-severity, deliberately-undeferred-into-a-feature gap, documented rather than silently dropped or over-fixed.
- **Accessibility audit**: scoped to real gaps, not a 31-file rewrite. Fixed `SecurityDiffView`'s ungrouped/unhidden decorative arrow, `ImportedAppView`'s framework signed/unsigned indicator (previously icon-and-color-only with no text equivalent), and hid a handful of icons that were purely redundant with adjacent text.
- **Privacy audit**: confirmed clean by reading every credential-adjacent `Log.*` call site (key names only, `.private` OSLog annotation, never values) and confirming no Info.plist usage-description strings are missing. Honestly noted: `VaultKit.BiometricAuthenticating`'s real implementation exists but has never been wired into any UI flow since Phase 1 — an unimplemented feature, not a bug.
- **Dependency and license audit**: `THIRD_PARTY_NOTICES.md` re-verified accurate — no new external dependencies since Phase 4 (everything since is native `CryptoKit`/`Foundation`/`URLSession`). The Zsign Swift/Obj-C++ wrapper layer's license provenance, flagged unresolved since Phase 1, is **still unresolved** — restated plainly here rather than left to go stale; it needs a maintainer to actually contact the upstream authors.

**Verified**: full `swift test` sweep across all seven backend packages (192 tests total, up from 183 before this phase's 9 new fuzz tests) plus the full Xcode app build/test, all green. Both real fixes verified concretely — the crash fix via a before/after empirical reproduction (not just code review: reverting the fix and re-running the regression test crashed with SIGTRAP, confirming the bug was real before confirming the fix), the storage leak via live Simulator directory inspection.

## Post-Phase-8 — Settings completion

Not a numbered phase: a user report ("most of the items in the Settings tab don't work") turned out not to be a bug — 8 of Settings' 16 rows had shown an honest "isn't built yet" placeholder since Phase 1, deferred to phases whose actual scope never ended up including a settings screen for them. The user chose to build out 6 of the 8 (**Signing Defaults, Appearance, Storage, Downloads, Sideforge Guard, Privacy**), explicitly leaving **Devices** as a placeholder (never scoped in any phase, would need real Apple Developer API access) — **Advanced** also remains a placeholder, an oversight in scoping this work rather than a deliberate choice.

Each new screen is `SideforgeUI`-only, reusing already-tested lower-layer APIs rather than touching `GuardKit`/`DownloadKit`/`SigningKit` internals: **Signing Defaults** lets a pinned certificate/provisioning-profile choice override (not replace) `SigningKit`'s existing "newest non-expired" heuristic; **Appearance** is the one setting using live `@AppStorage` reactivity (System/Light/Dark, same mechanism `hasCompletedOnboarding` already used) since it must apply instantly app-wide, unlike everything else here which is read fresh at its trigger point; **Storage** sums real `SideforgeStorage.Directory` sizes and can clear `Cache/`/`Temporary/` only — never `Originals/Signed/Vault/Rules`; **Downloads** sets `URLSessionConfiguration.httpMaximumConnectionsPerHost` via an already-existing `URLSessionDownloadManager` constructor parameter, honestly noted as taking effect next launch, not live; **Sideforge Guard** adds one real UI-only gate (confirm before signing a High Risk/Known Threat app) rather than per-inspector toggles, which would have meant threading skip-flags through `StructuralInspector`'s tested pipeline for real coupling risk (frameworks feed both tweak-detection and the rule scanner) and little real value.

**A second, related gap found and fixed along the way**: `SideforgeDependencies.currentReputationProvider()` (Phase 7, fully configurable) was never actually invoked anywhere in the app — no "Check Reputation" button existed. Added to `ImportedAppView`, mapping a real lookup through the already-tested `ReputationThresholdPolicy().finding(for:)`, kept separate from the persisted `GuardReport` rather than requiring a `GuardReportStore` rework. This also made the **Privacy** screen's activity log real rather than a stub: `PrivacyActivityLog` (JSON-backed, capped at 50 entries, only a 12-character hash prefix ever recorded) closes the gap SECURITY.md's own Phase 7 edit had flagged as "not yet implemented."

**Verified**: full Xcode build succeeded (device destination — the Simulator's asset-catalog compiler, `actool`, hung on this machine partway through this session, traced to a stuck `iconservicesagent` process under the CoreSimulator runtime rather than anything in this change; building for a real device sidesteps it entirely and is what was actually needed here). Installed and launched on a real iPhone via `devicectl`. Not independently re-verified in the Simulator this session — the build succeeding for a real device target compiles every touched file identically to how the Simulator target would.

## Post-Phase-8 — UX & functionality pass

A code review of the shipped app found stale copy, a storage leak, and several missing everyday features; this pass fixed them in three batches (see ARCHITECTURE.md's "UX pass" note for the details): Library delete/cleanup and honest Activity (A), "Open in Sideforge", signing-expiry tracking with Re-sign, a setup checklist, and install upload progress (B), then a cached/concurrent Discover with update badges, richer detail screens, and a more readable Guard report (C). Also fixed: Settings → Storage → Clear Cache was deleting the user's added sources.
