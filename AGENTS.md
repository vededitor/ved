# Compiler policy

- Always build and validate with the latest unmodified upstream V compiler
  built with `-prod -d ownership`. Update an installed V with `v up`, then run
  `v -prod -d ownership self`. For the managed compiler used in CI, run
  `bash scripts/update_v.sh` and set `V_COMPILER` to the absolute path to
  `build/toolchain/v/v` for focused build and test scripts.
- Use current V syntax, including apostrophe lifetimes (`'a`, `&'a T`, and
  `Type['a]`). Keep ownership checking enabled with `-ownership`.
- Compiler revisions, patches and validation reports under `docs/` and
  `scripts/toolchain/` preserve historical results. They are not toolchain pins
  for new work; do not apply those patches or downgrade V to make a build pass.
- Record the actual V version and source revision used for validation. Report
  compiler failures and partial validation accurately.
