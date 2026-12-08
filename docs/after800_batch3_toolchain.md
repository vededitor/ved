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

The final aggregate will collect those unchanged module gates and freshly build
and run the combined example normally and with ASAN/UBSAN. It will not describe
collected module evidence as a new run of every individual test. Immutable
publication verification checks committed bytes against that evidence.
