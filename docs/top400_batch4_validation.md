# Top400 batch 4 validation

All ten selected translations passed the complete source, ownership, behavior and combined-link gate.

Source revision: `1ee5d079e0c70319134f3579db345be210b808bb`. Selection baseline: `a9e0384b326fe5f230b04bbcd802f98498f70000`.

Compiler: **V 0.5.2 03b6396**, unmodified upstream revision `03b6396996becea6f8a2d9fbce698aa978dcd54c`.

| Rank | V module | Rust primary source | Production functions | Source comments | Behavior groups | Negative / positive controls |
|---:|---|---|---:|---:|---:|---:|
| 235 | `keystrokeinput` | `crates/keymap_editor/src/ui_components/keystroke_input.rs` | 25 | 22 | 17 | 2 / 1 |
| 248 | `documentsymbols` | `crates/editor/src/document_symbols.rs` | 6 | 17 | 16 | 2 / 1 |
| 256 | `tasksui` | `crates/tasks_ui/src/tasks_ui.rs` | 10 | 12 | 18 | 1 / 1 |
| 263 | `remoteconnections` | `crates/recent_projects/src/remote_connections.rs` | 14 | 5 | 21 | 2 / 1 |
| 265 | `devcontainerdocker` | `crates/dev_container/src/docker.rs` | 39 | 36 | 25 | 2 / 1 |
| 273 | `taskmodal` | `crates/tasks_ui/src/modal.rs` | 21 | 12 | 15 | 2 / 1 |
| 347 | `lspcommandselector` | `crates/lsp_command_selector/src/lsp_command_selector.rs` | 24 | 0 | 12 | 1 / 1 |
| 348 | `anthropicprovider` | `crates/language_models/src/provider/anthropic.rs` | 33 | 20 | 28 | 2 / 1 |
| 373 | `editordiagnostics` | `crates/editor/src/diagnostics.rs` | 32 | 12 | 16 | 2 / 1 |
| 395 | `textdiffview` | `crates/git_ui/src/text_diff_view.rs` | 22 | 3 | 21 | 2 / 1 |

Totals: **226 production functions**, **139 exact source comment tokens**, **189 behavior groups**, **18 rejected ownership fixtures**, and **10 passing imported ownership controls**.

## Gate

The gate verifies each pinned source blob and complete function/comment map, compiles every production declaration, runs every behavior test, matches negative controls against actual error diagnostics, and checks native ownership from importing executables. It rejects runtime repeated-free reports even if the process exits with code zero. Each module report records SHA-256 fingerprints of the exact files validated.

```sh
bash scripts/update_v.sh
V_COMPILER="$PWD/build/toolchain/v/v" python3 scripts/validate_top400_batch4.py --require-complete --jobs 3
```

All builds use `-ownership -enable-globals -no-parallel -cc gcc -gc none -nocache`. Per-module production builds add `-no-skip-unused -shared`. The combined executable imports all ten modules, links every production declaration with `-no-skip-unused`, and runs successfully. It invokes no native adapters.

Per-module ASan and UBSan checks also passed with leak detection disabled. Their actual compiler revisions are recorded separately in `sanitizer_results`; the final complete gate records the refreshed latest compiler above. Exact native release/count/Weak-expiry assertions remained enabled.

## Ownership and source fidelity

The translation preserves consuming transfers, synchronous borrows, shared Arc identities, Weak callback targets, and owning asynchronous captures. Explicit apostrophe lifetimes and guarded original storage are used for the public keystroke and diagnostic snapshot views. Native callback and future environments require destructors; completed and cancelled work releases captured owners. Regression assertions cover successful Weak-upgrade cleanup, task cancellation, same-allocation storage, and exact native destructor counts.

Selection expansion and anchor rebasing, timer-first debounce, task-context filtering, stable task ordering, diagnostic navigation and inline insertion, Docker error/retry branches, model/credential refresh, and streaming limiter ownership are implemented in the translated modules. Missing native operations remain typed adapter contracts documented per module.

## Limits

- Missing sibling/native services use required typed adapters. Native GUI, LSP, Docker, credentials and HTTP integrations were not exercised against production services.
- This validates these ten translations and their combined all-declarations executable, not a complete runnable Zed editor.
- Current V does not reject every local-reference or aggregate-loan escape. Only actual expected error diagnostics are counted as negative controls; original allocation guards cover documented unsupported cases.
- Imported generic native-future implementations can bypass their declared Drop. Required concrete owning facades pass exact release and Weak-expiry controls. The failing generic probe is retained and excluded from passing checks.
- Explicit native-owner destruction and one-slot move carriers address observed cleanup issues without modifying the compiler. ASan/UBSan checks do not establish leak freedom when leak detection is disabled.

The recorded compiler revision describes this run. The CI workflow intentionally builds latest unmodified upstream V for future runs.
