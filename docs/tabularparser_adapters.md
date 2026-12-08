# Tabular parser integration boundaries

Source: `crates/tabular_data_preview/src/parser.rs` at Zed revision
`1ee5d079e0c70319134f3579db345be210b808bb`, rank 421 in `top800.txt`.
All 11 production functions and all 31 production comments are mapped in
`tabularparser_translation.json`, including code after the Rust test module.

## Translated behavior

The module implements CSV, TSV, PSV, SSV and JSONL dispatch; case-insensitive
extensions; quoted fields, escaped quotes and multiline fields; UTF-8 byte
ranges; CR/LF/CRLF handling; empty-row omission; physical line numbers; and
padding of uneven headers/rows with virtual cells. JSONL preserves first-seen
column order, the last value of a duplicate key, raw number/string spelling,
exact source spans, and line-number context for malformed records. Compaction
removes whitespace only outside strings.

The raw JSON scanner uses an explicit container stack, matching the
`serde_json` 1.0.154 `RawValue` scanner used by the pinned Zed dependency. It
does not impose the recursive `Value` decoder's depth limit. Decoded top-level
keys must be valid Unicode; uninterpreted raw values retain escaped surrogates
and large numbers. See the pinned dependency's
[raw-value scanner](https://docs.rs/serde_json/1.0.154/src/serde_json/de.rs.html).

Background parsing keeps the original 200 ms cooldown from the previous parse
end, CSV fallback, loading/error/notification branches, and timing updates.
Replacing a task cancels its prior job. Completions validate the cancellation
flag, request identity and owning view identity. The single-buffer error keeps
the source's existing loading-state behavior. The clock is sampled around the
actual parse, and the table metric records a separate UI application time.

## Ownership and host boundaries

`BufferSnapshot`, editor handles and view handles use the upstream ownership
library's `sync.arc` owners. Snapshot text and file-extension access use named
lifetimes. Rust's free `editor_file_extension` function becomes an `App` receiver
method so the current V checker tracks the returned reference to its actual
owner; the equivalent free function with two reference parameters was accepted
in an invalid escape probe. The receiver API rejects that same escape.
Buffer-backed cells retain their source snapshot; their ranges stay
valid after the caller drops its snapshot handle. Editor clones retain one
shared native-release lease. Subscriptions and parsing tasks have `Drop`
implementations. `ParseJob.run` consumes a queued job once; its weak view handle
does not keep a discarded preview alive.

Delimited row storage explicitly clones a completed row before clearing its
mutable accumulator. This avoids an alias/release problem exposed by runtime
tests with the current ownership compiler, while preserving independent Rust
`Vec` row ownership.

Cell source reads borrow a guarded optional Arc directly; snapshot reads clone
the guarded backing owner explicitly. Successful weak upgrades are transferred
to owning helper parameters so the current compiler emits their cleanup.
Reference-count and weak-expiry regressions verify that repeated reads and
completed background jobs retain no extra snapshot or view owners. The consumed
job wraps a borrowed execution helper and explicitly releases its complete owner
on success and error. Its temporary snapshot is explicitly dropped once cells
have their own clones. ParsingTask's custom destructor releases its nested
Atomic after cancellation. Completion rejection drops the complete payload;
accepted completions release finished Weak/Atomic handles and transfer the table
or error into the view. Exact counts cover cancellation, debounce errors, invalid
clocks, stale completions, foreign views and expired views.

Editor and subscription release hooks are native function pointers or callbacks
whose captured environment is managed by the embedding host. That environment
must outlive every use of the hook. The lease destructor releases the native
resource; it does not claim ownership of an arbitrary captured V closure's
allocation. Hosts using captured callbacks can create them in an upstream
`builtin.closure.Lifetime` frame and dispose that lifetime after all leases have
been released. The default clock and release functions are noncapturing.

The following external components are typed, explicit integration adapters:

| Missing dependency | Adapter and integration responsibility |
| --- | --- |
| GPUI app and editor entities | `App`, `EditorRecord` and `Editor` supply an immutable snapshot of host state. Native editor release hooks are accepted by `new_native_editor`. |
| GPUI tasks, timers and UI executor | The host schedules the owned `ParseJob` after `delay_ns`, runs it off the UI thread, then moves its `ParseCompletion` into `PreviewPane.apply` on the UI thread. This standalone module does not create a native event loop. |
| Host monotonic clock | The default uses `time.sys_mono_now`; `ParseClock` supplies an injectable clock for another executor and deterministic tests. |
| Table widget and performance metrics | `TableState` retains parsed contents, loading state, notifications and timing values. The native table must perform its own filter/width/layout recomputation when receiving contents. |
| Workspace logging | `host_log_warning` and `host_log_debug` are typed no-op placeholders at the original warning/debug control-flow points. Connect these to the host logging sink. |

Behavior tests exercise parsing and error cases, retained source ownership,
deep raw JSON, surrogate handling, debounce and cancellation, view/editor
lifetime, and separately sampled parse/UI timestamps. Compile-fail fixtures
check snapshot and extension borrow escape and reuse of a consumed job; an
imported positive control checks valid borrowing, cloning and task completion.
