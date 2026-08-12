# Roadmap

Sideforge is built in vertical slices, not all at once. Each phase must leave the project in a compiling, testable state before the next begins.

## Phase 1 — Foundation ✅ (this commit)

- Modular package architecture (`SideforgeCore`, `VaultKit`, `GuardKit`, `SigningKit`, `InstallKit`, `DownloadKit`, `CatalogKit`, `SideforgeUI`)
- Core models, protocols, and the Activity/operation state model
- Documentation (this file, ARCHITECTURE.md, SECURITY.md, THIRD_PARTY_NOTICES.md)
- Zsign-Package vendored (pinned commit) behind `AppSigningEngine`
- Four-tab navigation shell, compiling app target, initial test infrastructure

## Phase 2 — Core IPA Pipeline (next)

`Import → Hash → Extract → Inspect → Sign → Verify → Repackage`, made reliable end-to-end before any UI polish. Concretely: real `ArchiveInspector` (safe ZIP extraction with size/file-count limits), real `HashAnalyzer` (SHA-256 before and after signing), real `ZsignSigningEngine.sign`/`.verify` calls against an actual `.p12`/`.mobileprovision`, `VaultKit` Keychain-backed import flow. This is Sideforge's "first working milestone" per the original spec: import an IPA from Files, inspect it, sign it with an imported certificate, and produce a verified signed IPA — all on-device.

## Phase 3 — Guard

Structural analysis, plist analysis, Mach-O analysis, entitlement analysis, framework/dylib analysis, permission analysis, network indicator extraction, the transparent `RiskEngine`, and the full Guard report UI.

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
