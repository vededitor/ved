# Thread metadata store translation

Rank 54 translates `crates/agent_ui/src/thread_metadata_store.rs` at Zed commit
`1ee5d079e0c70319134f3579db345be210b808bb` into `threadmetadatastore`.
The production span is lines 1–1865: 78 production function bodies, 144 comments,
20 production macro invocations and 12 database schema migrations. Three test
helpers in that span and the inline test module at lines 1866–4476 are excluded.
The exact inventory, function map and comment ledger are adjacent JSON files.

## Executable behavior

The V module implements the metadata cache and all four indexes, title override
precedence, draft promotion, archive filtering and cancellation, path replacement
and reindexing, conversation observation, coalesced background database writes,
reload completion, three migrations, worktree labels, SQL binding and column
decoding. The SQL plans contain the original statements and their exact binding
order. Source comments are preserved verbatim in `source_comments.v`, including
documentation that differs from the executable source: the list query loads
drafts despite its comment claiming it only returns sessions.

The initial legacy migration waits for native thread-store reload before reading
entries. It excludes already persisted sessions, archives pathless entries, and
unarchives the newest five entries per project **within each migration batch**.
Remote migration waits for successful legacy migration, gives local workspaces
precedence over remote workspaces at the same path set, keeps the first remote
workspace for each set, and checks folder paths before main worktree paths. ID
backfill starts independently and re-saves every row. Marker writes occur only
after every required save succeeds. The source's eager `bool::then_some` call
schedules a store reload even when no rows changed; only the changed branch
awaits that reload after the marker write. The V continuation preserves this
otherwise easy-to-miss behavior.

The write worker drains the queue before deduplicating it, retaining the last
operation for each thread. Cross-thread order is unspecified in the source's
`HashMap::into_values`; this port uses reverse last-occurrence order. New work
arriving during an active batch remains for the next batch. A failed operation
is logged and later operations continue. Cache changes remain optimistic if
the native operation channel is closed or database execution fails.

## Native integration boundaries

These adapters replace functions from crates that are outside this source file.
They do not replace local production decisions with success stubs.

| Native dependency | V boundary | Host obligation |
| --- | --- | --- |
| `ThreadSafeConnection`, `Statement`, `db::static_connection!` | `NativeHandle`, `SqlPlan`, `SqlStatement`, `SqlValue`, `SqlReply`, `DbTask` | Own/open the selected native database domain, apply `schema_migrations()` in order, execute statements and bindings against one connection, and deliver the real result. |
| `gpui::Task`, shared reload task, background executor | `SharedTask`, `MigrationTask`, request/reply continuations | Schedule requested operations, retain supplied native task resources, report completion, and cancel native work when the last resource owner releases it. |
| `Entity`, `WeakEntity`, globals | `NativeHandle`, `WeakHandle`, `GlobalRegistry` | Associate the native store entity with one `ThreadMetadataStore` state. Call `new_store` inside the native entity construction callback and register its retained entity with `init_global`. Supply the native `has_global::<ThreadMetadataStore>()` result separately; the source checks that type but stores a different global-wrapper type. The registry is an entity registry, not a duplicate store. |
| Conversation observation and subscriptions | `observe_conversation`, `release_conversation`, `handle_conversation_event`, `Effect` | Register new-view/release callbacks, supply a subscription resource, and send immutable snapshots of the source view/thread/project state. |
| Native `ThreadStore`, `Fs`, workspace database, KVP store | `MigrationRequest` / `MigrationReply` | Await native initial reload; supply native entries and ordered recent workspaces; perform actual marker reads/writes. Missing or unfinished work stays pending. |
| Draft prompt persistence, notifications, events, logging | `take_effects`, `take_migration_effects` | Dispatch effects in order. Draft deletion is detached and logs errors, and archive events occur even if the metadata ID is absent. |
| `remote::RemoteConnectionOptions` serde | `SiblingAdapters.decode_remote`, `.encode_remote` | Preserve complete native option data and populate its typed identity fields. Default callbacks return explicit missing-adapter errors whenever remote data is present. |
| Native paths on non-POSIX platforms | `PathAdapters` | Supply native sanitization, component comparison/key, parent and basename functions, including Windows `dunce::simplified` semantics. |

`DbTask` begins pending. `db_task_plan()` returns an owned plan snapshot;
`resolve_db_task()` consumes a native reply. A pending reply cannot become a
successful empty result. Errors remain failures. `list_thread_metadata_from_connection`
retries the compatibility query only after a **prepare** failure; an execution
failure propagates without fallback. Two-statement archived-worktree deletion
must execute its statements in order on the same native write connection and
stop on the first failure. The Rust source does not add a transaction around
that closure, so the plan does not invent automatic rollback.

`worker_requests()` exposes at most one active database plan. Complete it with
`complete_worker_operation()`, then poll again. Reloads expose task-ID-keyed
plans through `reload_requests()` and complete through `complete_reload()`.
A retained older reload may finish after a newer one and replace the cache,
matching the source. Replacing the stored shared handle cancels the old task
only if no external observer still retains it. An entity disappearing makes
the foreground update a no-op.

Call `take_migration_requests()` to transfer newly issued requests to the host.
Reply with the same token and kind through `advance_migration()`. A detached
reload request is scheduled but does not need a reply. Changed migrations issue
both reload and marker-write requests: either completion may arrive first, but
the migration finishes only after the marker succeeds and the selected reload
finishes. `advance_migration_dependency()` connects a `MigrationSet`'s legacy
result to the remote migration; it never treats an unfinished dependency as
successful. Native handles in `dependencies` retain the relevant stores/filesystem
through the task's owning lifetime.

## Data representations

`ThreadId` is a fixed 16-byte Copy UUID and binds as a BLOB. `Timestamp` keeps UTC
seconds and nanoseconds as Copy values; parsing uses V's RFC3339 parser and
serialization uses Chrono's normal UTC textual shape, including fractional
precision and `+00:00`. Native exotic calendar cases outside the V time parser's
supported range are not exercised by this translation's tests.

Rust `Arc<str>`/`SharedString` become `SharedText` backed by `sync.arc.Arc`.
`OptionalText` uses private zero-or-one owning storage: absence and present-empty
remain distinct. `OptionalRemote` does the same for remote option snapshots.
`AgentSessionInfo.work_dirs` always has one path-list value, matching `Some`,
even when that path list is empty. Its omitted `meta` is always `None` upstream.

The POSIX `PathList` implementation retains original path spellings for display
and serialization but compares components for ordering, equality, membership
and index keys. It ignores display order for equality, preserves duplicate
paths, stores the full 64-bit `usize` display order, and restores lexical order
when serialized order data is invalid. The source's unusual serialization
rule for a leading empty path is retained. Worktree path equality compares
ordered main/folder pairs. Delta clones and archived branch maps compare path
keys by the selected native component rules; a later equivalent key replaces
the value while retaining the original stored key. Delta maps serialize in
native path order. POSIX behavior is exercised here; another platform supplies
`PathAdapters` through `path_list_with_adapters` and `SiblingAdapters`.

## Ownership lowering and compiler constraints

All builds require `-ownership -enable-globals -nocache -no-parallel` using the
unchanged compiler recorded in `ranks_44_46_48_toolchain.json` (commit
`bcc7f9b287e07a8f2dbaaeed4b01c659445840a4`). General APIs are ordinary functions
with direct borrowed/mutable receivers. This avoids the pinned compiler's
module-method cleanup/returned-owner metadata defect. Only required `IClone`
and `Drop` methods remain. No `unsafe`, no ownership suppression and no compiler
patches are used.

Collections and input values that Rust consumes remain owning V values. The
compiler infers borrowing for some read-only-looking aggregate parameters, so
`archive` and `dedup_db_operations` explicitly destroy the consumed input after
acquiring the owners that must survive. Maps use membership checks plus explicit
indexed clones; owning map option guards are avoided. Optional ownership is
acquired before extracting payloads. Snapshot outputs are owned copies rather
than untracked pointers into a container that may be mutated.

`NativeHandle` owns an `Arc<NativeResource>`; the resource's final drop invokes
the host's release callback exactly once. `WeakHandle` cannot keep it alive.
Borrowed APIs use a direct `&SharedText`/`&NativeHandle`; raw nested Arc views are
not exposed. For ignored owning return values, bind and consume the value:
`schedule_reload()` implements Rust's immediate `let _ = reload(...)` drop.
The pinned compiler can omit destruction of unnamed owning temporaries or some
inferred borrowed collection snapshots; the port uses explicit consuming
boundaries where final ownership matters. Resource-count tests verify clone,
archive cancellation, subscription release, reload replacement and final drop.

## Validation

From the repository root, set `V_COMPILER` to the pinned `v_ownership` executable:

```sh
bash scripts/test_threadmetadatastore.sh
python3 scripts/check_threadmetadatastore_ownership.py
bash scripts/sanitize_ranks_50_52_54.sh threadmetadatastore
```

The behavior runner includes 14 focused V functions and real in-memory SQLite
execution of all 12 historical schema migrations and all 13 query statements.
The ownership gate runs a valid borrow/clone/native-lifetime program, then
requires four invalid programs to fail at their exact intended file and line:
metadata reuse after save, operation-vector reuse after coalescing, task reuse
after transfer, and moving a shared string while its direct borrow is live.
The sanitizer runner uses GCC AddressSanitizer with GC disabled and rejects
both sanitizer failures and V's guarded duplicate-string-free diagnostic.
Leak detection for general standard-library allocations is disabled by the
shared runner; exact native final-release assertions remain enabled.

The standalone example exercises production UUID, title, path and SQL-binding
conversion and reports a pending database task. It intentionally does not claim
that a native Zed GUI or database connection has been opened.
