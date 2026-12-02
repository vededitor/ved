# Rank 29: editor inlay hints

This module translates the production portion of
**crates/editor/src/inlays/inlay_hints.rs** at Zed commit
**1ee5d079e0c70319134f3579db345be210b808bb**. Its production scope is lines
1–1723: 39 function bodies, 55 comment entries, five macro sites, 120 closure
sites and seven derives. The trailing inline test module is excluded according
to top50.txt; the new behavioral checks exercise the V implementation.

| V file | Responsibilities |
| --- | --- |
| types.v | Owned records, scalar anchors, versions, refresh reasons and continuation payloads |
| state.v | Settings, manual toggles, modifier overrides, per-buffer tracking and shared completion receivers |
| refresh.v | Refresh reasons, versioned chunk selection, debounce, query joining and executor continuations |
| cache.v | Invalidation, bias normalization, stable cross-server deduplication, insertion ordering and tracking restoration |
| acceptance.v | Selection targets, resolve-before-edit, version/read-only guards and acceptance after pending refreshes |
| hover.v | Hover resolution, label-part byte ranges, command and definition links, click activation |
| native.v | Explicit contracts for unported dependencies and resource-lifetime adapters |

Reproduce the source inventory, translation map, original comment ledger and
adapted comment placements with:

    python3 scripts/record_inlay_hints_translation.py /path/to/pinned/zed/crates/editor/src/inlays/inlay_hints.rs

## Ownership

Compile using V's **-ownership** mode. Module entry construction rejects builds
without ownership enabled. Owning strings, arrays, maps, hint records and
continuation payloads move; intentional independent copies use clone().
Scalar IDs, targets, ranges and opaque anchor identities implement Copy.
Read-only operations borrow their inputs; mutation requires mut.

Host owns a real sync.arc.Arc[HostCore]. Cloning a host retains the same
native context. Native task leases retain that host, so the context cannot be
released while a task still uses it. NativeApi.release releases the context
when its final owner is dropped.

TaskLease is unique. Its destructor releases its native lease, requesting
cancellation if the task has not completed. The callback must release **this
lease**, preserving any other native owners of a shared resolve future.
Task identities must be nonzero. They are not detached ownership-free handles.
Default operational adapters panic with the missing dependency's name;
they do not report fabricated successful work.

Refresh completions share real sync.arc.Atomic[int] storage. The states are
pending (0), success (1) and sender closed/cancelled (-1). Cloning a
Completion retains the same allocation. A unique RefreshSender writes
success only after applying fetched hints, or closes the receiver on drop.
The no-query path clears applicable chunk markers and closes the sender,
matching the Rust early return before finished_sender.send(()).

## Native dependency contracts

The NativeApi fields cover APIs implemented in other Rust modules:

- Snapshot/settings access, anchor resolution/bias/order/projection, glyph hit
  testing, visibility and selection-to-buffer projection supply GPUI/editor,
  text, language and multi-buffer snapshots.
- Supports/cached/resolve/query/poll/invalidation and chunk-selection calls
  supply the semantics provider and LSP store.
- Timer creation, readiness and task release supply native executor futures
  and cancellation.
- Splicing, transaction boundaries, buffer editing, code actions, hover
  rendering, links, window modifiers and notification supply sibling editor
  and GPUI operations.

Snapshots and returned hint data are independent owned records. A native
callback receives borrowed inputs for the duration of the call; if it retains
work, it must create its own owned copies or native reference-counted leases.
The adapter must not retain an untracked pointer to a borrowed V request.

Anchor identities are opaque and must preserve CRDT identity, excerpt
membership and native bias conversion. **compare_anchors** must implement the
actual text/multi-buffer anchor order, including tombstones. It must not
substitute visible byte-offset comparison. **visible_anchors** returns exactly
one result per input anchor, with valid=false for anchors outside visible
excerpts. A zero buffer ID passed to **anchor_at** denotes the multi-buffer
coordinate space used by adjusted selections.

Versions use per-replica monotonic counters. The adapter supplies the same
causal clock represented by Rust clock::Global; observed_all and
changed_since retain the source comparisons.

**transact_edits** performs the edit in one editor transaction. The translated
code invokes finalize_transaction immediately before and after it.
**apply_code_action** implements the source's detached operation with contextual
error logging and its explicit confirmation argument.

**splice_inlays** applies remove/insert lists to the native display map.
The V wrapper separately removes those IDs from added_hints tracking;
apply_fetched_hints restores the kinds of inserted/re-biased IDs only
after the splice. Insertion at equal positions must retain the source inlay
map's stable order.

## Scheduling and cancellation

Call **Editor.poll_tasks()** on the native editor foreground executor after
starting work and whenever a timer, query, resolve operation or hover task
wakes. Arrange a foreground poll when a request is queued even if there is no
debounce timer. The adapter/event loop owns the scheduling mechanism, while
every selected-file continuation branch stays in V.

Continuation records own captured payloads instead of retaining snapshot
borrows across an await. Polling preserves original join_all request order even
when native futures complete out of order. Pending acceptance waits for its
complete batch of shared receivers, checks for any newer refresh batch, and
rechecks the editor's edit count, selection anchors, line mode, visibility and
acceptance permissions. Clicked hints are recovered by right-biased position
and exact text only when exactly one visible hint matches.

Cache clearing, per-buffer removal, request replacement and editor destruction
release owned native task leases. The native event loop should retain a weak
editor reference for wake callbacks, as the Rust GPUI executor does, so the
scheduler cannot keep a closed editor alive. Callbacks are synchronous and
must not re-enter a mutably borrowed editor.

## Measured compiler limitations and API adaptations

The tested unmodified V compiler is recorded in the batch toolchain file and
inlay_hints_ownership_validation.json. Two concrete behaviors affected this
translation:

1. An optional borrowed reference forwarded out of an editor-owned array was
   accepted after the editor moved and when returned from local editor storage.
   The production hovered_inlay_hint_command() accessor therefore returns an
   independent owned immutable command snapshot. Scoped inspection still
   borrows the editor; consumers can safely retain the returned copy. Separate
   temporary-module probes reproduce the reference gap without exposing that
   unsafe API in production.
2. In a loop which pops an owning aggregate, another branch moving that
   aggregate back into a queue suppressed its automatic drop on the completed
   branch. The initial runtime probe observed zero native lease-release
   callbacks after two completed queries. Completed leases now receive an
   explicit idempotent drop(), terminal refresh work explicitly closes its
   sender and children, and scoped host clones use deferred destruction.
   Automatic destruction remains enabled and is exercised by cache
   cancellation. Idempotence prevents a double native release if a compiler
   version also emits automatic cleanup.

These adaptations preserve the source's external resource ownership without
disabling ownership checking or patching the compiler. The ownership checker
still rejects reusing moved editors, hosts, hints, returned command snapshots,
completion receivers and task leases at the intended source lines.

## Verification and remaining integration

    V_COMPILER=/path/to/v_ownership python3 scripts/check_inlay_hints_ownership.py

The script checks six intended compiler rejections, records the two reference
probes separately, and compiles/runs examples/inlay_hints with ownership
enabled. Runtime checks cover settings/manual-toggle behavior, modifier XOR,
mixed-bias normalization, stable cross-server deduplication, hidden kinds,
concurrent invalidation bookkeeping, out-of-order completion, successful
release, cancellation, debounce, the no-query path, acceptance after refresh,
intervening-edit cancellation, UTF-8 command ranges, matching click targets and
independently owned command snapshots.

The batch build compiles **every declaration** with -no-skip-unused -shared.
These checks validate selected-file behavior and resource contracts using
injected native test adapters. Connecting the typed contracts to a live Zed
editor, LSP store, CRDT model and GPUI executor remains integration work.
