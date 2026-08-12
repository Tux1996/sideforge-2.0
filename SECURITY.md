# Security

Sideforge signs and installs arbitrary third-party binaries. It is treated as security-sensitive software in its own right, not just a tool that reports on security.

## No false security claims

This rule is absolute and applies to every string Sideforge ever shows a user:

- Sideforge never says **"This app is safe."**
- Sideforge says **"No known threats were identified by the enabled static-analysis checks"** and explains, in the same screen, that static analysis has real limits and a clean Guard report does not prove an application is benign.
- Guard's risk classifications are `Low Risk`, `Moderate Risk`, `Elevated Risk`, `High Risk`, `Known Threat`, `Analysis Incomplete` — never "Safe" or "Clean."
- Every score Guard produces must be explainable: a tap on "Why this score?" shows the exact findings that produced it. No opaque model output.
- Source trust (Official/Verified Community/Community/Local/Unverified/Blocked) and Guard's findings are separate concepts. A trusted source does not mean Sideforge audited the app.

## Threat model

Sideforge treats all of the following as adversarial input or attack surface:

- Malicious or malformed IPA/ZIP archives, including ZIP bombs and path-traversal entries during extraction (extraction is bounded by size and file-count limits — see `GuardKit.ArchiveInspector`)
- Malformed or malicious `Info.plist` values
- Malformed Mach-O binaries
- Malicious or spoofed source/catalog metadata (a source declaring a hash/bundle ID that doesn't match the download is a **Source Integrity Failure**, surfaced explicitly, never silently continued past)
- Compromised source feeds
- Malicious YARA (or equivalent) rules — official rule packages are cryptographically verified before use; arbitrary remote rule updates without integrity validation are never trusted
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

- The default posture is **Local Scan**: no IPA ever leaves the device.
- **Hash Reputation** (opt-in): only a SHA-256 hash is sent to a configured reputation provider.
- **Deep Analysis** (opt-in, explicit per-file confirmation): the only mode that uploads an IPA, and Sideforge tells the user before it happens, every time. IPAs are never uploaded silently.
- Every outbound reputation/analysis request is recorded in a visible privacy activity log the user can review and disable entirely.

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
