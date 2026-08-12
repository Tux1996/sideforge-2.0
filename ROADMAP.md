# Roadmap

Sideforge is built in vertical slices, not all at once. Each phase must leave the project in a compiling, testable state before the next begins.

## Phase 1 — Foundation ✅

- Modular package architecture (`SideforgeCore`, `VaultKit`, `GuardKit`, `SigningKit`, `InstallKit`, `DownloadKit`, `CatalogKit`, `SideforgeUI`)
- Core models, protocols, and the Activity/operation state model
- Documentation (this file, ARCHITECTURE.md, SECURITY.md, THIRD_PARTY_NOTICES.md)
- Zsign-Package vendored (pinned commit) behind `AppSigningEngine`
- Four-tab navigation shell, compiling app target, initial test infrastructure

## Phase 2 — Core IPA Pipeline ✅ (mostly — see below)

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

**Deliberately not done in Phase 2** (moved to their already-designated phases rather than rushed): the entitlement diff (spec item 10 — needs real Mach-O entitlement-blob extraction, which is Phase 3's job); app icon rendering (`Assets.car` parsing has no public API and is a real, separately-scoped problem); Advanced Signing Mode's extra knobs (Phase 6 UI).

## Phase 3 — Guard

Structural analysis (done in Phase 2), plist analysis (done in Phase 2), Mach-O load-command analysis, entitlement analysis (including the entitlement diff deferred from Phase 2), framework/dylib analysis, permission analysis, network indicator extraction, the full Guard report UI.

## Phase 4 — Installation

A real `AppInstaller` implementation. Given iOS's actual constraints (see ARCHITECTURE.md), this means an on-device OTA install flow: local HTTPS-reachable manifest + IPA hosting, `itms-services://` handoff. Wired into Activity.

## Phase 5 — Catalog

AltSource parsing, GitHub Releases scanning, direct-URL import, Sideforge Source spec, source management UI, search.

## Phase 6 — Premium UI

Discover, Library, Activity, app detail, Guard report, certificate manager, signing configuration (basic + advanced), Settings, onboarding — built to the visual/interaction bar described in the product spec, not a clone of any existing sideloading tool's UI.

## Phase 7 — Advanced Security

YARA (or an equivalent rule engine) integration behind `MalwareRuleScanner`, reputation providers (hash-only by default, opt-in deep upload, never silent), the Security Diff feature for updates, cryptographically signed Sideforge Sources, optional private-server deep analysis.

## Phase 8 — Hardening

Threat modeling pass, fuzz/malformed-IPA testing, concurrency review, memory review, storage review, accessibility audit, privacy audit, dependency and license audit.
