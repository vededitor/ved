// SPDX-License-Identifier: Apache-2.0
module threadeddispatcher

// Exact source comment ledger; corresponding V logic comments appear beside the operations.
// Rust line 17
/// A multithreaded [`PlatformDispatcher`] for tests and benchmarks.
// Rust line 18
///
// Rust line 19
/// Background tasks run in parallel on a pool of worker threads and timers fire
// Rust line 20
/// in real time on a dedicated timer thread, mirroring the production
// Rust line 21
/// dispatchers (see `LinuxDispatcher`). Main-thread tasks are queued until the
// Rust line 22
/// creating thread drains them via [`Self::run_until_idle`], since there is no
// Rust line 23
/// platform run loop pumping them.
// Rust line 24
///
// Rust line 25
/// Unlike [`TestDispatcher`](crate::TestDispatcher), which runs everything on a
// Rust line 26
/// single thread with a virtual clock, work dispatched through this dispatcher
// Rust line 27
/// executes with production concurrency.
// Rust line 37
/// Tracks how many background and timer runnables are queued or running so
// Rust line 38
/// [`ThreadedDispatcher::run_until_idle`] knows when to stop waiting.
// Rust line 58
/// Returns a guard that decrements the in-flight count when dropped, so
// Rust line 59
/// the count stays correct even if the runnable being executed panics.
// Rust line 64
/// Notifies waiters while holding the in-flight lock. `run_until_idle`
// Rust line 65
/// re-checks its wake conditions under this lock before waiting, so the
// Rust line 66
/// notification can't slip between its check and its wait and be lost.
// Rust line 105
// Reversed so that the entry with the earliest due time (breaking ties
// Rust line 106
// by insertion order) is at the top of the max-heap.
// Rust line 121
/// Creates a dispatcher whose main thread is the calling thread.
// Rust line 122
///
// Rust line 123
/// Worker and timer threads live for the lifetime of the process; the
// Rust line 124
/// dispatcher is expected to be created once and reused.
// Rust line 178
// Count the firing timer as in-flight before releasing
// Rust line 179
// the lock so it can spawn follow-up work that
// Rust line 180
// `run_until_idle` will wait for. Lock order is always
// Rust line 181
// timer state, then in-flight count; `run_until_idle`
// Rust line 182
// never takes them in the opposite order.
// Rust line 211
/// Runs queued main thread tasks and waits until no background or timer
// Rust line 212
/// work is queued, running, or already due.
// Rust line 213
///
// Rust line 214
/// Timers that haven't reached their due time yet are *not* waited for:
// Rust line 215
/// the dispatcher runs in real time and cannot skip ahead like the
// Rust line 216
/// `TestDispatcher`'s virtual clock, so waiting on a future timer would
// Rust line 217
/// block for its full real duration. Tasks sleeping on such timers are
// Rust line 218
/// considered idle. Must be called on the thread that created this
// Rust line 219
/// dispatcher.
// Rust line 234
// Checked before taking the in-flight lock; the timer thread
// Rust line 235
// locks them in the opposite order, so nesting would deadlock.
// Rust line 237
// Poll briefly: a firing timer leaves the heap just before it
// Rust line 238
// registers as in-flight.
// Rust line 247
// Re-checked under the lock that `dispatch_on_main_thread`
// Rust line 248
// notifies under, so the notification can't be lost.
// Rust line 253
// Main-thread sends happen before in-flight decrements, and
// Rust line 254
// decrements happen under this lock, so the check above
// Rust line 255
// observed all completed work.
// Rust line 258
// Woken when main-thread work arrives or the in-flight count
// Rust line 259
// reaches zero; both notify under this lock.
// Rust line 264
/// Drives main-thread work until `ready` returns a value.
// Rust line 265
///
// Rust line 266
/// Unlike [`Self::run_until_idle`], this waits across temporary quiescence.
// Rust line 267
/// This is required when completion can arrive from an external worker that
// Rust line 268
/// is not represented in the dispatcher's in-flight count.
// Rust line 269
///
// Rust line 270
/// Readiness is checked before every main-thread runnable, so this returns
// Rust line 271
/// as soon as `ready` observes completion rather than after the queue
// Rust line 272
/// drains — deferred work that re-queues itself (idle sweeps, pollers)
// Rust line 273
/// must not extend a benchmark's measured interval past the completion it
// Rust line 274
/// awaits.
// Rust line 280
/// Runs at most one queued main-thread task, returning whether one ran.
// Rust line 281
///
// Rust line 282
/// Stepping tasks individually lets callers check completion between polls
// Rust line 283
/// even when work continually re-queues itself.
// Rust line 303
/// Runs up to the initial queue length of main-thread tasks.
// Rust line 304
///
// Rust line 305
/// Returns whether any ran. This snapshots the count, not task identities:
// Rust line 306
/// newly dispatched higher-priority tasks can overtake the original tasks.
// Rust line 311
/// Runs a count-bounded ready turn, checking `should_continue` before every poll.
// Rust line 312
/// Calls `after_poll` after each runnable returns, outside the queue lock.
// Rust line 349
// A completion poll must not pull an unrelated animation frame
// Rust line 350
// into the measured operation.
// Rust line 367
/// Cancels all pending timers so timers armed by one workload can't fire
// Rust line 368
/// during a later workload sharing this process-lifetime dispatcher.
// Rust line 369
///
// Rust line 370
/// Dropping a timer runnable drops its completion sender, waking the task
// Rust line 371
/// awaiting the timer. Call [`Self::run_until_idle`] after this method to
// Rust line 372
/// drain any work that cancellation unblocks.
// Rust line 385
/// Describes the dispatcher's idle-tracking state, for diagnosing
// Rust line 386
/// workloads that fail to reach quiescence.
// Rust line 397
/// Whether no main-thread work is queued, no background or timer
// Rust line 398
/// runnables are queued or running, and no armed timer is due. Timers
// Rust line 399
/// that aren't due yet are ignored, as in [`Self::run_until_idle`].
// Rust line 420
// Lock only around the pop so runnables can re-entrantly dispatch
// Rust line 421
// more main-thread work through the sender while they run.
// Rust line 452
// The main receiver lives as long as this dispatcher, so a failed
// Rust line 453
// send means we're mid-teardown. The runnable may wrap a !Send
// Rust line 454
// future, so forget it rather than dropping it on this thread
// Rust line 455
// (mirrors LinuxDispatcher).
// Rust line 459
// Wake `run_until_idle` if it's waiting for main-thread work.
// Rust line 476
// This dispatcher does not need realtime scheduling priority; a plain
// Rust line 477
// thread keeps it portable.
