# Foreground journal: integration and ownership

`gpuijournal` translates rank 69, `crates/gpui/src/profiler/journal.rs`, at
`1ee5d079e0c70319134f3579db345be210b808bb`. The production prefix ends at line
1513. All 90 production bodies and three native declarations have explicit V
destinations. Five `cfg(test)` helpers and the trailing tests are excluded under
`top 200.txt`'s scope rule. All 281 prefix comments remain in the original ledger
and have adapted explanations beside V declarations; test-only notes are labelled.

## Foreground context

An App owns one `ThreadJournal` per foreground thread, created with
`new_thread_journal(new_native_host(id, api))`. Reuse it for every App on that
thread. Calling `install_foreground_journal(&context)` repeatedly returns the
same ring. This explicit App-owned context replaces Rust's two thread-local
roots, and it is released at App teardown. Recording on other threads or before
installation does nothing. Independent collectors may run on other threads.

Clone the runnable counter for schedulers, call `queued()` on scheduling, and
report foreground completion with `record_task_poll`. Decrement saturates at
zero. A turn begins before work takes its timestamp; `record_task_poll` ends
that turn. Other operations use paired begin/end calls or a `foreground_turn`
scope guard. The guard retains its own context Arc lease, keeping the writer
alive if the outer App handle moves first. An unmatched end returns in release
builds and asserts with `-d debug`, matching the source distinction.

## Ring, snapshots, and concurrency

`new_foreground_journal(capacity, pending_capacity)` returns a shared handle and
one unique publisher. The publisher has one logical producer. Each collector
starts at the number of entries already offered (including pending entries)
and drains only finalized entries. Overwrites and failed publications become
ordered, coalesced discontinuity records.

Real `sync.arc.Atomic[u64]` compare-and-swap operations implement the writer bit
and reader count. Sequential consistency is stronger than the source's
Acquire/Release ordering. Publishers never wait for a pinned slot: they use a
bounded pending FIFO and account for dropped logical positions. Payload locks
are acquired only after atomic admission. A writer is admitted only with zero
readers, so it cannot wait on an admitted reader's payload lock.

Rust's static-name timing payloads become owning V snapshots. File, action,
input, and view names are copied, preserving their values after overwrites
without assuming native strings live forever. This adds allocation/copy cost.
Default capacity budgets slots, shared lock wrappers and atomic headers within
4 MiB; copied name bytes and allocator bookkeeping are additional storage.

`IntervalSealer` owns pending work until explicit presentation, completed skip,
idle, or power-transition boundaries. Markers do not seal intervals; a deadline
only unblocks idle; losses remain attached to the next boundary. Occupancy
unions nested event spans and apportions folded polls by overlap. Event overflow
increments drops, while folded-poll overflow widens the last span and preserves
all counts and time.

## Native clocks and App services

Default native bindings implement Linux/Android monotonic and boottime clocks,
macOS absolute/continuous clocks and timebase conversion, and Windows unbiased
and total interrupt time. Unsupported systems have no suspend clock. V retains
read ordering, error checks, saturating subtraction, the 50 ms noise threshold,
macOS full-width integer scaling, and Windows saturation. Public timestamps use
unsigned monotonic nanoseconds, a 584-year range; overflowing native readings are
rejected. Sibling profiler timing types retain all source metadata used here.

`NativeApi` supports typed clock overrides. `has_suspend_override` explicitly
selects a supplied suspend clock. `NativeHost` retains the callback environment
through an Arc and calls `release(id)` once after its last owner drops. That
environment must remain valid until release.

| Contract | Required host behavior |
| --- | --- |
| `observe_sleep`, `observe_wake` | Register App subscriptions and return IDs; absent adapters return errors. |
| `PowerObserver.system_sleep()` | Deliver the foreground sleep callback; V records the suspended transition. |
| `PowerObserver.system_wake()` | Deliver wake; V records awake, requests an update, and returns an owned `WakeRefreshTask`. |
| `spawn_update` | Schedule actual App foreground work and return its identity. |
| `WakeRefreshTask.complete()` | Invoke for that scheduled update; V obtains the live window list, refreshes every window, and logs individual failures while continuing. |
| `windows`, `refresh_visibility`, `log_error` | Supply native window enumeration, refresh, and error reporting. |
| `release_subscription` | Unsubscribe when the App-owned observer drops. |

Retain the observer for the App's detached-subscription lifetime. If wake
registration fails, sleep registration is released. Pending updates are explicit
host completions and are never represented as completed work.

## Resource cleanup

Exported resource owners use `Owned`, explicit Drop, and real Arc sharing.
Read-only inputs borrow; mutations use `mut`; retained payloads clone. The
private slot guard borrows with a lifetime and releases via idempotent Drop.
An explicit defer also covers the pinned compiler's missing cleanup for that
guard when extracted from an Option. The turn guard owns a context lease because
a loan used only by Drop is not kept live by this compiler.

V shared fields do not receive nested ownership cleanup automatically. Explicit
Drop paths therefore release strings, arrays, maps, and native leases. The tiny
`shared_cleanup.h` helper releases only private wrappers after the last enclosing
Arc: the V payload is already destroyed, all readers/writers have finished,
the rwlock is unlocked, and `offsetof` finds its allocation without guessed
layout offsets. The helper destroys that lock and frees the wrapper once.
Narrow unsafe blocks perform resource teardown, not ownership-check suppression.
No journal algorithm is implemented in C. The helper depends on the pinned V
shared ABI and is covered by cleanup regression and sanitizer checks.

An initially unused handle in the journal constructor is explicitly dropped;
the compiler does not destroy a discarded multi-return field. No ownership
checker or compiler source was changed. Five negative fixtures require owner
moves and an active context borrow to fail at their annotated lines. The
positive fixture shares a ring, moves a drained batch, and verifies snapshots.
