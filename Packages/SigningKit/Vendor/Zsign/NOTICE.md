# Vendored: Zsign

This directory contains a **restructured, local copy** of source files from
[`claration/Zsign-Package`](https://github.com/claration/Zsign-Package) (a fork of
[`zhlynn/zsign`](https://github.com/zhlynn/zsign)), pinned to commit
`7800691e2e65c123987cbb0b0b56de9f2cdc4576` on the `package` branch.

## Why a local copy instead of a remote SwiftPM dependency

`claration/Zsign-Package`'s own `Package.swift` (on the `package` branch) declares its `ZsignC`
target's C++/Obj-C++ sources using paths that reach *outside* the target's declared `path` (via
`"../swift/utils.mm"` and `"../swift/zsign.mm"`, since the target's `path` is `src` but those two
files live in the sibling `swift/` directory). SwiftPM does not compile source files outside a
target's own path even when they're listed in `sources:` — it silently drops them (visible as a
"found N unhandled files" warning), which is invisible until something actually needs those
symbols at *link* time. Building an isolated library target (`swift build`) doesn't trigger this;
linking a real executable or test bundle against it (`swift test`, or Sideforge's own app target)
fails with undefined symbols (`_zsign`, `_CheckIfSigned`, `_InjectDyLib`, etc.) — this was
reproduced directly while integrating this dependency into Sideforge.

Rather than depend on a package whose manifest doesn't actually build a linkable product, this
directory reorganizes the **same pinned-commit files** into a layout SwiftPM handles correctly:
`Sources/ZsignC` (the C++ core plus the Objective-C++ Swift-bridging files, all now siblings) and
`Sources/Zsign` (`zsign.swift`, the public Swift API). No source file's content was modified —
only its location. `krzyzanowskim/OpenSSL` remains a normal remote SwiftPM dependency, exactly as
the upstream manifest declares it.

## What's included

- `Sources/ZsignC/`: `archo.{cpp,h}`, `bundle.{cpp,h}`, `macho.{cpp,h}`, `openssl.{cpp,h}`,
  `signing.{cpp,h}`, `common/*` — the exact `.cpp` translation units the upstream manifest
  compiles, plus every `.h` header for transitive `#include` resolution — and `utils.{mm,hpp}`,
  `zsign.{mm,hpp}` (the Objective-C++ bridge). `certcheck.h`/`metadata.h` are present because
  `zsign.h`-family headers reference them, but their `.cpp` counterparts were never part of the
  upstream target's compiled sources either, and remain excluded here for the same reason.
- `Sources/Zsign/zsign.swift`: the public Swift API (`Zsign.sign`, `.verify`-equivalent
  `checkSigned`, dylib injection/removal, `checkRevokage`).
- Not vendored: `src/zsign.cpp` (the standalone CLI's `main()`, irrelevant to a library target),
  `src/common/archive.cpp` (excluded by the upstream manifest itself), and `src/third-party/`
  (zlib/minizip — not referenced by any of the compiled sources above).

## Local patches (on top of the pinned commit, not a modification of upstream)

The pinned commit `7800691e2e65c123987cbb0b0b56de9f2cdc4576` itself does not compile, and even
once it does, doesn't run correctly in every case — its own `swift/zsign.mm` is internally
inconsistent, independent of the path issue above. Five minimal, mechanical fixes were applied
directly in `Sources/ZsignC/zsign.mm` and `Sources/ZsignC/common/mach-o.h` (each marked inline
with a `SIDEFORGE PATCH` comment):

1. **Inconsistent `completionHandler` block type.** This exact commit's own diff
   ("fix ios oriented stuff") updated `zsign.hpp`'s declaration and the function body's
   `completionHandler(bRet)` call site to a 1-argument block (`void(^)(BOOL success)`), but left
   the out-of-line `int zsign(...)` definition's parameter *type* declared as the old
   2-argument block (`void(^)(BOOL success, NSError *error)`) — a self-inconsistency that fails
   to compile (`conflicting types for 'zsign'`). Fixed by matching the definition to the header
   and call site, which were already correct.
2. **Dropped `arrRemoveDylibNames` argument.** `bundle.h`'s single-`ZSignAsset` `SignFolder`
   overload takes 11 arguments, including `arrRemoveDylibNames`. The call site in `zsign.mm`
   passed only 10 — omitting that argument entirely, even though a local
   `vector<string> arrDisDylibFiles` was already declared immediately above for exactly this
   purpose and simply never wired through. This predates the pinned commit (present in its
   parent, `1996259`, too). Fixed by passing `arrDisDylibFiles` through.

A third, related issue surfaced only once the two above were fixed and the Obj-C++ bridge files
actually compiled for the first time: `common/mach-o.h` defines a portable `enum
eSecRequirementType` explicitly commented "(from CSCommon.h)" — i.e. it duplicates Security
framework's real `<Security/CSCommon.h>` enum of the same name and values, for non-Darwin builds
that don't have that framework. On Apple platforms this collides with the real header wherever
both end up in the same translation unit (Objective-C++ files that `#import <Foundation/...>`
pull it in transitively; plain `.cpp` files sharing this header don't) — an unscoped C `enum`
can't be redefined even with identical values, unlike a macro. Renamed our copy
(`eSecRequirementType` → `eZSignSecRequirementType`, `kSecHostRequirementType` →
`kZSignHostRequirementType`, etc., same integer values) in `common/mach-o.h`, and updated
`signing.cpp`'s one call site to match, rather than conditionally omitting the definition — a
translation-unit-dependent `#ifndef __APPLE__` guard would have fixed the `.mm` files while
breaking the plain `.cpp` files that never see the real header. A handful of `CPU_SUBTYPE_ARM*`
*macros* in the same header have the identical collision but only warn (`-Wmacro-redefined`,
harmless since the values match) rather than error, and were left as-is for the same
translation-unit-dependent reason — see the inline comment above them.

A third defect — this one only surfaced by actually *running* a successful ad-hoc sign in
`SigningKitTests.SigningPipelineTests`, not by getting the code to compile — is that `int
zsign(...)`'s `completionHandler(bRet);` call was unconditional, but the Swift entry point
(`Zsign.sign(...completion: ((Bool) -> Void)? = nil)`) makes the completion handler optional and
passes a `nil` Objective-C block when a caller (like `ZsignSigningEngine`, which only needs the
return value) doesn't supply one. Invoking a nil block crashes with `EXC_BAD_ACCESS` — reproduced
as a real `SIGSEGV` signing a genuine `clang`-built test executable ad-hoc with no completion
handler. Fixed with a nil check (`if (completionHandler) { completionHandler(bRet); }`).
`checkCert`'s completion handler isn't affected — its Swift wrapper (`Zsign.checkRevokage`)
declares it non-optional (`@escaping`, no `?`), so Swift's type system already guarantees a real
block reaches it.

A fourth issue, related to the second (dropped-argument) bug above: `common/mach-o.h` defines a
portable `enum eSecRequirementType` explicitly commented "(from CSCommon.h)" — i.e. it duplicates
Security framework's real `<Security/CSCommon.h>` enum of the same name and values, for
non-Darwin builds that don't have that framework. On Apple platforms this collides with the real
header wherever both end up in the same translation unit (Objective-C++ files that
`#import <Foundation/...>` pull it in transitively; plain `.cpp` files sharing this header don't)
— an unscoped C `enum` can't be redefined even with identical values, unlike a macro. Renamed our
copy (`eSecRequirementType` → `eZSignSecRequirementType`, `kSecHostRequirementType` →
`kZSignHostRequirementType`, etc., same integer values) in `common/mach-o.h`, and updated
`signing.cpp`'s one call site to match, rather than conditionally omitting the definition — a
translation-unit-dependent `#ifndef __APPLE__` guard would have fixed the `.mm` files while
breaking the plain `.cpp` files that never see the real header. A handful of `CPU_SUBTYPE_ARM*`
*macros* in the same header have the identical collision but only warn (`-Wmacro-redefined`,
harmless since the values match) rather than error, and were left as-is for the same
translation-unit-dependent reason — see the inline comment above them.

All four are pre-existing upstream defects, not something introduced by this restructuring — a
maintainer should consider reporting them to `claration`/`zhlynn` upstream.

A fifth change, this one purely mechanical and specific to the restructuring itself (not an
upstream defect): `include/ZSign.h`, the module's public umbrella header, included
`"../../swift/zsign.hpp"`/`"../../swift/utils.hpp"` — paths matching the *original* repo layout
(two levels up from `src/include/` reaches the sibling `swift/` directory). In this flattened
layout, both files are one level up from `Sources/ZsignC/include/`, so the paths were updated to
`"../zsign.hpp"`/`"../utils.hpp"`.

## License

See `LICENSE` in this directory (MIT, © zhlynn) for the C++ core. **The Objective-C++/Swift
bridge files (`utils.{mm,hpp}`, `zsign.{mm,hpp}`, `zsign.swift`) carry a separate, unresolved
licensing question** — see `THIRD_PARTY_NOTICES.md` at the repository root for the full detail.
Do not treat this NOTICE as resolving that question; it documents only the build restructuring.
