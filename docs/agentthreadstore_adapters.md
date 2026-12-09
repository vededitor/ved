# Agent thread store boundaries

All 15 production functions and the three original comment lines from rank 934
are translated. The source's inline test module is excluded. The V store preserves
initially empty entries, shared reload completion, database-order preservation,
child-session filtering, successful-mutation reloads and nonfatal reload errors.

`Host` is the typed boundary to ThreadsDatabase, the GPUI foreground executor,
notification delivery and global entity registration. `MissingHost` explicitly
fails absent services. Metadata retains the complete sibling record: ID, optional parent, immutable title,
updated and optional creation timestamps including nanoseconds, and ordered folder
paths. Cloned snapshots preserve all these fields. Immutable title text becomes an
independent owned copy rather than a shared-string reference.

The database's `DbThread` wire payload remains opaque;
this source only forwards it. A host must preserve every sibling field in that
payload. The store does not fabricate database results or reorder its entries.

Entity clones use `sync.arc.Arc`. Save/delete jobs own their arguments and retain
only a weak store reference; a released entity makes their final update fail.
Reload jobs retain weak entity and completion references. Replacing the latest
reload cancels an unretained old job, while an explicitly cloned reload handle
keeps its job alive. The native scheduler calls each owned job's `run` method;
this executable continuation performs database operations and store mutation.
A mutex protects shared state, and returned entry lists clone their records.

`thread_from_session_id` returns an independently owned metadata snapshot after
unlocking, rather than exposing a reference into storage that another entity clone
can mutate. This is an explicit lifetime-safe API adaptation. It preserves lookup
results and prevents a reference from outliving or racing the shared store.

Focused tests exercise pending/completed reloads, ordering and child filtering,
mutation failures, global clones, reload cancellation, retained old completion and
full metadata round-trips with subsecond times and folder ordering.
Imported ownership controls verify cloned records and consumed payload rejection.
