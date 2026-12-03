# Latest V syntax migration — 2026-12-04

This record describes the compiler fetched and tested for the migration. It is
not a compiler pin: new builds and CI always fetch the latest upstream V using
`bash scripts/update_v.sh`.

## Compiler

- V version: `V 0.5.2 bd8add2`.
- V source: [`bd8add2a9f4aafe06f3fa2e1d6d0cdcf48d63365`](https://github.com/vlang/v/commit/bd8add2a9f4aafe06f3fa2e1d6d0cdcf48d63365).
- Bootstrap C source: `a78389c70c60a8640aae8f32d308cdb20e291213`.
- TCC bundle: `60d606e37e6afe1ac5801fd88c55036a56b7caae`.
- Built from unmodified upstream source with `make`; the normal V driver built
  and selected its ownership-enabled compiler automatically.

The migration replaced 648 caret lifetime annotations in 37 V source files,
plus five annotations in two compile-only fixtures. Embedded V programs and
active documentation now use apostrophe lifetimes too. Regexes, bitwise XOR and
permission patterns were preserved. Historical compiler records and patches
remain historical evidence and are not applied to current builds.

## Successful compilation and native regressions

Every module below passed:

```sh
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel -check -shared "$module"
bash "scripts/test_${module}.sh"
```

| Module | Ownership check | Native test files | Passing test functions |
| --- | --- | ---: | ---: |
| `projectpanel` | Passed | 1 | 24 |
| `sidebar` | Passed | 1 | 25 |
| `multibuffer` | Passed | 3 | 53 |
| `bedrock` | Passed | 2 | 18 |
| `zetaprompt` | Passed | 3 | 31 |
| `blockmap` | Passed | 2 | 22 |
| `languagebuffer` | Passed | 3 | 30 |
| `lspcommand` | Passed | 5 | 49 |
| `editorsplit` | Passed | 1 | 25 |
| **Total** | **9 passed** | **21** | **277** |

The full source inventory and comment audit (`python3 scripts/check_translation.py`)
also passed, including the concurrently added `keymapfile` inventory. Python
compilation, affected shell syntax, all workflow YAML parsing and
`git diff --check` passed. No upstream Rust tests were added or ported for this
migration.

## Public ownership rejection probes

`python3 scripts/check_ownership.py` correctly selects its seven first-line
expectation fixtures. Forty-four fixtures for Collab RPC, GPUI App, GPUI
callbacks and GPUI Platform remain assigned to their existing specialized
runners; they are not counted as generic fixture failures or as passing tests.

The generic suite exits **1**, with **five of seven** checks passing:

| Fixture | Result on this V revision |
| --- | --- |
| `arc_borrow_escape.v.txt` | Rejected as expected |
| `multibuffer_cursor_escape.v.txt` | Rejected as expected |
| `multibuffer_handle_move.v.txt` | Rejected as expected |
| `multibuffer_snapshot_escape.v.txt` | Incorrectly accepted |
| `projectpanel_frame_move.v.txt` | Rejected as expected |
| `projectpanel_state_escape.v.txt` | Incorrectly accepted |
| `sidebar_row_escape.v.txt` | Rejected as expected |

The accepted cases return a reference to a field of a local owner through
`MultiBuffer.read()` or `ProjectPanel.read_state()`. Both accessors carry explicit
receiver and return lifetimes. Forwarding through private reference helpers did
not restore rejection; those experiments were reverted. The generated C for
the MultiBuffer probe retains a field pointer and then drops the owner's
snapshot before returning it, confirming that acceptance is not an independent
owned copy. The invalid programs were never executed.

These are current upstream ownership-checker limitations. The assertions remain
strict, so the ownership CI job is expected to fail on this V revision until
upstream rejects both escapes. No compiler patches, downgrade, destructor
changes, checker bypasses or relaxed negative expectations were used to make a
check appear successful.

## Combined application

The following command was attempted twice and was killed with exit status 137
in the constrained local workspace, without compiler diagnostics:

```sh
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel -check .
```

This is not recorded as a successful combined application check or native build.
The nine individual module checks and 277 native test functions above completed
successfully. CI runs the combined check in its own job so the two strict
borrow-escape failures do not prevent it from running.

Local command logs and machine-readable module/native results were written under
ignored `build/latest-v-validation/`. Earlier validation JSON files were not
rewritten to claim current results.
