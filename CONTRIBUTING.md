# Contributing to Sideforge

Thanks for considering a contribution. Sideforge is a flagship, long-lived project — code quality and security review matter more here than in a typical side project.

## Before you start

- Read [ARCHITECTURE.md](ARCHITECTURE.md) to understand module boundaries and dependency direction before adding code. A pull request that adds a dependency in the wrong direction (e.g. `GuardKit` importing `SigningKit`) will be asked to change.
- Check [ROADMAP.md](ROADMAP.md) for the current phase. Pull requests far outside the current phase's scope may be asked to wait.
- For anything touching `SigningKit`, `VaultKit`, `InstallKit`, or `GuardKit`, read [SECURITY.md](SECURITY.md) first — these are security-critical modules and get extra review.

## Development setup

```bash
brew install xcodegen
xcodegen generate
xcodebuild -scheme Sideforge -destination 'platform=iOS Simulator,name=iPhone 16 Pro' build
```

`Sideforge.xcodeproj` is generated from `project.yml` and is not committed — regenerate it after pulling changes to `project.yml` or after adding a package.

## Coding standard

- Small, focused types. No massive SwiftUI views, no giant view models.
- No force unwraps or `try!` without an explicit, defensible invariant.
- Structured errors conforming to `SideforgeError` — never surface a bare error code to the user.
- Swift concurrency (`async`/`await`, actors) for anything asynchronous; respect actor isolation and cancellation.
- Business logic must be unit-testable without touching the Keychain, a real certificate, or a real device.
- Accessibility (Dynamic Type, VoiceOver labels, sufficient contrast) is not optional or a follow-up PR.
- Comments explain *why*, not *what* — don't narrate obvious code.

## Reusing code from other sideloading projects

Do not copy code from Feather, AltStore, SideStore, LiveContainer, or similar projects into this repository. If a pull request reuses a third-party component:

1. State its license and origin in the PR description.
2. Add or update an entry in `THIRD_PARTY_NOTICES.md`.
3. Preserve required attribution.
4. Be prepared for a maintainer to ask you to reimplement rather than vendor, if the license or provenance is unclear.

## Pull requests

- One logical change per PR. Use the PR template.
- Include or update tests for any behavior change.
- `main` is protected — PRs require review and passing CI, no exceptions for maintainers either.

## Reporting bugs / requesting features

Use the issue templates under `.github/ISSUE_TEMPLATE/`. For security vulnerabilities, follow the process in [SECURITY.md](SECURITY.md) instead of opening a public issue.
