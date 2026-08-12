# Sideforge

**Inspect it. Sign it. Trust it. Install it.**

Sideforge is a native, open-source iOS application for sideloading: discovering or importing `.ipa` files, running local static security analysis against them, signing them with your own certificates, and installing them — without depending on a server for any of the basic workflow.

Sideforge is **sideload-only**. It is built for the actual technical and security constraints of iOS as it exists today, not around App Store review requirements — and it does not pretend iOS APIs exist when they don't. Most operations run entirely on-device; a private Sideforge server may later provide optional enhanced analysis, never a hard dependency.

## Status

**Phase 1 — Architectural Foundation.** The module structure, core protocols and models, documentation, and a compiling four-tab navigation shell exist. No feature is fully implemented yet. See [ROADMAP.md](ROADMAP.md) for the full phase plan and [ARCHITECTURE.md](ARCHITECTURE.md) for the module graph.

## Why another sideloading tool?

Sideforge borrows ideas from Feather, AltStore, SideStore, LiveContainer, and MobSF-style static analysis, but is its own architecture, identity, and interface — not a clone of any of them. Its distinguishing feature is **Sideforge Guard**: every IPA that enters the trusted install flow gets a local, explainable risk report before you sign or install it. Sideforge never tells you an app is "safe" — static analysis has real limits, and the UI says so.

## Building

Requires Xcode 26+, [XcodeGen](https://github.com/yonaskolb/XcodeGen), and an iOS 17+ simulator or device.

```bash
brew install xcodegen
xcodegen generate
xcodebuild -scheme Sideforge -destination 'platform=iOS Simulator,name=iPhone 16 Pro' build
```

The project is organized as one Xcode app target (`SideforgeApp`) composing several local Swift packages under `Packages/`, each owning one concern (catalog parsing, downloading, static analysis, signing, installation, secure storage, UI). See [ARCHITECTURE.md](ARCHITECTURE.md).

## Security

Sideforge treats itself as security-sensitive software — see [SECURITY.md](SECURITY.md) for the threat model, vulnerability disclosure process, and Sideforge's policy against overstating what static analysis can prove.

## License and third-party code

Sideforge's own license is **not yet finalized** — see [SECURITY.md](SECURITY.md#licensing) for why. Third-party components and their licenses are tracked in [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md) and [CODE_OF_CONDUCT.md](CODE_OF_CONDUCT.md). `main` is protected; all changes land through reviewed pull requests. Security-critical modules (`SigningKit`, `VaultKit`, `InstallKit`, `GuardKit`) get extra scrutiny — see `.github/CODEOWNERS`.
