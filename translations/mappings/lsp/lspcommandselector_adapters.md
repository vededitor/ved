# LSP command selector native adapters

This module translates all 24 production functions in `crates/lsp_command_selector/src/lsp_command_selector.rs` at Zed revision `1ee5d079e0c70319134f3579db345be210b808bb`, lines 1–467. The pinned region contains no comment tokens. The source crate declares GPL-3.0-or-later. Source function identities and completion splits are recorded in `lspcommandselector_translation.json`.

## Ownership and scheduling

`NativeHandle` owns a native identity and one explicit `NativeRelease` environment. Its final `Arc` release calls the native release hook once and then destroys the environment. Implementations declare `Drop` and release each captured owner from `drop`; indirect destructors should be `@[markused]`. Stateless observer/action handler values have no closure environments.

`Selector` owns the picker entity. `Host.new_picker` consumes the actual V `Delegate` and must store it in the picker entity for the picker's whole lifetime. It creates the source's uniform-list picker. `Host.new_arguments_editor` creates a single-line editor with the supplied exact placeholder. `Host.toggle_modal` consumes the request and retains its LSP store/commands until the modal constructor uses them. The native constructor supplies its selector entity to `new`; the delegate receives only a `Weak` selector. A retained picker therefore keeps its delegate alive even after an outer selector value is destroyed.

`update_matches` returns an owning `MatchTask`. `complete_match_task` awaits its source without retaining an exclusive delegate/UI borrow. The native GPUI scheduler invokes `finish_matches` under the picker's update context. It upgrades the task's Weak picker and checks allocation identity before applying matches, resetting selection to zero without selection notification, and notifying the picker. Dropping an uncompleted task destroys its source and all source captures. Empty queries enumerate the original candidate order; nonempty queries invoke the missing fuzzy service with `(case_sensitive=false, smart_case=true, maximum=100, cancellation=false)`.

Execution has a native scheduler job and a separate cancellation lease because GPUI's `Task<()>` handle belongs to `Execution::Running`. `Host.execute_command` starts the missing LSP operation and returns an owning source plus cancellation handle. `Host.spawn_execution` consumes the worker, schedules it after `confirm` returns, and retains it until it completes or cancellation is delivered. Releasing the delegate's cancellation lease must cancel the queued/running worker and cause the scheduler to destroy it. The worker retains only a Weak picker. `complete_execution_task` awaits and formats/logs the result; `finish_execution` runs in the matching picker update context, releases the running handle, unlocks the arguments editor, notifies, and dismisses only after success. A dropped picker is never resurrected.

These boundaries are typed, required services without successful fallback implementations. No native adapter may run a completion while holding a stale V delegate reference or keep borrowed UI context across an await.

## Service contracts

`Host.active_editor` combines workspace active-item lookup and the original editor downcast. `editor_singleton` resolves the editor's multibuffer singleton; `editor_active_buffer` is used only if the singleton is absent. Buffer IDs passed to the host identify native entity handles; the host must resolve the underlying remote buffer ID for opened-server queries. `buffer_worktree` performs the missing file downcast/project worktree lookup and reports visibility. The V iterator implements adapter-name filtering and the original priority: opened-server membership, then visible worktree equality when both worktrees exist, otherwise allowance. Provider lookup remains lazy; action rendering stops after the first available command. `execute_command_provider` returns none for either a missing capabilities entry or a missing execute-command provider.

The module sorts and deduplicates commands by server name, numeric server ID, then command, reproducing the source `BTreeSet`. Input command vectors are consumed by the constructor; normalization uses owned clones of immutable command text to avoid current compiler projected-array move diagnostics. The native command entities and callbacks retain their original shared ownership and identity.

`deserialize_json_stream` is the missing serde_json streaming deserializer: parse every successive JSON value and return the complete vector only when the entire trimmed stream parses. A partial parse followed by an error must return an error. The module performs Rust Unicode-whitespace trimming, empty handling, and whole-text string fallback. `ExecuteSource.await_result` returns the exact serde_json display text for a present value; native errors must preserve anyhow's alternate-display error chain in `err.msg()`. The module applies the original success/failure log messages.

The renderer consumes `SelectorRender`, `MatchRow`, and `Footer` as exact GPUI properties: vertical selector, key context and action binding, selected/disabled sparse inset rows, highlighted positions, muted small server labels, and the source footer spacing/border/labels/keybinding. Running status is muted; failed status uses the error color. `arguments_keybinding` resolves `ToggleArgumentsFocus` in the arguments editor focus context.

## Validation

Use the latest unmodified compiler and run:

```sh
V_COMPILER="$PWD/build/toolchain/v/v" python3 scripts/validate_top400_batch4.py --module lspcommandselector
```

The gate audits the exact pinned source, compiles every production declaration with ownership enabled, runs focused branch/lifetime tests, checks a precise moved-command diagnostic, and runs an imported native-capture ownership control. The final focused gate passed on unmodified V 0.5.2, revision `929a437f0278ec29a60348bfc04f629b09c28b30`: 24 functions, zero source comment tokens, 12 behavior groups, one negative and one imported positive control. ASan and UBSan also passed with `ASAN_OPTIONS=detect_leaks=0`. Native GUI/LSP services are represented by observable fixtures; a linked production GUI adapter is not supplied by this standalone source translation.

## Completion guard regression checks

Dismissal explicitly releases its successful Weak-upgrade selector guard. Exact selector/picker counts after match and execution completion, including identity mismatch, verify that these synchronous callbacks retain no extra native owner. The focused ownership gate passes with these assertions enabled.
