# Edit-file tool adapter guide

This module translates rank 84, `crates/agent/src/tools/edit_file_tool.rs`, from Zed commit `1ee5d079e0c70319134f3579db345be210b808bb`. Its seven production bodies, six macros, two closures, two derive sites and 35 production comments are mapped. The explicitly `#[cfg(test)]` authorization helper and trailing inline test module are excluded. The source and translation retain **GPL-3.0-or-later** licensing. Exact source, Cargo and sibling-contract hashes are in `edit_file_tool_upstream.json`.

## Entry points and owners

`new_tool` consumes a project entity, weak thread entity, action-log entity, language-registry owner and `Host`. Its `Tool` retains an actual `sync.arc.Arc[Context]`. Cloning the tool retains that context. The thread stays weak; constructing or using the tool does not resurrect a destroyed thread.

`Host.owners` must contain actual callback-context owners, unless the caller explicitly declares a process-lifetime `static_context`. A numeric `context_id` or function pointer supplies dispatch, not ownership. Stored project/action-log/language handles and weak-thread wrappers acquire service parents. `context_snapshot` returns retained owners, allowing a snapshot to outlive the tool while its native release callbacks remain valid.

**Producer obligation:** `new_native` represents an already acquired native resource whose release callback is valid for that resource's lifetime. `retain_native` adds service parents to the returned wrapper while preserving its Arc identity. These parent additions are per wrapper, not a mutation of the shared resource control block. An external original or clone that lacks those parents and survives all retained wrappers must already retain an independently valid callback context. Producers must not keep an unparented clone beyond its callback service lifetime. The port's lifetime guarantee covers its retained wrappers and their clones, not such unrelated producer-held unparented clones.

`run` consumes tool, input and event stream into a unique `Task`. The foreground integration schedules the task and calls `poll_run` when its receiver is ready. Execution starts on the first executor poll, preserving the source's `cx.spawn(async move ...)` boundary. A pending result has `ready == false`. A completed result owns the sibling output, including an actual Arc-backed old-text owner on success. Completion consumes the result once. Dropping an unfinished task releases its receiver and captured request, then session and stream owners, before the callback service can disappear.

`replay` consumes input, output and events; the unused input remains owned for the synchronous call. `initial_title` consumes its full-or-partial input carrier and borrows the tool. Full paths go directly to the sibling title leaf. Partial input is decoded locally, its optional path is cloned by the translated selector, and Rust's Unicode whitespace set is trimmed. Missing, invalid or blank partial paths produce `Editing file`.

## Required native and sibling operations

`Host.request(context_id, &Request)` borrows the request for one call. A callback that retains data must retain owners, never addresses into the temporary request. The V task additionally retains the complete owning request throughout a pending await. `Host.poll(context_id, &Native)` polls one owned receiver. A pending initial request returns exactly one receiver; a subsequent pending poll may keep it or supply one replacement.

| Operation | Required contract |
|---|---|
| `select_next` | Fuse `ToolInput.next()` with `ToolCallEventStream.cancelled_by_user()` and preserve unbiased selection when both are ready. Return exactly the selected partial/full/invalid-JSON/input-error/cancelled payload. Do not consume an unselected input. The pending receiver owns both futures. |
| `new_session` | Implement sibling `EditSession::new(path, Edit, "edit_file", context, events, cx)`, including authorization, project/global-skill resolution, buffers and pipeline setup. Return one owned session or a source failure; construction may remain pending. The native session owns its sibling context and finalization guard. |
| `process_edit` | Synchronously process the exact optional partial-edit slice. Absent edits are `None`; present zero-length edits are `Some([])`. Existing sessions receive every successfully decoded partial payload. |
| `finalize_edit` | Await the sibling finalizer with the owned, ordered full edit list. Return ready success, source failure or one owned pending receiver. |
| `run_session` | Consume the completed/failed session result through the sibling save/diff/output pipeline. Return `output_ok` and its corresponding owned success/error output. Success requires its path and one Arc old-text owner. |
| `title_from_path` | Implement the synchronous sibling project-short-path lookup and native-path/default fallback. |
| `replay_output` | Implement sibling synchronous replay: finalized diff publication for success and the source-defined no-op for an error output. |
| `log_error` | Emit the supplied source error log without changing the tool result. |
| `rust_debug_string` | Return exact Rust String Debug escaping. Local helpers supply compact and alternate pretty derived structure formatting. |
| `rust_debug_path` | Return exact native PathBuf/OsStr Debug, including non-UTF-8 paths. This is distinct from string Debug. |

Missing callbacks return explicit integration errors. Source operation failures use `Reply.state == .failed` and the source error string; selection input errors use the `input_error` payload. An integration error (`!Reply`) identifies a missing/invalid adapter; its caller must abandon/drop the task. It cannot be converted into successful edits. Permissions, buffers, disk writes, fuzzy matching, diffs and GPUI remain genuine sibling/native boundaries.

## Preserved streaming decisions

Two consecutive successfully decoded partial payloads with the same present path are required before session creation. Malformed partial payloads are ignored without resetting the preceding path. A decoded absent/null path resets it. Changing a valid path requires another matching observation. Edits received before session creation are not submitted to a session.

After creation, the same session processes all valid partial payloads, including absent edits, and the final input. Later partial paths and the final path do not replace it. Failed construction returns no session. Process, finalize, input, invalid-JSON and cancellation failures retain the current session for the sibling final save/report step.

Cancellation is selected only while awaiting input. Construction, finalization and save/diff awaits do not acquire additional cancellation checks. If partial construction completes after cancellation, its already selected partial payload is processed before the next selection sees cancellation. Full finalization continues when its input branch won. Ready awaits continue in the same foreground executor turn; only a genuinely pending operation yields.

## Derived inputs and paths

Clones own independent strings/arrays. Missing/null partial fields differ from present empty strings/arrays. Full edits accept arrays or one stringified array; partial edits also accept null and stringified null. The fallback decodes once. Required full fields, optional defaults, field types, ordered edits, unknown-field ignoring and Serde's struct-sequence form are preserved.

`partial_deserialize` models the source's `serde_json::from_value`, whose duplicate keys already collapsed to their last values. `input_deserialize_value` supplies the same conversion for full input. Direct `input_deserialize` and `partial_deserialize_direct` reject duplicate known root fields. Stringified edits reject duplicate known Edit/PartialEdit fields; ordinary arrays follow the sibling's intermediate-Value behavior. JSON text must be valid UTF-8. Parser diagnostic wording is V/json2-specific; source InvalidJson/input-error payload messages pass through unchanged.

`Input.path` stores owned native path encoding: Unix OsStr bytes or Windows WTF-8 for the corresponding adapter. JSON produces the valid UTF-8 subset. Full paths receive no local normalization, lossy conversion or trimming. Serialization rejects non-UTF-8 paths, matching Rust PathBuf Serialize. Native path Debug uses its separate exact leaf. Partial paths remain String equivalents.

`input_schema` provides the typed JsonSchema graph with the exact input description, both required fields, Edit reference, and pinned sibling Edit type/field descriptions. A downstream generator chooses draft/reference presentation. Every indexed production comment also survives independently in `source_comments.v` and the comment ledger.

## Build

```sh
export V_COMPILER=../v/v_ownership
mkdir -p build/tmp
export TMPDIR="$PWD/build/tmp"
bash scripts/test_edit_file_tool.sh
bash scripts/check_edit_file_tool_ownership.sh
bash scripts/sanitize_ranks_82_84_86.sh editfiletool
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel \
  -path "$PWD|@vlib|@vmodules" -no-skip-unused -shared \
  -o build/edit_file_tool/libeditfiletool.so editfiletool
```

`examples/editfiletool` exercises metadata and owned JSON input without native services. Plain `-shared` may prune unused bodies; the full gate includes `-no-skip-unused`. The validation/freeze records identify native symbols, exact source and binary hashes, behavior evidence and ownership diagnostics.
