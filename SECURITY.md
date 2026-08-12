# Security

Sideforge signs and installs arbitrary third-party binaries. It is treated as security-sensitive software in its own right, not just a tool that reports on security.

## No false security claims

This rule is absolute and applies to every string Sideforge ever shows a user:

- Sideforge never says **"This app is safe."**
- Sideforge says **"No known threats were identified by the enabled static-analysis checks"** and explains, in the same screen, that static analysis has real limits and a clean Guard report does not prove an application is benign.
- Guard's risk classifications are `Low Risk`, `Moderate Risk`, `Elevated Risk`, `High Risk`, `Known Threat`, `Analysis Incomplete` — never "Safe" or "Clean."
- Every score Guard produces must be explainable: a tap on "Why this score?" shows the exact findings that produced it. No opaque model output.
- Source trust (Official/Verified Community/Community/Local/Unverified/Blocked) and Guard's findings are separate concepts. A trusted source does not mean Sideforge audited the app.
- Sideforge's rule-based malware scanner (`GuardKit.RuleBasedMalwareRuleScanner`, Phase 7) is **YARA-inspired, not YARA-compatible** — it cannot load real `.yar` files, has no wildcard/regex pattern support, and ships no real malware-signature database (its bundled starter rules are explicitly illustrative). This is a deliberate scope decision, stated here rather than left for a user to discover.

## Threat model

Sideforge treats all of the following as adversarial input or attack surface:

- Malicious or malformed IPA/ZIP archives, including ZIP bombs and path-traversal entries during extraction (extraction is bounded by size and file-count limits — see `GuardKit.ArchiveInspector`)
- Malformed or malicious `Info.plist` values
- Malformed Mach-O binaries
- Malicious or spoofed source/catalog metadata (a source declaring a hash/bundle ID that doesn't match the download is a **Source Integrity Failure**, surfaced explicitly, never silently continued past)
- Compromised source feeds
- Malicious or malformed malware-detection rule files — Sideforge's rule engine (`GuardKit.RuleFileLoader`) only ever loads files the user explicitly imports via the Files picker, or the bundled starter set; there is no remote/automatic rule-package fetch mechanism as of Phase 7, so there is nothing to cryptographically verify yet. A malformed individual rule is skipped with a diagnostic rather than failing the whole load, but this is a parsing-robustness guarantee, not a trust/integrity one — if a future phase adds remote rule distribution, that will need its own signature verification before this line can honestly claim one exists
- Certificate/private-key theft and P12 password leakage — see VaultKit below
- Log leakage of secrets
- Unsafe temporary files during extraction/signing
- Dependency and supply-chain compromise
- Malicious pull requests to this repository

## Secrets handling

- P12 passwords, private keys, and other signing secrets are **never** written to `UserDefaults`, SwiftData, JSON, application logs, analytics, or source control. They live in the iOS Keychain via `VaultKit.SecureCredentialStore` only.
- Diagnostic logs are exportable but redact sensitive fields before they ever reach disk.
- Optional "Require Face ID/Touch ID before signing" is available via `VaultKit.BiometricAuthenticating`.

## Network privacy

- The default posture is **Local Scan**: no IPA ever leaves the device. This is the only mode until the user changes it in Settings → Reputation Providers.
- **Hash Reputation** (opt-in, Phase 7): only a SHA-256 hash — never the file itself — is sent to whichever provider the user selects (`GuardKit.VirusTotalReputationProvider`/`PrivateServerAnalysisProvider`). Sideforge ships no API key or server of its own; nothing is sent until the user picks a provider.
- **Deep Analysis** (uploading the actual IPA) is **not implemented as of Phase 7** — deliberately cut rather than shipped without real per-use consent UX and, for the private-server case, a real server to verify the flow against. `ReputationProvider`'s protocol has no upload method at all today, so this isn't a dormant/hidden capability — it doesn't exist in the codebase yet.
- A visible privacy activity log for outbound reputation requests is not yet implemented; each request is a direct, synchronous call the user themselves triggered by having a provider configured, not a background/silent process.

## Licensing

Sideforge's own top-level `LICENSE` is **intentionally not yet set**. `SigningKit` vendors `claration/Zsign-Package`, whose `package` branch (the one with an actual `Package.swift`) bundles Swift/Objective-C++ wrapper files that carry header attribution to Feather (`samara`, `HAHALOSAH`) — Feather is GPL-3.0 — inside a repository whose root `LICENSE` file states MIT. It has not been established that those specific wrapper files were relicensed when merged into that fork. See `THIRD_PARTY_NOTICES.md` for the full detail. Until this is resolved with the upstream maintainers, Sideforge is distributed without a project license (the legally conservative default), rather than asserting MIT and being wrong. This is tracked as an open item — do not resolve it by guessing.

## Repository controls

This repository is public but does not grant direct write access. Recommended (see `.github/`):

- `main` protected: pull requests required, no direct pushes, no force pushes, required CI
- `.github/CODEOWNERS` requires review from the relevant owners for `SigningKit/`, `VaultKit/`, `InstallKit/`, `GuardKit/`, and `.github/workflows/`
- Secret scanning and dependency review enabled at the GitHub repository level
- CI workflows never receive production signing secrets, including on pull requests from forks

## Reporting a vulnerability

Please do not open a public issue for a security vulnerability. Open a private security advisory via GitHub's "Report a vulnerability" flow on this repository, or contact the maintainers listed in `.github/CODEOWNERS`. Include reproduction steps and, if applicable, a sample (non-proprietary) IPA that demonstrates the issue.
