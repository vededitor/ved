# Editor diagnostic native adapters

This module translates the complete production section of `crates/editor/src/diagnostics.rs`, lines 1–647, at Zed revision `1ee5d079e0c70319134f3579db345be210b808bb`: 32 functions, including the three renderer trait methods, and 12 exact comment tokens. The inline test section and test-support-only `active_diagnostic_message` are excluded by the top400 inventory policy. The source crate declares GPL-3.0-or-later. `source_comments.v` preserves the exact comment ledger, and the translated functions retain the corresponding comments inline.

## State and immutable snapshots

`EditorState` contains the diagnostic-owned fields of the missing editor, plus a Weak reference to its native entity. Native integration must keep `diagnostics_allowed`, `lsp_data_allowed`, `inline_allowed`, `show_inline`, and the current maximum severity synchronized with the corresponding editor fields. `lsp_data_allowed` is the missing editor's `lsp_data_enabled()` result, not an independent user preference.

`BufferSnapshot` owns an `Arc[SnapshotData]`. Its entry table and the native immutable snapshot have the same lifetime. Diagnostic messages own their text and an Arc to the original native diagnostic-message identity; the host implements `message_rendered_eq` using the source language service. The module does not substitute plain-text equality for rendered equality. Native point-group queries produce the original source-buffer point ranges, preserving group order and message identities. A `DiagnosticGroup` retains the same buffer snapshot while its owned point-entry vector is consumed by a renderer.

`DiagnosticIterator['a]` carries an explicit loan to its original `BufferSnapshot`, initialized through the reference-returning constructor helper, and an Arc guard for that exact immutable storage. Its `@[noinit]` declaration prevents constructing it directly outside the module. The native `DiagnosticSource` is an owning, destructible cursor over that snapshot's entry table. It must preserve the source `diagnostics_in_range` ordering and yield valid entry indices. The module applies the cursor-direction, severity, nonempty-range, and unnecessary-diagnostic filters lazily. Cursors retain native captures until their final drop. Native anchor conversion, fold intersection, source-buffer mapping, and excerpt membership remain typed missing sibling services.

The navigation filter includes the exact minimum/maximum ordering from the pinned `project_settings.rs`: hint, information, warning, error. `Only` is represented by the optional `only` field; otherwise the range is inclusive. Native LSP diagnostic values that are not one of the four defined severities must be normalized to error, matching the source conversion. The display maximum additionally supports `off`.

## Rendering and native ownership

`set_diagnostic_renderer` moves an owning `DiagnosticRenderer` into an Arc-backed global owner. The host stores that Arc; `global_renderer` returns a clone. The required renderer methods have real typed arguments and no successful defaults. `render_group` consumes the point-group vector, editor snapshot, Weak editor, and optional language registry (zero or one owned handle). `render_hover` preserves its optional markdown-entity result. `open_link` receives exclusive diagnostic state access plus the host's native editor/window context. Native blocks are consumed by `insert_blocks`, which returns native block IDs; the module converts those IDs to a set and removes them when dismissing an active group.

Every native lease is `Arc[NativeHandle]`. Its final release invokes the supplied `NativeRelease.release` exactly once and destroys the owning callback environment through its required `drop`. Implementations declare `Drop`; indirect destructor methods should be `@[markused]`. Owned native method arguments must be consumed or explicitly released, including vectors of Arc handles and callback factories. The fixture adapters demonstrate explicit draining for those vectors. There are no raw captured-function environments.

No renderer is a valid source branch: activation still records the diagnostic group with an empty block set. The all-diagnostics state keeps the original special behavior: dismissing it does nothing, and local LSP pulls are skipped. Active-group validation requires a primary, nonempty diagnostic at the same resolved start with rendered-message equality; it does not add an unrelated group-ID or severity test.

## Inline asynchronous work

`refresh_inline_diagnostics` retains a cancellation lease in the editor and hands an owning `InlineTask` to the native scheduler. Dropping/replacing the lease sets the shared cancellation flag and releases the native task handle. The native release hook must cancel the scheduled or suspended task and destroy its worker. The module checks cancellation at continuation boundaries so a cancelled result cannot be applied.

`complete_inline_task` optionally awaits the timer, upgrades the Weak editor only long enough to snapshot its buffer, then releases that temporary strong owner. `Host.run_inline_background` must execute the module's `compute_inline` with its consumed `InlineWork` on the background executor and return the actual result. It must not replace the computation with adapter-specific behavior. The work owns the immutable snapshot and holds no editor/UI borrow while waiting or computing.

The V computation visits every native diagnostic in source order. It uses only the first message line, preserves empty first lines, creates before-biased anchors, and inserts at the index returned by the source binary-search comparison behavior. Equal anchors retain the source search's tie behavior. The maximum severity is used only by the source enable/off gate here; this function does not add a severity filter that the Rust source lacks. `finish_inline` consumes the completion, verifies cancellation and native editor allocation identity, replaces inline entries, and notifies. Missing/expired editors are ignored. Removing invalid inline entries preserves the source short-circuit rules and notifies only when the count changes.

## LSP pulls

`pull_diagnostics` checks the all-diagnostics state, diagnostics enablement, pull settings, project presence, and buffer presence in source order. The project is downgraded immediately; the strong temporary owner is explicitly released before fetching the buffer. `Host.spawn_lsp_data_tasks` consumes the buffer vector and `PullFactory` under `LspDataKind.pull_diagnostics`, preserving the optional buffer ID used by the missing editor's task manager. It invokes `PullFactory.new_task` with each owned buffer and manages those tasks' cancellation.

The pull worker awaits its debounce timer even when the duration is zero. It upgrades the Weak project only while constructing the native LSP future, then releases that strong owner before awaiting. A failed first project upgrade is ignored. A failed LSP future is logged, and the document-diagnostic-for-edit update is still attempted afterward. The second failed project upgrade is logged through the native GPUI error adapter. `PullSource` owns the buffer and native future captures until completion/cancellation and requires explicit destruction.

## Validation

Run the source/function/comment audit, all-declaration build, behavior tests and strict imported ownership controls with:

```sh
V_COMPILER="$PWD/build/toolchain/v/v" python3 scripts/validate_top400_batch4.py --module editordiagnostics
```

The final focused gate passed on unmodified V 0.5.2, revision `929a437f0278ec29a60348bfc04f629b09c28b30`: 32 production functions, 12 comment tokens, 16 behavior groups, two precise negative ownership fixtures, and one imported positive control. ASan and UBSan passed with `ASAN_OPTIONS=detect_leaks=0`. The strict controls cover a moved snapshot and a local snapshot escaping through the public iterator constructor. The positive control verifies original text-byte identity after an ownership transfer, shared snapshot allocation identity/counts, and final native capture Weak expiry. No claim is made that the compiler rejects every possible aggregate-owner move; operational iterator reads use the guarded immutable allocation rather than its stored origin reference.

Current-compiler cleanup adaptations use explicit destruction at observed omitted release points. Exact count assertions cover snapshot owners after navigation/activation/background work, message owners after dismissal, renderer captures at final global release, temporary editor/project upgrades, and the pull buffer at completion. The compiler source was not changed.
