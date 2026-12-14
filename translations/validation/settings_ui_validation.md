# Settings UI translation validation

## Pinned source and scope

- Source: `crates/settings_ui/src/settings_ui.rs`, rank 28, Zed commit
  `1ee5d079e0c70319134f3579db345be210b808bb`.
- Complete file: 313,579 bytes, 8,162 lines, SHA-256
  `6c0d48fd713a69d528f620a202e40f04c65fb4615dbe7e58468a8a3f9409b6a2`.
- Production sections: lines 1–5,448 and the blank separator at line 7,796;
  213,177 production-section bytes. Test modules 5,449–7,795 and 7,797–8,162
  are excluded in place.
- Coverage: 137 executable production bodies and seven trait declarations,
  all 189 production comments, all 40 `SettingsWindow` constructor fields,
  14 actions and all 133 renderer installations in source order.
- Output: twelve V files, 5,062 lines, 174,331 bytes including indexed comments.
- Tests: no tests ported, written or run.

## Completed verification

`record_settings_ui_translation.py` verifies the pinned source SHA-256, exact
production/test sections, source-function inventory, real V declarations,
constructor-field count, exact comment preservation and renderer installation
sequence. The shared declaration checker reports:

```text
settingsui: 137 production function mappings and 7 interface declarations present;
0 test helpers excluded.
```

That helper count refers to standalone test helpers in the production inventory;
both complete inline test modules are separately excluded by
`include_production_suffix=True`.

The preliminary declaration check passed with exit code zero and an empty
diagnostic log:

```sh
TMPDIR=/workspace/scratch/274e2c6428f8/toolchains/tmp \
V3CACHE=/workspace/scratch/274e2c6428f8/toolchains/cache \
/workspace/scratch/274e2c6428f8/toolchains/v/v_ownership_serial \
  -ownership -enable-globals -nocache -no-parallel -message-limit 1000 \
  -check -shared settingsui
```

The toolchain is V 0.5.2 at
`7fc0a72b4dedc8855ccb539f41831ba0ecb49a76`, with the repository's documented
allocator and serial instance-check patches. The ordinary V compiler formatted
the module before the final ownership check. This verification compiles/checks
production declarations and does not invoke a test runner.

The final module manifest SHA-256 is
`6503ac7552a75b7ef68c56fc474c75b55216a2e4384ffffb7b1f9c263ee49b11`.
It hashes the newline-joined `<sha256>  <relative path>` records sorted by path,
without a terminal newline. The machine-readable record lists each file hash.

The final complete native library and merged application build both passed
with ownership checking enabled. The library emitted no diagnostics. The
production example also exited successfully; it uses the real catalogue,
search index and renderer registration data without simulating native replies.
The exact final dependency hashes and native artifact are recorded in
[batch validation](ranks_26_28_30_validation.md) and the
[build record](ranks_26_28_30_build.json).

## Reproduction

```sh
python3 scripts/record_settings_ui_translation.py \
  /path/to/zed/crates/settings_ui/src/settings_ui.rs
python3 scripts/check_translation.py
```

The existing `settingspage` and `devcontainer` modules are imported one way.
Two existing theme writers in `settingspage/appearance_pages.v` now use
statement-level `if`/`else` assignments instead of multi-statement,
value-producing `or` blocks. This preserves default insertion and conversion
behavior while avoiding the pinned compiler's invalid C `.arg0`/`.arg1`
generation. The final native build includes this dependency adjustment.
`devcontainer` is unchanged. `settings_ui_adapters.md` documents all native snapshot and
completion requirements, including focus measurement, fuzzy matching, external
field type metadata, actual window creation, JSONC rewriting and buffer I/O.
Those dependencies remain explicit requests awaiting real native results.
