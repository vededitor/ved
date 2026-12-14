# Compiler policy

- Always build and validate with the latest unmodified upstream V compiler
  built with `-prod -d ownership`. Update an installed V with `v up`, then run
  `v -prod -d ownership self`. For the managed compiler used in CI, run
  `bash scripts/update_v.sh` and set `V_COMPILER` to the absolute path to
  `build/toolchain/v/v` for focused build and test scripts.
- Use current V syntax, including apostrophe lifetimes (`'a`, `&'a T`, and
  `Type['a]`). Keep ownership checking enabled with `-ownership`.
- Compiler revisions, patches and validation reports under `translations/` and
  `scripts/toolchain/` preserve historical results. They are not toolchain pins
  for new work; do not apply those patches or downgrade V to make a build pass.
- Record the actual V version and source revision used for validation. Report
  compiler failures and partial validation accurately.

# Repository architecture

- Put application modules under `modules/` in their architectural subsystem.
  Use dotted imports such as `modules.text.textbuffer`. Keep entry points under
  `cmd/` and development-only modules under `tooling/`.
- Keep module tests and their private fixtures alongside their code. Put
  cross-module checks under `tests/` and shared application assets under
  `assets/`. Do not create top-level application module directories.
- Reuse existing modules and keep dependencies directed toward lower-level
  services and foundations. Preserve translated ownership, borrowing, lifetime,
  destruction and concurrency semantics without adding ownership bypasses,
  unnecessary cloning, or duplicate compiler and standard-library primitives.
  Resolve general compiler and standard-library limitations upstream in
  `vlang/v`.
- Keep Rust revisions, source paths, function mappings, ownership adaptations
  and validation results under `translations/`. Use current repository paths
  for new records and preserve the contents of historical records. Resolve
  their former paths through `translations/manifest.json`.
- Treat relocations and behavior changes as separate changes. Verify that
  structural changes preserve source coverage and ownership validation.
