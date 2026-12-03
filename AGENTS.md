# Compiler policy

- Always build and validate with the latest unmodified upstream V compiler.
  Run `bash scripts/update_v.sh` to refresh the managed compiler at
  `build/toolchain/v/v`, then set `V_COMPILER` to its absolute path when using
  focused build or test scripts. An existing external V installation must be
  updated with `v up` before use.
- Use current V syntax, including apostrophe lifetimes (`'a`, `&'a T`, and
  `Type['a]`). Keep ownership checking enabled with `-ownership`.
- Compiler revisions, patches and validation reports under `docs/` and
  `scripts/toolchain/` preserve historical results. They are not toolchain pins
  for new work; do not apply those patches or downgrade V to make a build pass.
- Record the actual V version and source revision used for validation. Report
  compiler failures and partial validation accurately.
