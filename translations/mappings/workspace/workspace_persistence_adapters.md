# Workspace persistence: native boundaries and translated behavior

The `workspacepersistence` module translates the production portion of
`crates/workspace/src/persistence.rs` at commit
`1ee5d079e0c70319134f3579db345be210b808bb`. It contains the database orchestration,
serialization, filtering, recursion, identity selection, continuations, batching,
and error decisions. The native boundaries supply SQLite, KVP, filesystem
metadata, the sibling repository-discovery result, and executor scheduling.

## Shared values and ownership

`WorkspaceId`, `SerializedItem`, and `Bounds` reuse the existing `workspace`
module by a one-way import. The richer persistence records remain local because
the earlier workspace projections omit optional identity paths, session window
IDs, active workspace IDs, remote fields, typed breakpoint values, toolchain
scope, optional pane flexes, and nanosecond timestamp precision. The local pane
record keeps the source's 64-bit pinned count while reusing its item DTO.

`NativeLease` represents an actual native owner. `clone()` must retain that
owner, and destroying a returned lease must release it. `NativeConnection` and
`NativeKeyValueStore` also clone their bridge values explicitly. A numeric task
or request ID never acts as an owner. Connection/store copies, queued write
captures, filesystem requests, and suspended filesystem tasks retain leases.
The source file has no weak-entity or weak-reference captures.

Strings, paths, SQL bindings, JSON values, pane trees, and result records are
owned V values. The module is checked with the pinned V compiler's `-ownership`
mode. Immutable shared Rust `Arc`/`Cow` payloads become owned `IClone` values;
scalar breakpoint state stays borrowed for synchronous binding and is owned
after column decoding.

## SQLite adapter

`new_connection` takes a `NativeConnection`. Its interface supplies:

- `clone()` and `lease()` for the real native lifetime.
- `prepare(query_text) !NativeStatement`, preserving preparation errors.
- `debug_log(message)` for the source's connection-local diagnostic callback.

A `NativeStatement` provides `execute(bindings) !` and
`select(bindings) ![]SqlRow`. Preparing a statement and executing it remain
separate because the source aborts on preparation errors but continues after
individual breakpoint or user-toolchain insertion errors. The adapter must
support the source's multi-statement SQL and SQLite numbered/unnumbered host
parameters. Bindings are one based; `SqlRow` column access is zero based.

`SqlValue` distinguishes null, integer, real, UTF-8 text, and native path/blob
bytes. `OptionalValue[T]` carries a nullable column or missing row inside a
fallible result, keeping SQL absence distinct from an adapter error. UUIDs use
16-byte blob columns. Native path bindings preserve encoded bytes; textual path
lists and trust/toolchain fields use the source's lossy string conversion.

The adapter must return actual query rows and actual errors. A missing
connection, missing owning lease, or absent expected column produces an explicit
error. The module does not synthesize empty query completions. APIs that log and
discard a database error in the source retain that policy and record diagnostics
in `WorkspaceDb.logs`.

`register_workspace_database` returns a `DatabaseRegistration` containing the
name, all 45 migrations in order, no dependency domains, and the migration
change callback. Native database initialization consumes this manifest and
applies its normal domain/transaction rules. The callback permits only the
source's historical `ssh_connections` migration correction.

## Write queue and task continuations

`WorkspaceDb.enqueue` captures an owned write job and returns a `TaskHandle`.
The native database executor calls `run_next_write`, which runs one complete V
closure in FIFO order using the retained connection. `task_result` returns no
value while the write is pending. Once executed, it returns the real result or
error. Dropping the handle does not remove an already queued write.

The save-workspace closure keeps its `update_worktrees` savepoint, remote
connection lookup/insert, pane cleanup, bookmark replacement, breakpoint and
toolchain insertion policies, same-location deletion, workspace upsert, ordered
navigation history, and recursive pane/item writes. It commits or rolls back
the real native savepoint. Empty workspaces coexist because the same-path
deletion is skipped for an empty serialized path list. Bounds and centered
layout are written through their own source query APIs.

`TrustSaveTask.advance` first awaits the clear operation and then enqueues one
batch at a time. Each batch has at most 6,400 rows, five parameters per row, and
32,000 total parameters. The next batch is never scheduled after a failed clear
or insert. Restricted-worktree writes use their own savepoint; the detached
write remains queued when its returned future would have been dropped.

`DeleteItemsTask` represents the foreground task returned by
`delete_unloaded_items`. Its first `advance` constructs the placeholders and
queues the DB closure; later advances await the actual result. Canceling before
that first poll queues nothing. Canceling after enqueue leaves the write owned
by the database, matching `ThreadSafeConnection.write`.

Always advance a task against the database queue and filesystem context that
created it. The bridge owns executor/thread dispatch; the task and write-job
bodies own every source-local branch and transformation.

## Filesystem and repository identity

`FsContext` takes a real native filesystem lease. Its requests distinguish
`metadata` from `repository_group_path`. The latter is the explicit boundary
for `project::git_store::discover_root_repository_group_path`; it must contain
the sibling's real optional result. `FsContext.complete` rejects unknown,
canceled, duplicate, and wrong-kind replies. A missing reply stays pending.

`PathCheckTask` checks paths sequentially, stops at the first absent path or
actual metadata error, and succeeds only when every path exists and at least
one is a directory. An empty list returns false without requesting metadata.

`IdentityTask` starts every repository discovery before awaiting the join and
keeps input order independently of reply order. All-missing discovery returns
no resolved identity; the outer local-identity flow then uses the saved hint or
original paths. Mixed discovery uses a same-length hint at each missing index,
otherwise the original root. Windows WSL paths bypass that discovery in the
outer local-identity flow.

`HistoryTask` contains the six source workflows: raw recent projects, deduped
recent projects, the last project, group deletion, garbage collection, and last
session restoration. It preserves remote filtering, scratch-workspace rules,
session protection, seven-day age comparison, WSL metadata avoidance during
GC, and stable restoration order from the saved window stack. Deletion tasks
are all queued before awaiting the join; individual delete errors are ignored
where the source ignores them.

The native project boundary supplies already-sanitized native paths, matching
the sibling `SanitizedPath` contract (identity on Unix; `dunce::simplified` on
Windows). The local `PathList` implementation keeps sorted component identity,
display order, newline/comma serialization, and malformed-order fallback.
Remote path style is an independent persisted field; local workspaces always
use this machine's style.

## Serialization compatibility

Window-bound JSON uses the source's externally tagged `Windowed`, `Maximized`,
and `Fullscreen` variants. SQLite uses `FullScreen`, and accepts the historical
`Fixed` spelling when reading. JSON coordinates round to signed 32-bit values;
SQLite pixel binding retains the source's saturating float-to-`u32`, then
wrapping `i32` conversion. Dock optional booleans default to false on SQL reads.

The multiworkspace codec preserves active workspace IDs, project-group state,
the `project_group_keys` alias, default-expanded groups, and optional sidebar
state. The restore selector falls back to the first workspace with paths when
the persisted active workspace cannot be found, then to the first entry.

SSH, WSL, and Docker options and their identity columns keep option presence,
including absent versus empty usernames and absent versus zero ports. Docker
remote environment JSON is validated, and source defaults such as disabling
binary upload after a DB restore are explicit. Toolchain JSON is parsed and
canonicalized; scope grouping keeps first-insertion order within each set.
UTC timestamps retain seconds and nanoseconds, including the `Utc::now`
fallback for malformed stored timestamps.

## Preserved upstream query anomalies

The pinned source's `breakpoints_for_file` selects only `breakpoint_location`
while asking to decode a five-column breakpoint. Its `clear_breakpoints`
statement references `file_path` and parameter `?2` although the function has
one argument and the table schema uses `path`. Their exact SQL is preserved;
real preparation/column/execution errors remain visible. This port does not
silently change persisted-schema behavior.

## Example

`example_summary()` runs actual production path serialization, recent-workspace
deduplication, window conversion, and migration-manifest logic. It does not
install a mock database/filesystem or manufacture a native completion.
