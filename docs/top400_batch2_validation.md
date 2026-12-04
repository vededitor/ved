# Ten selected top400 ownership translations

## Result and scope

This batch translates ten previously unported production sources selected from `top400.txt`, at Zed revision `1ee5d079e0c70319134f3579db345be210b808bb`. Translation and independent review ran in parallel, and completed modules were pushed incrementally to `main`.

The completed batch contains **164 production functions and 391 exact Rust comment tokens**. The audit checks each pinned Git blob, complete function mappings, mapped V symbols, and every production comment. Source comparison and runtime regressions separately check behavior; a symbol inventory alone is not a semantic-equivalence proof. Inline Rust test modules and the cursor source's standalone test helper are excluded, following the production ranking scope.

| Rank | Rust source | V module | Functions | Comment tokens | Behavior groups | Negative / positive ownership |
| ---: | --- | --- | ---: | ---: | ---: | ---: |
| 238 | `crates/editor/src/emmet_ext.rs` | [emmetext](../emmetext) | 19 | 0 | 8 | 1 / 1 |
| 250 | `crates/agent/src/tools/write_file_tool.rs` | [writefiletool](../writefiletool) | 7 | 29 | 5 | 1 / 1 |
| 285 | `crates/vim/src/normal/paste.rs` | [vimpaste](../vimpaste) | 3 | 17 | 10 | 1 / 1 |
| 320 | `crates/outline/src/outline.rs` | [outlinepicker](../outlinepicker) | 23 | 1 | 12 | 2 / 1 |
| 326 | `crates/gpui/src/elements/animation.rs` | [gpuianimation](../gpuianimation) | 31 | 66 | 13 | 2 / 1 |
| 327 | `crates/gpui/src/keymap.rs` | [gpuikeymap](../gpuikeymap) | 13 | 49 | 11 | 2 / 1 |
| 328 | `crates/editor/src/cursor_animation.rs` | [cursoranimation](../cursoranimation) | 37 | 11 | 12 | 1 / 1 |
| 343 | `crates/agent/src/tools/list_directory_tool.rs` | [listdirectorytool](../listdirectorytool) | 6 | 37 | 5 | 1 / 1 |
| 356 | `crates/editor/src/jsx_tag_auto_close.rs` | [jsxautoclose](../jsxautoclose) | 6 | 21 | 8 | 1 / 1 |
| 375 | `crates/prompt_store/src/rules_to_skills_migration.rs` | [rulesskillsmigration](../rulesskillsmigration) | 19 | 160 | 8 | 1 / 1 |

## Ownership implementation

Consuming arguments and builders move their owners. Explicit clones create independent cursor snapshots or retain shared Arc allocations as required by Rust. Immutable and mutable borrows retain their access rules; keymap binding views use apostrophe lifetimes and cannot escape their map. Arc/Weak leases retain editors, buffers, workspaces, pickers, predicates and task payloads, with concrete Drop cleanup for native sessions, tasks and handles.

Owned callable implementations translate captured Rust closures in animation and cursor filtering. They preserve mutable predicate state and release captured owners after consumption or after the final shared easing owner drops. This matters on the recorded unmodified V compiler: ordinary raw function-value environments do not receive the captured-owner destruction needed by these operations. Consuming helpers and explicit owning carriers also avoid partial-field cleanup errors. No compiler patch, downgrade or private generated-C cleanup hook is used.

## External services

Missing sibling/native services have typed contracts. These cover LSP and syntax snapshots, snippets, editor/excerpt routing, project/worktree/filesystem access, native edit sessions and registers, layout/paint, spring integration, wake scheduling, key/context comparison, prompt stores and persistence. The translated modules execute their production decisions and transformations; the host supplies the native service implementations.

Outline search owns cancellable work and awaits independently of the delegate. Its later UI completion upgrades the Weak picker before applying results. Animation owns its timer and callable captures. External function hooks are noncapturing entry points; source-owned callable captures use owning objects. Cursor animation supplies its geometry and spring logic locally and accepts monotonic timestamps from the host.

Each `docs/<module>_translation.json` records source mappings and adapter contracts. Additional `docs/<module>_adapters.md` guides describe integration where present. The combined executable verifies compilation and linkage; it does not invoke live native editor services.

## Verification

The full local gate passed with **V 0.5.2 d2f35cf**, unmodified compiler revision **`d2f35cf92381fa807eb2fb89546d975ba4397d34`**:

- All ten exact source/function/comment audits.
- Every production declaration compiled with `-ownership -enable-globals -no-parallel -cc gcc -gc none -nocache -no-skip-unused -shared`.
- **92 behavior regression groups**.
- **13 negative ownership fixtures**, rejected for their intended move or escaping-borrow diagnostics. Matching uses actual diagnostic messages and excludes echoed source markers.
- **10 positive controls**, compiled and executed.
- One executable importing all ten modules, built with `-ownership -no-skip-unused` and run successfully.

Runtime checks include exact shared-owner counts, Weak expiry, native release counts, cancellation and error cleanup. Keymap and outline additionally passed their documented AddressSanitizer/UndefinedBehaviorSanitizer behavior runs with process-wide leak scanning disabled. Those supplemental results are described in their module guides; the collective report records the common gate above.

The [machine-readable report](top400_batch2_validation.json) records every result and SHA-256 fingerprints of module and fixture files. The [selection manifest](top400_batch2_selection.json) records pinned source identities and completion. CI runs the same complete-batch command and retains compiler/runtime logs.

## Review corrections

Independent review and regressions corrected visual paste register effects, same-offset insertion anchors, keybinding action-input metadata and optional shared-owner reads, outline global callback routing and cancellable search ownership, animation callback/timer cleanup, and cursor predicate capture cleanup. Cursor regressions also cover active-scroll momentum, short retargeting, existing newest-selection state, source-compatible f32 operations and bounds arithmetic.

## Reproduce

From the repository root:

```sh
mkdir -p build/tmp
TMPDIR="$PWD/build/tmp" bash scripts/update_v.sh
V_COMPILER="$PWD/build/toolchain/v/v" python3 scripts/validate_top400_batch2.py --require-complete --jobs 3
```

The compiler policy refreshes unmodified upstream V; the recorded revision identifies the compiler used for these results. For a focused module check, omit `--require-complete` and pass `--module <name>`.
