# Ranks 151–155: publication and validation status

Published to `main` on 2026-12-04. The user explicitly directed publication
without waiting for CI or tests. Final compilation and test success are **not
claimed** for these revisions.

## Published source commits

- Rank 151, `codelens`: [`1f8738d`](https://github.com/vlang/zed.v/commit/1f8738d27c77eb676d6c65e84a98c9271269b889)
- Rank 152, `projectdiff`: [`3e9f59c`](https://github.com/vlang/zed.v/commit/3e9f59c86ed7377e8975113862060b641ea9f6d0)
- Rank 153, `markdownparser`: [`3ee42c7`](https://github.com/vlang/zed.v/commit/3ee42c7787f4a76ee26adf170f0e530aa936330f)
- Rank 154, `macosseatbelt`: [`1a244a1`](https://github.com/vlang/zed.v/commit/1a244a1ae53502638eba34559dcf96cfdcb62d91)
- Rank 155, `vimvisual`: [`695c8ab`](https://github.com/vlang/zed.v/commit/695c8ab58d51f57c049bb75933e4685cee2f8190)

## Source and ownership scope

The source revision is `1ee5d079e0c70319134f3579db345be210b808bb` in
`zed-industries/zed`. The source manifest records exact Git blob identities,
production regions and V declarations. The five ports cover 107 production
function bodies and 356 Rust comment lines. Seatbelt also preserves its
source-local directory closure and 19 raw policy blocks.

The implementations use V ownership mode, explicit immutable/mutable borrows,
moving task and aggregate values, real Arc/Weak handles, and a Drop owner for
the temporary Seatbelt configuration file. No V compiler source was patched,
and no ownership check was disabled to accept a port.

## Checks prepared and partial evidence

Earlier CI built unmodified upstream V **0.5.2** at
`bd8add2a9f4aafe06f3fa2e1d6d0cdcf48d63365`; the ownership documentation blob
was `42cf38146d33891b9186f8207150b1a1f8a9ec37`. This records the actual
compiler used in those preliminary runs, not a compiler pin.

Preliminary runs found parser/API and ownership errors. Corresponding source
fixes were applied, but the user stopped the validation cycle before the latest
consolidated revisions completed. Test execution was changed to direct test
binaries after invoking `v test` with ownership flags caused unrelated
ownership errors while building upstream's test runner.

The repository contains the focused behavior tests, ten negative ownership
probes, an exact-source declaration/comment audit, twenty Seatbelt comparisons
against the unchanged pinned Rust generator, and a combined five-module
example. These prepared checks are not recorded as passing.

To resume validation, refresh V with `bash scripts/update_v.sh`, then run
`V_COMPILER="$PWD/build/toolchain/v/v" bash scripts/build_ranks_151_155.sh`.
The script keeps `-ownership` enabled, compiles all production declarations
with `-no-skip-unused -shared`, and reports per-module results.
