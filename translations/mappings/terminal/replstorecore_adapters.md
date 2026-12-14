# REPL store translation and native boundaries

The port covers all 26 production functions in
`crates/repl/src/repl_store.rs` at
`1ee5d079e0c70319134f3579db345be210b808bb`, rank 775. All five source
comments are retained beside the translated logic. The source license is
GPL-3.0-or-later. The upstream test-only setter is excluded from the production
function count.

## Store behavior

Initialization retains the settings and application-quit subscriptions and
updates the command palette namespace. Repeating an unchanged enabled value
does nothing. Disabling hides the namespace; enabling shows it and notifies.

Per-worktree kernel iteration visits that worktree's entries before global
entries. SSH/other remote worktrees omit globals; WSL worktrees retain them.
Python discovery is deduplicated by worktree, removes its in-flight marker as
soon as kernel discovery resolves, then awaits the active toolchain before
updating the maps. An absent toolchain path leaves the previous path intact.
Discovery errors retain the source context string. Global refresh starts all
available discoveries, preserves local/WSL/remote ordering, wraps local and
server results in their source variants, ignores optional discovery failures,
and leaves the previous global list unchanged when local discovery fails.
The one-time initialization flag is set before detaching the refresh.

An explicit worktree selection wins even without a cursor language. Otherwise
the port prefers an installed kernel at the active toolchain path, then the
first installed Python environment matching the language, then the configured
case-insensitive legacy Jupyter name, then the first installed language match.
Marking ipykernel installed compares Python environments by name and path, as
the pinned sibling type does. The mutable installed flag is separate from
shared immutable metadata, so marking a stored copy does not mutate earlier
clones. Session shutdown replaces every state with Shutdown before killing
running resources, releases other resources without killing them, and clears
the session map.

## Ownership and execution

The store, filesystem, sessions, language objects, and complete opaque kernel
payloads use actual `sync.arc.Arc` ownership. Settings/quit callbacks and
refresh tasks retain actual `Weak[ReplStore]` owners. Refresh futures are
explicit, pollable owning state machines; pending, ready, error, released-owner,
and cancellation paths are represented. Job close/cancel methods are called
once by concrete destructors. The Python task reports a released store at its
final update; the global refresh deliberately ignores that update failure,
matching the source.

The public native `Host` supplies GPUI registration/global storage, command
palette updates, notifications, environment reads, sibling discovery futures,
settings, and scheduling. `MissingHost` and missing discovery objects expose
unavailable operations explicitly. This port does not launch a Jupyter process
or perform a real filesystem/network discovery during validation. `Language`
delegates native language-alias matching. `KernelPayload` retains the full
sibling specification object in addition to the name/path/language projection
used here; native launch metadata is not discarded.

GPUI entity updates are serialized on its application thread. The adapter's
small `unsafe { arc.get() }` mutations implement that existing native entity
update contract; hosts must serialize updates and avoid reentrant mutation
while a reader or visitor is active. Map-entry addresses are taken only after
membership checks and under the store borrow. Borrowing getters use explicit
apostrophe lifetimes, and iterator adapters use immediate borrowed visitors.
The port does not claim arbitrary concurrent mutation of a store is supported.

Concrete destructors drain owned collections and release nested Arcs. Owning
language parameters are unwrapped and explicitly deferred for release before
early-return selection branches; this covers a demonstrated cleanup omission
in the current unmodified compiler. Selection visitors retain their filter
strings across calls instead of consuming optional string fields on their
first mismatch.

## Verification

Seven behavior groups check enabled transitions/subscription cancellation,
pending and duplicate Python discovery, SSH/WSL filtering, discovery errors,
global result ordering and failure rules, every kernel-selection priority,
clone isolation when marking ipykernel, environment gating and one-time
initialization, shutdown/kill counts, expired stores and language/payload
owners, and late task completion. Imported ownership fixtures reject moved
kernel use and escaping a borrowed filesystem Arc; a positive control checks
explicit kernel cloning. The batch receipt contains full production, normal,
sanitizer, and exact diagnostic-line results.
