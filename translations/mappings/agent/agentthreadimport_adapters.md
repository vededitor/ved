# Agent thread-import translation

`agentthreadimport` translates rank 269, `crates/agent_ui/src/thread_import.rs`,
at Zed revision `1ee5d079e0c70319134f3579db345be210b808bb`. Its map covers all
32 production functions and both production comment tokens in lines 1–986.
The inline Rust test module is excluded. Both logic comments remain beside
the translated workspace selection and in the supplemental comment corpus.

## Local behavior

The V code implements both onboarding flags, channel discovery, modal creation
and sorting, selection and checkbox rules, connection-store selection, session
fetching, pagination, status precedence, session counting, thread conversion,
imports, toasts, and the complete modal render description and callbacks.

Connection requests for every selected store start before the per-agent job
waits for all results. Each polling round advances all unfinished requests.
Only after that first join completes does the job begin the supported session
lists. Those lists also progress concurrently, and their outcomes are combined
in their original order after all finish. One successful list makes the agent
ready even when other attempts fail. Otherwise, supported failures take
precedence over unsupported attempts, and connection errors apply only when
neither kind of session-list attempt exists.

Pagination preserves an absent cursor separately from an empty cursor. It
ends when the response has no next cursor or repeats the immediately preceding
cursor, matching the source. It does not introduce a broader cycle-detection
rule. The source's first-error selection and log messages are preserved.

Per-agent counts deduplicate sessions independently for each agent. Actual
import deduplicates globally across the selected agents and keeps the first
encountered session. In both algorithms, a session without working directories
still occupies its ID in the seen set before it is skipped. Imported ACP
threads receive new thread IDs, are archived, retain remote connection
information and supplied timestamps, and use the current UTC time only when
`updated_at` is absent.

Cross-channel import snapshots existing thread IDs before scheduling work.
It filters against that initial snapshot without adding newly encountered IDs
to the set. Thus duplicate foreign thread IDs remain in the submitted batch
and imported count, as in the Rust source. All existing metadata, including
draft session IDs, title overrides, timestamps and archived state, is retained.

## Required native boundaries

`Host` supplies imported GPUI, ACP, project, metadata-store, release-channel,
database, filesystem and Unicode primitives. It has no default implementation
that reports success. Connection and page futures likewise require concrete
native polling and cancellation implementations.

| Boundary | Contract |
| --- | --- |
| Native `Handle` | Own the complete foreign entity, connection, focus handle, session-list object, or remote options. The required release callback destroys that native owner exactly once when its final strong reference drops. |
| Agent catalog and registry | Return source IDs and display/icon values separately. The V constructor performs server-to-registry-to-ID fallback and case-insensitive sorting. `lowercase` uses Rust-equivalent Unicode lowercasing. |
| Workspace snapshots | Preserve native workspace iteration order and the imported `is_remote`/`is_local` predicates. The V code includes all remote workspaces and only the first eligible local workspace, even if that first local workspace has no agent panel. |
| Connection creation | `agent_server` projects the imported `Agent::from(...).server(...)`; `request_connection` performs the imported store operation and returns its owned wait future. The V code retains all local join and error-selection logic. |
| Session lists | A connection yields zero or one list handle. A request supplies its optional cursor, with all other native request fields at their source defaults. Each ready page supplies exactly one response. Session data and optional remote values must be independently owned. |
| Metadata and time | Return complete metadata snapshots. `new_thread_id`, UTC time, and `worktree_paths` implement their imported source operations. `save_all` consumes the submitted batch and follows the metadata store's persistence behavior. |
| Release channels | `all_channels` preserves `ReleaseChannel::ALL` order; display and development names use their native source spelling. The development and current channels are skipped in V. |
| Database reads | `database_path` uses the imported channel database-path rule. A discovery query executes exactly `SELECT 1 FROM sidebar_threads LIMIT 1`; an absent row is false. Native metadata reads preserve the full row representation and finish using their statements before releasing the connection. |
| UI | Realize `ModalView` and `AgentRowView` as GPUI elements, including tuple IDs, focus tracking, sizes, spacing, colors, disabled states, tooltips, animations, keyboard binding, footer precedence and actions. Dispatch callbacks through the supplied weak modal owner. |

`ChannelDiscovery.run` is the body of the returned background task and must be
run on the native background executor. `DeferredFetch`, `AgentFetchDelivery`,
and `CrossChannelImport` are concrete V task captures: the host owns them while
scheduled, polls or runs them on the source's appropriate executor, and drops
them on cancellation. `defer_fetch` runs after modal construction, never
synchronously inside the constructor. Pending native polls install a wake;
the host must not busy-poll. Notifications enqueue UI work rather than
synchronously reentering a locked modal.

## Ownership

Entity references use actual `sync.arc` strong and weak owners. Focus handles
clone their native owner; modal callbacks, workspace references, and detached
fetch delivery capture weak references. Session-list handles preserve the
shared ownership of the source's `Rc`; their native API remains restricted to
the GPUI application thread. Atomic reference counting does not grant an
adapter permission to call a thread-confined native object from another
thread.

The modal payload lives in an Arc-owned read/write lock. Guard-borrowed values
carry explicit apostrophe lifetimes. The small unsafe blocks only expose
interior mutation while a write guard owns the lock. Upgraded temporary owners
are released through scoped, idempotent drops. Every native owner must be
constructed with a release callback; there is no silent production no-op.

Strings and immutable metadata text use owned V values and explicit clones.
Opaque foreign representations remain reachable through owning native
handles. Any host method taking a reference borrows it only for that call;
the adapter must clone an owner before retaining data in native work.

## Validation

Run the batch gate with the latest unmodified compiler:

```sh
V_COMPILER="$PWD/build/toolchain/v/v" \
  python3 scripts/validate_top400_batch6.py --module agentthreadimport
```

The gate audits the exact source/comment map, compiles all production
declarations using `-ownership -gc none -no-skip-unused`, runs behavior tests,
and checks positive ownership behavior and intended move/lifetime rejection
fixtures. Its receipt records the actual compiler revision and each result.
These checks validate the local implementation and native contracts; a running
GPUI application, ACP server, and SQLite metadata store require the adapters
described above.

The focused batch-6 gate passed on unmodified V 0.5.2
`1bb7dc1e0159a18ec032dca0f11efe6f75504382`: all production declarations,
12 behavior groups, two expected ownership rejections and one positive fixture.
The cancellation test creates and releases exactly 12 native owners, including
the pending page future and its captured session metadata. AddressSanitizer also
passed with `detect_leaks=0:halt_on_error=1`; this checks invalid accesses and
frees while the explicit native counts check the captured resources' release.
