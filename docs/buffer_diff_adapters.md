# Buffer diff: production port and host contracts

The module ports rank 56, `crates/buffer_diff/src/buffer_diff.rs`, at Zed commit `1ee5d079e0c70319134f3579db345be210b808bb`. The production prefix is lines 1–2455. Its inventory contains 86 production function bodies, three `DiffOperations` trait declarations, and 11 excluded test or test-support helpers. The inline test module at lines 2456–4390 is outside the ranked production scope. All 105 prefix comments are retained verbatim in `bufferdiff/source_comments.v`, including documentary comments inside excluded helpers. The source map identifies all 23 production macros and the excluded assertion macro.

The crate license is GPL-3.0-or-later, verified from the pinned `crates/buffer_diff/Cargo.toml`. Every added V source carries the corresponding SPDX header. Exact source hashes, Git blobs, supplemental source evidence and scope boundaries are recorded in `buffer_diff_upstream.json` and `buffer_diff_source_inventory.json`.

## Executable local behavior

The V module implements hunk status and summary logic; inclusive range filtering; forward and reverse hunk materialization; pending-hunk overrides and suppression; secondary-hunk correlation; point/base mapping and patch composition; word-hunk sink processing; index-edit computation; pending-state merging and repaint ranges; changed-hunk comparison; snapshot replacement and event ordering; constructors, operations and accessors; and the source's base-text update continuation.

The sorted arrays replacing `SumTree` preserve its relevant cursor behavior: a left-biased seek stops at the first hunk whose end is at or after the target, preceding slices contain strict earlier ends, and overlapping or adjacent pending hunks are replaced by the newest incoming hunk. This changes query complexity from tree traversal to linear scans. `Hunks` materializes the source iterator into an owned array against immutable snapshots. Native text callbacks must be pure snapshot queries, as the Rust iterator assumes. Forward iteration rounds a partial non-EOF end to the next row, checks pending versions, and resolves secondary status. Reverse iteration intentionally retains raw points and reports `NoSecondaryHunk`.

The Point specialization of the pinned sibling `text::Patch` is implemented in `patch.v`; composition is not delegated. It preserves inclusive edit lookup, inversion, empty-edit rules, positional translation and merge behavior. Pinned `rope::Point` arithmetic and `clock::Global::changed_since` are also implemented locally.

Index results distinguish `None` from `Some([])` through `IndexEdits.present`. The former deletes the index file; the latter is an existing file with no edits. Staging preserves skip rules, inclusive touching overlaps, the stale-buffer clamp, and concatenation of touching edits into strictly disjoint ranges. Unstaging merged worktree ranges still uses the original acted-on HEAD range, exactly as the source does. Staged-hunk edits use a stable order for equal start offsets.

`EventQueue.events` receives source emissions in order. Consumers deliver these to GPUI: `BaseTextChanged` precedes `DiffChanged`, and every installed snapshot emits `DiffChanged`, even when its ranges are absent. Debug log text is recorded in `EventQueue.debug_messages` or `IndexResult.debug_messages`; a host may route it to its logger.

## Missing dependencies have typed boundaries

No default adapter fabricates a successful native operation.

| Boundary | Contract |
| --- | --- |
| `DiffAdapters.histogram_postprocess_lines` | Run the pinned imara-diff Histogram algorithm and `postprocess_lines` before returning ordered `LineChange` ranges. Canonicalization is mandatory: HEAD and index diffs must place ambiguous changes consistently. The missing implementation returns an error. |
| `DiffAdapters.word_diff_ranges` | Execute the sibling language-aware word tokenizer/diff and return byte ranges relative to each supplied hunk string. Preserve native language scope through `DiffOptions.language_scope` and its retained `scope_owners`. The source's max-line override is five; the pinned sibling max-word length default is 512. |
| `DiffAdapters.word_diff_enabled` | Resolve `LanguageSettings` for no file path and the supplied optional language name. A missing settings service is an error. The source's test-only fallback is excluded from the production port. |
| `TextApi` | Supply native CRDT anchor construction, resolution, total order, validity, edits since a version, range edit detection and anchored edit history. Native anchors preserve timestamp, offset, bias and buffer identity. A native snapshot sets `native=true` and supplies every required callback. |
| `NativeApi.create_buffer` | Create a local language buffer, set read-only capability, install the optional language registry, and invoke asynchronous language selection even when the language is absent. Constructors force the source's read-only/asynchronous configuration. |
| `NativeApi.read_buffer` | Return an immutable language/text snapshot with correct remote buffer identity, clock, text and retained native leases. |
| `NativeApi.secondary_snapshot` | Read the secondary diff entity. The returned snapshot must have no further secondary diff, matching the source's one-level invariant. |
| Native diff/snapshot tasks | `start_diff`, `poll_diff`, `set_line_ending`, `start_snapshot_with_edits`, `poll_edited_snapshot` and `fast_forward` bind the sibling language buffer operations. Native edit/speculative state is opaque, typed owning storage because this file never interprets that payload. |
| Native resources | `native_handle` takes a kind, native ID and release callback. Final strong release invokes the hook exactly once. Task-kind release must cancel unfinished native work and release its captured native resources. |
| Executor and GPUI delivery | The host schedules owned `UpdateTask` work on its background executor and delivers `EventQueue` emissions on the correct entity/app context. Work and completion APIs preserve pending state rather than reporting completion before execution. |

The explicit immutable-text adapter created by `local_text_snapshot` supports byte-column points and anchors within one immutable snapshot. It rejects cross-version history requests; it is not a substitute for native CRDT semantics. The supplied text and all byte positions must be valid UTF-8 boundaries. Native anchors must never be interpreted as current byte offsets: a real host installs the `TextApi` callbacks. Buffer IDs and local immutable snapshot IDs have separate fields.

## Ownership and asynchronous update protocol

`SharedText`, `SharedSnapshot` and `SharedOperations` use `sync.arc.Arc`. Clones retain the same immutable allocation. `NativeHandle`/`WeakHandle` preserve native entity and task lifetimes. Snapshot accessors return retained owned values rather than exposing an unchecked nested Arc reference. This is an API lowering of Rust's borrowed accessors; it preserves validity if the parent is dropped and can allocate additional immutable copies.

`BufferDiff`, `Hunks`, `InternalHunks`, `IndexEdits`, `PendingHunks`, result groups and task groups are owned aggregates. Optional owning state uses private zero-or-one storage; public snapshot secondary storage is checked for cardinality before reading. Primitive anchors, points and ranges are explicit Copy values. Receiver operations are ordinary functions, so imported-module method cleanup limitations do not affect these production bodies.

`diff_update_diff` normalizes CRLF and lone CR, checks text and base-buffer identity, resolves settings, and captures its inputs in `UpdateTask`. It reuses hunks only when the source's existence and version conditions match. `run_update_task` is the body of the source's owned background closure.

`diff_set_base_text` creates an owned continuation with a weak target. Polling proceeds through these source operations:

1. Start the native base-buffer diff and await a ready `DiffPoll`.
2. Verify its base version against the live native buffer.
3. Set the source line ending, assert the version still matches, and start `snapshot_with_edits`.
4. Await the speculative `EditedSnapshot` and create the local background diff work.
5. Await explicit background completion, then verify the live native version again.
6. Fast-forward the native base buffer and install the computed diff snapshot.

A pending poll carries no payload. A ready native poll carries exactly one payload. Violating this contract asserts rather than silently ignoring extra owners. Missing services and host errors produce a failed task with diagnostic text; they do not install a snapshot. Both concurrent-version failures discard the work and preserve the diff, recording the source warning/debug-panic text. `debug_assertions=true` also invokes the debug panic; the normal production setting records the failed concurrent update. Dropping the continuation releases its native request leases and captured owners. Losing the weak target cancels the continuation. Replacing a stored task therefore cancels the old task. Host executors must stop or discard externally taken background work when its parent task is cancelled; completion is accepted only by a pending continuation with no duplicate response.

`take_base_task_work` transfers background work to an executor; `complete_base_task_work` returns its result. `run_base_task_background` offers a synchronous execution boundary for hosts/tests without an executor. It does not run automatically during polling. Callers must maintain the source's no-overlapping-calls rule for one diff entity; both source version checks remain in place to reject violations that reach completion.

The default `DiffOperations.stage`/`unstage` bodies remain no-ops, as in Rust. Restore-only operations report staging=false, unstaging=false and restore=true. Custom operations own a native payload and provide typed dispatch functions consuming the request captures.

## Validation commands

Use the recorded unmodified ownership compiler, not a compiler inferred from the surrounding Git directory:

```sh
export V_COMPILER=../v/v_ownership
export TMPDIR="$PWD/build/tmp"
mkdir -p "$TMPDIR"
python3 scripts/record_buffer_diff_translation.py ../upstream/crates/buffer_diff/src/buffer_diff.rs
bash scripts/test_bufferdiff.sh
python3 scripts/check_bufferdiff_ownership.py
bash scripts/sanitize_ranks_56_58_60.sh bufferdiff
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel -no-skip-unused \
  -shared -path "$PWD|@vlib|@vmodules" -o build/libbufferdiff.so bufferdiff
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel \
  -path "$PWD|@vlib|@vmodules" -o build/bufferdiff_example examples/bufferdiff
./build/bufferdiff_example
```

The 14 focused test functions cover the local algorithms and native continuation boundaries; they are not a port of the excluded upstream test module. Full native compilation retains every production declaration with `-no-skip-unused`, and mapped symbols are checked separately. AddressSanitizer runs with GC disabled and leak detection disabled because V's standard-library allocation policy remains outside this module. Invalid reads/writes/frees and V's guarded double-free messages fail the gate. Native lifetime assertions independently require exact final release. The ownership diagnostic gate requires the intended fixture filename and line for every rejection and includes a positive borrow/clone/release control.
