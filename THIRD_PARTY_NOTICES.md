# Third-Party Notices

Sideforge is built primarily on Apple's native frameworks (SwiftUI, Swift Concurrency, CryptoKit, Security, LocalAuthentication, UniformTypeIdentifiers, FileManager, OSLog, BackgroundTasks). Third-party dependencies are added only when a native framework doesn't reasonably solve the problem, and each one is recorded here with its license, origin, and how Sideforge isolates it.

---

## Zsign (vendored locally from `claration/Zsign-Package`)

- **What**: `SigningKit`'s on-device code-signing engine — re-signs `.ipa`/`.app` bundles and Mach-O binaries with a supplied certificate and provisioning profile.
- **Upstream**: [`zhlynn/zsign`](https://github.com/zhlynn/zsign)
- **Sourced from**: [`claration/Zsign-Package`](https://github.com/claration/Zsign-Package), a fork of `zhlynn/zsign` that adds a SwiftPM manifest, pinned to branch `package`, commit `7800691e2e65c123987cbb0b0b56de9f2cdc4576` (no tagged releases exist upstream at time of vendoring — pinning by commit for reproducibility; bump this notice's SHA whenever the pin is updated).
- **Vendored as local source, not a remote SwiftPM dependency**: `claration/Zsign-Package`'s own `Package.swift` at that commit does not actually produce a linkable product — its target declares source files outside its own target path (silently dropped by SwiftPM) and, independent of that, its Swift/Obj-C++ bridge file (`swift/zsign.mm`) doesn't compile as committed (an internally inconsistent block-completion-handler signature, a dropped function argument, and a hard enum redefinition against Apple's own `Security.framework` once actually compiled). `Packages/SigningKit/Vendor/Zsign/` contains the exact same pinned-commit files, reorganized into a layout SwiftPM builds correctly, with four small, documented, mechanical local patches fixing the above. Full detail, including the exact diffs and reasoning: [`Packages/SigningKit/Vendor/Zsign/NOTICE.md`](Packages/SigningKit/Vendor/Zsign/NOTICE.md). No patch changes behavior beyond making the existing, evidently-intended code compile.
- **Isolation**: nothing outside `SigningKit` imports `Zsign`/`ZsignC` directly. All access goes through `SigningKit`'s own `AppSigningEngine` protocol (`ZsignSigningEngine` conformance), so the signing engine can be replaced without touching the rest of the codebase.
- **License — core C++ engine**: MIT, © zhlynn. The upstream root `LICENSE` file (inherited from the `zhlynn/zsign` fork, copied into `Vendor/Zsign/LICENSE`) covers the C++ sources (`archo.cpp`, `bundle.cpp`, `macho.cpp`, `openssl.cpp`, `signing.cpp`, `common/*`).
- **License — Swift/Obj-C++ wrapper layer (`swift/zsign.swift`, `swift/zsign.mm`, `swift/utils.mm`, `swift/utils.hpp`, `swift/zsign.hpp`) — ⚠️ UNRESOLVED, documented rather than assumed**:
  These files only exist on the `package` branch (they are not present on `master`/root, and are not covered by the fork's inherited MIT `LICENSE` file by any clear provenance chain). Their header comments read:
  ```
  //  Zsign.swift
  //  Feather
  //  Created by samara on 17.04.2025.
  ```
  and
  ```
  //  zsign.hpp
  //  feather
  //  Created by HAHALOSAH on 5/22/24.
  ```
  i.e. they originated in the **Feather** project, which is licensed **GPL-3.0**. It has not been established that `samara`/`HAHALOSAH`/`claration` relicensed these specific files when they were merged into this MIT-labeled fork. Sideforge vendors them anyway (per explicit maintainer decision, so Phase 1 signing scaffolding isn't blocked) but:
  - This file, `SECURITY.md`, and the module header comment in `SigningKit/Sources/SigningKit/ZsignSigningEngine.swift` all flag this explicitly.
  - Sideforge's own top-level `LICENSE` is deliberately left unset until this is resolved (see `SECURITY.md#licensing`).
  - **Action item for a maintainer**: contact `claration` and/or the original Feather authors to confirm the license these specific files were contributed under, and update this notice (and add a top-level `LICENSE`) once confirmed.

## OpenSSL (via `krzyzanowskim/OpenSSL`)

- **What**: dependency of the vendored `ZsignC` target (the C++ signing core needs OpenSSL for certificate/PKCS#12 handling) — declared directly in `SigningKit`'s `Package.swift` (`from: "3.3.3001"`, resolved at time of vendoring to `3.6.3000`), mirroring what `claration/Zsign-Package`'s own manifest declares.
- **Source**: [`krzyzanowskim/OpenSSL`](https://github.com/krzyzanowskim/OpenSSL), a prebuilt-binary (XCFramework) SwiftPM/CocoaPods/Carthage distribution of OpenSSL.
- **License**: Apache License 2.0 (OpenSSL 3.x; see upstream `LICENSE.txt`). Apache-2.0 is permissive and compatible with the rest of Sideforge's dependency stack.
- **Isolation**: only ever linked through `SigningKit`'s vendored `ZsignC` target; no other Sideforge code imports it directly.

---

## Tooling (not distributed with the app)

- **[XcodeGen](https://github.com/yonaskolb/XcodeGen)** (MIT) — generates `Sideforge.xcodeproj` from `project.yml`. Build-time only; not linked into the app.

---

## Policy for adding a new dependency

Before adding anything here, per `CONTRIBUTING.md`:

1. Identify its license and confirm it's compatible with Sideforge's own (pending) license.
2. Document its origin and exactly which files/targets it covers.
3. Preserve any required attribution.
4. Isolate it behind a Sideforge-owned protocol wherever practical, so it can be swapped later.
5. Add an entry to this file in the same pull request.
