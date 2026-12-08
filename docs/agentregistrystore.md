# Agent registry store

Translation of `crates/project/src/agent_registry_store.rs`, rank **617** in
`top800.txt`, from Zed revision
`1ee5d079e0c70319134f3579db345be210b808bb` (blob
`20647be10a295b30a034c5a183bb891e3b8234bf`). The function map covers all **32
production functions** and all **21 original comment tokens** in source lines
1–677. Both test-support methods and the source platform-key test are also
translated. The final inline Rust test module is represented by V behavior tests.

## Behavior

`parse_registry` strictly decodes the registry schema, retaining required fields,
optional metadata, optional binary/NPX distributions and default arrays/maps.
Building the registry writes the original bytes when refreshing, creates the
appropriate cache directories, resolves icons, and preserves source agent order.
It selects a supported binary over NPX; otherwise NPX is the fallback. An
unsupported binary-only entry remains visible. Empty/absent distributions are
skipped.

Registry and icon HTTP operations reject client statuses (400–499), exactly as
the source does. A 5xx registry response still reaches JSON decoding; a 5xx icon
response still reaches the filesystem write. The shared deadline covers both
the request and the entire response body, with 30 seconds for registry fetches
and 10 seconds for icons. Errors retain request/read/parse context. Cached icons
are reused; failed downloads log a warning without failing the registry. Literal
`./` prefixes are repeatedly removed from relative icon URLs.

The foreground store tracks pending refreshes, fetching/error state, notification
count and the refresh start time. Duplicate refreshes and disabled-AI requests do
not start work. Failed refreshes retain the previous agent list. The one-hour
throttle starts when the fetch starts, including failed fetches. Detached cache
loads remain independent of pending network refreshes. `init_global` schedules
both cached loading and an initial refresh when the newly created store is empty,
matching the executable Rust condition.

## Ownership and scheduling

`Fs` and `HttpClient` are held in `sync.arc.Arc` values. Jobs take shared owner
clones, and the final owner releases `NativeResource` through its `Drop` method.
Applications supply a release callback for nonzero native identities. Registry
entries, arrays, maps and jobs are owned values; constructors, `set_agents`,
`run_job` and `run_icon_job` consume them. Metadata accessors, agent lookup,
`agents()` return references with explicit lifetimes tied
to their backing owner. Optional borrowed metadata uses a zero-or-one owned
`OptionalText` slot so the returned reference addresses stable storage. State changes require `mut` receivers.

The missing GPUI `cx.spawn` boundary is expressed as an owned `RegistryJob`.
The application takes jobs from `RegistryApp`, runs them on its background
executor, then calls `complete` on the foreground owner. Generation and serial
checks prevent applying callbacks to a different store or obsolete request. Jobs
and completions hold weak entity handles: if an old entity is retained across a
global replacement, its own completion still updates it; if its last owner was
dropped, the completion is ignored. Clear/drop
of queued work releases its captured shared owners. A native executor must
cancel any already-running native operation when its task is cancelled.

Icon resolution creates the entire batch of `IconJob` values before invoking
`Host.join_icon_jobs`, the missing futures/executor boundary. A native adapter
must schedule these independently and return each job's `run_icon_job` result.
Indexed completions preserve the original order even when tasks complete out of
order. The behavior fixture deliberately completes them in reverse order.
Cloning an entry into a scheduled icon job gives it independent owned storage;
the Rust future instead keeps the input slice borrowed until `join_all` finishes.

`RegistryEntity` owns the complete mutable store inside an Arc allocation.
`RegistryApp` holds one global Arc owner; returned entity clones retain the same
state and service owners after global replacement or clearing. A mutex guard
encapsulates interior mutation and releases the lock on every exit. Its narrow
unsafe borrow is private, and no data reference escapes that guard. Public
entity reads and `current_store()` return independent owned snapshots.
Foreground adapters must not re-enter the same entity while completing a locked
update. The retained-handle test verifies old data and final-owner destruction. `SharedString` fields use independently owned V strings;
their cloned values have the same text but do not reuse Rust's string allocation.

## External adapters

`Host` contains explicit filesystem, deadline-aware HTTP header/body reads,
executor batch join, path-provider, platform, libc-probe, monotonic-clock and log
operations. `MissingHost` reports the missing service for every unattached
operation; its missing monotonic clock panics rather than inventing timestamps.
It does not fabricate successful disk/network work. Native adapters must enforce
absolute deadlines while blocked, consume/release response resources, and call
the local worker functions for queued jobs. The test host is an in-memory fixture
and does not represent completed native service integration.

## Verification

The focused validation command is:

```sh
V_COMPILER="$PWD/build/toolchain/v/v" \
  python3 scripts/validate_after600_batch2.py build/upstream \
  --module agentregistrystore
```

It checks every production declaration using the latest unmodified V compiler
with `-ownership -gc none -no-skip-unused`, runs behavior tests, and compiles
positive and expected-rejection ownership fixtures against the public API.
Fixtures cover moving services into a store, moving the agents array into a
store, and rejecting a reference that outlives its local store. Destructor
counter tests check shared service release and complete entity-state retention
across global replacement. The Rust debug-string formatter reuses the existing
Rust 1.100 / Unicode 18 escape table, retaining Rust control-character, combining
character and invisible-character escapes rather than JSON diagnostic escaping.

Validation results and the compiler revision are recorded by the batch receipt;
this document does not claim a native GPUI/HTTP/filesystem integration test.

The current V compiler permits aggregate field borrows to escape by heap promotion; the standalone store rejection fixture therefore checks ownership transfer into Arc, rather than asserting that promotion is forbidden. The Arc-backed entity borrow-escape fixture does reject at the expected line.
