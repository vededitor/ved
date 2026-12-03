# V ownership for Project Panel, Sidebar and MultiBuffer

> Historical record: compiler versions, syntax, workarounds and results below
> describe the original validation. Current builds use the latest upstream V
> and apostrophe lifetimes; see the [compiler setup instructions](../README.md#compiler-bootstrap).

This follow-up corrects the ownership translation introduced by
`c57335a484a6c0fff319f8c949aab73ea2cfa1dc`. The source ranks identify
`project_panel.rs` (23), `sidebar.rs` (25), and `multi_buffer.rs` (27).

The initial translation enabled `-ownership` and marked canonical containers
`Owned`, but represented several shared resources and weak references through
copyable IDs and manual retain/release tables. Scope exit did not perform the
native lifetime cleanup. Sidebar also deep-copied thread rows that the Rust
source shares through `Arc<ThreadEntry>`.

## Mapping to V

The implementation follows the [V ownership documentation](https://github.com/vlang/v/blob/c23cc1e8421aef547fe555768709e7408c9e2eea/doc/ownership.md)
and keeps ownership checks enabled. The compiler remains pinned to
`7fc0a72b4dedc8855ccb539f41831ba0ecb49a76` with the two existing runtime/scheduling
patches and a recorded backport of the upstream borrow-scope fix described below.

| Rust ownership relationship | V translation |
| --- | --- |
| Shared immutable thread rows | `arc.Arc[ThreadEntry]`; clone the Arc to retain the same allocation, and borrow through `get()` or `ListEntry.thread()` |
| Shared Project Panel selection captures | An Arc-backed `SharedSelections` value; callbacks share the capture |
| Retained native entities and buffers | Owned handle values with `Drop`; shared lifetimes use `arc.Arc` |
| Weak view/entity captures | `arc.Weak` and checked upgrade, tied to the allocation rather than a reusable numeric ID |
| Scoped subscriptions and pending requests | Destructor-owned registrations; completion disarms cancellation, and scope exit releases remaining registrations |
| Borrowed panel state and buffer snapshots | `&^a` references tied to the owner's lifetime |
| Borrowed cursors, rows, chunks, bytes, indentation and metadata views | `[^a]` types whose reference fields use the same named lifetime |
| Independent snapshots | Explicit owned clones, which remain usable after the original owner is released |

An ID still identifies a host operation or native object. It is routing data;
the V owner determines when its native retain must be released.

V also infers ownership recursively for strings, arrays, maps and structs
containing them. Such data does not require an `Owned` marker or `.to_owned()`
on every assignment. Explicit markers, shared owners and lifetime annotations
here express the resource transfers and borrows that the old ID-based model
did not capture.

## Public API consequences

### Project Panel

V destroys the owning fields of `ProjectPanel` and `RenderFrame` at scope exit.
A frame keeps its retained shared panel lifetime alive; dropping the last
owner triggers cleanup. A
`Callback` uses `panel.downgrade()` for its weak capture. Manually constructing
a callback with an integer `weak_panel` is no longer valid.

`panel.read_state()` borrows state. `panel.state_snapshot()` remains the API
for an independent owned copy. A reference returned by `read_state()` cannot
escape the scope that owns the panel.

The host supplies `NativeHost.lifecycle` for synchronous native retain,
release, subscription and cancellation effects. Final-owner destruction calls
that owned callback even if the original `PanelContext` is gone. The context's
cleanup mailbox only reconciles foreground bookkeeping and the effect audit;
native destruction does not depend on a later mailbox drain. As with Sidebar,
lifecycle effects recorded in the audit must not be dispatched twice.

### Sidebar

`ListEntry.thread_row` is `arc.Arc[ThreadEntry]`. Call `entry.thread()` for an
immutable borrow, clone `entry.thread_row` to retain the shared row, or clone
the borrowed payload when constructing a separately mutable row. Rebuilding
creates an owned mutable row before publishing it in an Arc.

`Sidebar` uses V's recursive aggregate destruction. Its native entity,
subscription, request and frame leases implement `Drop` and perform cleanup
when removed or when the owner leaves scope. An open workspace's native lease
belongs to the row, so retaining a row also retains its workspace independently
of the Sidebar. Explicit `release()` and `shutdown()` retain their distinct
view-release and runtime-shutdown behavior. A completed request disarms its
cancellation lease.

The `Sidebar` value also owns the continuation runtime. Retain it while pumping
detached tasks after `release()`. Dropping that runtime or calling `shutdown()`
abandons the remaining requests and releases their captures.

The host supplies `NativeAdapters.lifecycle` for synchronous native lifecycle
operations. The matching entries in `effects` are an audit of lifecycle work
already delivered; a host must not execute those lifecycle entries a second
time. Other effects keep their existing dispatch contract.

### MultiBuffer

`StrongHandle` owns an Arc allocation. Passing it to `Runtime.release()`
consumes it; releasing or using the same handle again is a compile-time
use-after-move error. Call `handle.clone()` when another owner is needed.
`WeakHandle` owns a weak Arc reference and can only upgrade while a strong
owner remains. Runtime observer registries hold weak references.

`MultiBuffer`, buffer/diff states, and `AnchorWait` own their resources through
V's recursive aggregate destruction and nested `Drop` implementations.
Dropping a buffer releases its handles; dropping a pending wait cancels its
native requests through the host cancellation adapter. Explicit release and
cancel remain available for eager teardown.

The runtime's `native_retain`, `native_release`, and `cancel_native_wait`
callbacks connect these destructors to native host resources. A shared native
allocation receives one retain and one final release; cloning its V handle
does not allocate a second native retain. The callbacks must own any captured
state they need after the original Runtime scope has ended.

The owner methods `point_to_buffer_offset`, `point_to_buffer_point`, and
`text_anchor_for_position` return `OwnedBufferPosition`, `OwnedBufferPoint`,
and `OwnedBufferAnchor`. Each result retains a `StrongHandle`, matching the
Rust methods that return an `Entity<Buffer>` with coordinates. Snapshot-only
coordinate queries remain plain IDs and positions; they do not keep a native
buffer alive.

### Scoped reads and temporary upgrades

Read-only scans of owning rows and handle maps use borrows. They must not
silently acquire another owner for each loop iteration. Liveness checks that
upgrade a weak reference keep the temporary strong handle in a named scope
and release it with `defer`. This avoids a cleanup omission in the pinned
compiler for a temporary optional owner used only in a Boolean comparison.
These paths still use real `Arc` reference counts and checked V moves.

## Reproduction

Use the pinned compiler and its three recorded patches as described in the
[build instructions](../README.md#compiler-bootstrap):

```sh
export V_COMPILER=/absolute/path/to/v_ownership_serial
./scripts/test_projectpanel.sh
./scripts/test_sidebar.sh
./scripts/test_multibuffer.sh
python3 scripts/check_ownership.py
python3 scripts/check_translation.py
./scripts/test_ownership_asan.sh
```

The sanitizer runner uses `-gc none`, GCC by default, and AddressSanitizer for
invalid-access and double-free checks. LeakSanitizer is disabled because the
standard library deliberately retains GC-managed values in `-gc none` builds;
the dedicated lifecycle regressions independently count native retains,
releases and cancellations. This validation does not claim a leak-free whole
application.

The rejection fixtures live under `tests/ownership` with a `.v.txt` suffix so
they cannot become production source files. The checker requires a nonzero
compiler exit and the expected ownership diagnostic against the fixture's
own filename. An unrelated compilation error does not count as a pass.

### Required compiler borrow-scope fix

An independent probe showed that the original compiler pin accepted a function
returning `owner.get()` from a local `arc.Arc`. The returned reference points
into storage destroyed with that owner. This is the exact bug fixed upstream
by [V commit c23cc1e84](https://github.com/vlang/v/commit/c23cc1e8421aef547fe555768709e7408c9e2eea).

`scripts/toolchain/v-drop-receiver-borrows.patch` backports that commit's checker
change and regression tests without weakening or disabling any checks. It ties
a reference returned through a type with a destructor to the caller's owner
scope. The direct Arc escape fixture verifies the compiler fix independently
of the translated modules. Applying the patch requires rebuilding the ownership
compiler; changing the source checkout alone does not update an existing binary.

## Completed validation

| Module | Native regressions | AddressSanitizer with `-gc none` | Native shared library |
| --- | ---: | ---: | --- |
| Project Panel | 24 passed | 24 passed | Built |
| Sidebar | 25 passed | 25 passed | Built |
| MultiBuffer | 53 passed | 53 passed | Built |
| Total | **102 passed** | **102 passed** | **All three built** |

The 102 cases include the original 80 regressions and 22 additional ownership
regressions. They verify final-owner native release, retained rows and workspace
handles, weak-reference expiry and ID reuse, cleanup after context destruction,
shared selection storage, cancellation ordering, completed/cancelled waits,
partial-construction failures, retained coordinate results and optional archive
captures.

Seven deliberately invalid programs are rejected for the expected ownership
diagnostic: a moved Project Panel frame, a consumed MultiBuffer handle, escaped
panel state, an escaped Sidebar row, an escaped MultiBuffer snapshot, an escaped
lifetime-bound cursor, and a direct `Arc.get()` escape. The last fixture also
verifies that the required compiler patch is actually present.

Source audits pass for all 29 translated sources. The three target inventories
still cover **815 production function bodies, eight interface declarations and
all 696 source comments**. The MultiBuffer declaration scanner and recorded
locations now understand named lifetime parameters.

The full application containing 28 modules / 29 translated sources builds with
ownership checking and its example exits 0. The successful isolated build took
150.367 seconds and recorded peak child-process RSS of 6,526,412 KiB. An earlier
combined attempt terminated with exit 137 without a compiler diagnostic; its
cause was not independently established. Retrying with no concurrent compiler
jobs succeeded. Both attempts are recorded rather than treating the terminated
attempt as a success.

Sanitizer validation also found and fixed two owning-alias errors in the prior
translation: a folded-directory display string whose inner-scope cleanup freed
its backing path, and Sidebar self-spread replacements that reused maps from
the destroyed window/workspace value. The corrected code borrows calculation
inputs and explicitly clones independently owned replacements.

The [machine-readable validation record](ranks_23_25_27_ownership_validation.json)
contains compiler and patch hashes, module source hashes, command arrays,
sanitizer scope, rejection fixtures, audit log hashes, library results, combined
attempts and application output. The previous
[batch validation record](ranks_23_25_27_validation.md) remains the historical
record of the original translation.
