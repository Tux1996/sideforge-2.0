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

## Phase 5 — Catalog

AltSource parsing, GitHub Releases scanning, direct-URL import, Sideforge Source spec, source management UI, search.

## Phase 6 — Premium UI

Discover, Library, Activity, app detail, Guard report, certificate manager, signing configuration (basic + advanced), Settings, onboarding — built to the visual/interaction bar described in the product spec, not a clone of any existing sideloading tool's UI.

## Phase 7 — Advanced Security

YARA (or an equivalent rule engine) integration behind `MalwareRuleScanner`, reputation providers (hash-only by default, opt-in deep upload, never silent), the Security Diff feature for updates, cryptographically signed Sideforge Sources, optional private-server deep analysis.

## Phase 8 — Hardening

Threat modeling pass, fuzz/malformed-IPA testing, concurrency review, memory review, storage review, accessibility audit, privacy audit, dependency and license audit.
