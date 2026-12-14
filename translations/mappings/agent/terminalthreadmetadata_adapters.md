# Terminal thread metadata adapters

Source: `crates/agent_ui/src/terminal_thread_metadata_store.rs` at
`1ee5d079e0c70319134f3579db345be210b808bb`, rank 461.

Every production function and SQL migration/statement is translated. Test-only
database-name globals and test initialization are excluded by the source
inventory. The SQL bindings preserve all eleven columns, optional nulls,
upsert updates, descending creation-time ordering, delta clones and contextual
remote-codec failures.

## Existing sibling types

The implementation reuses `threadmetadatastore` path lists, worktree-path and
delta-clone codecs, remote identity rules, timestamps, SQL values/plans/replies,
native leases and atomically shared task completion. `TerminalId` projects the
same Copy UUID storage used by the sibling's `ThreadId`; its parser preserves
compact, hyphenated, braced and `urn:uuid:` forms. The separate agent-panel ID
adapter uses a string representation, so it is not used to represent Rust's
Copy UUID in this store.

Metadata and database operations are owned. Borrowed metadata/path/title access
uses explicit apostrophe lifetimes. The terminal table and path-index buckets
use owned arrays with value equality rather than native hash-table references,
so returned references borrow stable store storage for their lifetime; all
replacement, remote-filtering and index-maintenance rules are preserved.

## Native scheduling and SQL

`DatabaseTask` retains a native connection and an executable `SqlPlan`.
`DatabaseRuntime.execute` is the missing native SQL boundary. A native host must
execute statements and bindings in order, propagate prepare/bind/execute errors,
and return decoded `SqlRow` values.

`DatabaseTask.run` delegates the consumed task to an ordinary owning helper so
the pinned ownership compiler releases its native connection on success and
error. `reload` similarly delegates its consumed shared task: the store retains
the two intended clones and the original argument is released at helper exit.
This avoids the compiler's method cleanup qualification mismatch while keeping
the public API and task completion behavior unchanged.

The store retains the background operation-task lease and an unbounded owned
operation queue. `next_db_operation` drains and deduplicates the pending batch,
keeping the latest operation per terminal, and admits one SQL operation at a
time. `complete_db_operation` logs a failed result and releases the next serial
operation. Closing the channel preserves the in-memory change and reports the
send failure, as the source does.

`reload` produces a request and retains the shared task. The host passes the
completed SQL reply to `complete_reload`, which decodes all rows, updates the
loaded flag, clears/repopulates both indices, records errors and notifies. Old
overlapping reloads retain their independent completion state. Notifications
and errors are explicit outputs for the native GPUI/logging bridge.

Global registration uses the sibling's retained native entity handles and
preserves idempotent initialization. Native global lookup and task creation
remain host responsibilities; the port does not fabricate native entities.

## Behavior verification

Tests cover Unicode prefix boundaries and whitespace, custom-title normalization,
index replacement/removal, remote identity and excluded-terminal queries,
mutation notification suppression, last-operation deduplication, serial worker
admission, SQL bindings/round trips, malformed rows and reload success/failure.
Ownership fixtures cover a consumed metadata value and escaping title borrow,
with a positive borrowed-title/path and cloned-metadata control. Validation
results are recorded separately by the batch gate.

Native lifetime regressions check connection ownership during successful and
failed execution, overlapping reload retention, expired weak task handles and
exactly one release of each database, operation-task and reload-task resource.
