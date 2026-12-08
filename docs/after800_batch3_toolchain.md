# After-800 batch 3: ownership toolchain

The user approved extending the exhausted original top800 range to the existing
pinned top1000 ranking. Ranks 842–861 were printed before translation. The source
revision is `1ee5d079e0c70319134f3579db345be210b808bb`.

## Compiler

The repository update script built the latest unmodified upstream V checkout:

- Version: `V 0.5.3 c14e93e`.
- Revision: `c14e93ee0cdade3ba3dde2d89482a8ae28f99278`.
- Executable SHA-256: `9b75f1da6f7f8f27393d65553b765cacca53379f84bed2be37f85c312cb73bac`.
- Ownership checking is integrated in the managed `v` executable. No compiler
  patches or historical compiler downgrade were applied.

## Validation

Each completed module receipt records a fresh full production build with
`-ownership -nocache -b c -cc gcc -cflags -pipe -gc none -no-parallel -W -no-skip-unused`,
behavior tests and imported positive controls under normal and ASAN/UBSAN builds,
and expected ownership rejection diagnostics at their annotated source lines.
Leak detection is disabled for the sanitizer runs; resource destruction and
cancellation behavior are tested explicitly where applicable. A module is only
marked completed after its complete source/dependency file sets and validation
inputs match the successful gate.

The [final aggregate](after800_batch3_validation.json) verifies unchanged gates
for all twenty modules: **153 behavior groups**, **22 expected ownership
rejections**, and **20 imported positive controls**. It freshly builds and runs
the combined twenty-module example normally and with ASAN/UBSAN. Collected
module evidence is identified separately from that fresh combined execution.
The combined C build adds `-parallel-cc` and `VJOBS=1`; the required ownership
and no-skip-unused flags remain enabled.

All **31 local module/dependency scopes** reachable from the combined example
are covered by complete file fingerprints. Before and after aggregate execution,
the compiler's tracked tree and executable are checked unchanged, and `cmd/v`
and `vlib` are checked for additional untracked files without ignoring Git-ignored
paths. The aggregate records their Git tree IDs and explicitly scopes this
additional source-input check to combined execution.

The [publication verifier](../scripts/verify_after800_batch3_publication.py)
checks immutable committed bytes, complete scopes, all twenty module receipts,
the combined dependency closure and selection identity against that evidence.
No compiler patches or source changes were used to obtain these results.
