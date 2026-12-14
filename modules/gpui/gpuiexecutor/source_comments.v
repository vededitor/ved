// SPDX-License-Identifier: Apache-2.0
module gpuiexecutor

// Exact source comments, indexed to corresponding translated functions.
// Rust line 16
/// A pointer to the executor that is currently running,
// Rust line 17
/// for spawning background tasks.
// Rust line 24
/// A pointer to the executor that is currently running,
// Rust line 25
/// for spawning tasks on the main thread.
// Rust line 35
/// A thread-safe handle for spawning `Send` futures on the main thread.
// Rust line 42
/// Enqueues a future to run on the main thread, even when submitted from another thread.
// Rust line 52
/// Extension trait for `Task<Result<T, E>>` that adds `detach_and_log_err` with an `&App` context.
// Rust line 53
///
// Rust line 54
/// This trait is automatically implemented for all `Task<Result<T, E>>` types.
// Rust line 56
/// Run the task to completion in the background and log any errors that occur.
// Rust line 58
/// Like [`Self::detach_and_log_err`], but uses `{:?}` formatting on failure so `anyhow::Error`
// Rust line 59
/// values emit their full backtrace. Prefer `detach_and_log_err` unless a backtrace is wanted.
// Rust line 86
/// Creates a new BackgroundExecutor from the given PlatformDispatcher.
// Rust line 104
/// Returns the underlying scheduler::BackgroundExecutor.
// Rust line 105
///
// Rust line 106
/// This is used by Ex to pass the executor to thread/worktree code.
// Rust line 111
/// Prevents App Nap-style throttling while the returned guard is held.
// Rust line 112
///
// Rust line 113
/// This does not prevent the system from entering idle sleep.
// Rust line 118
/// Enqueues the given future to be run to completion on a background thread.
// Rust line 127
/// Enqueues the given future to be run to completion on a background thread with the given priority.
// Rust line 128
///
// Rust line 129
/// When `Priority::RealtimeAudio` is used, the task runs on a dedicated thread with
// Rust line 130
/// realtime scheduling priority, suitable for audio processing.
// Rust line 147
/// Runs background tasks that may borrow from their environment and waits for all of them to complete.
// Rust line 148
///
// Rust line 149
/// Dropping the returned future cancels its tasks and synchronously waits for their futures to
// Rust line 150
/// be destroyed before returning.
// Rust line 167
/// Runs prioritized background tasks that may borrow from their environment and waits for all
// Rust line 168
/// of them to complete.
// Rust line 169
///
// Rust line 170
/// Dropping the returned future cancels its tasks and synchronously waits for their futures to
// Rust line 171
/// be destroyed before returning.
// Rust line 188
/// Get the current time.
// Rust line 189
///
// Rust line 190
/// Calling this instead of `std::time::Instant::now` allows the use
// Rust line 191
/// of fake timers in tests.
// Rust line 196
/// Returns a task that will complete after the given duration.
// Rust line 197
/// Depending on other concurrent tasks the elapsed duration may be longer
// Rust line 198
/// than requested.
// Rust line 207
/// In tests, run an arbitrary number of tasks (determined by the SEED environment variable)
// Rust line 213
/// In tests, move time forward. This does not run any tasks, but does make `timer`s ready.
// Rust line 219
/// In tests, run one task.
// Rust line 225
/// In tests, run tasks until the scheduler would park.
// Rust line 226
///
// Rust line 227
/// Under the scheduler-backed test dispatcher, `tick()` will not advance the clock, so a pending
// Rust line 228
/// timer can keep `has_pending_tasks()` true even after all currently-runnable tasks have been
// Rust line 229
/// drained. To preserve the historical semantics that tests relied on (drain all work that can
// Rust line 230
/// make progress), we advance the clock to the next timer when no runnable tasks remain.
// Rust line 237
/// In tests, prevents `run_until_parked` from panicking if there are outstanding tasks.
// Rust line 251
/// Sets the range of ticks to run before timing out in block_on.
// Rust line 261
/// Undoes the effect of [`Self::allow_parking`].
// Rust line 271
/// In tests, returns the rng used by the dispatcher.
// Rust line 277
/// How many CPUs are available to the dispatcher.
// Rust line 286
/// Override the number of CPUs reported by this executor in tests.
// Rust line 287
/// Panics if not called on a test executor.
// Rust line 296
/// Whether we're on the main thread.
// Rust line 301
/// Whether this executor runs on the deterministic test scheduler.
// Rust line 302
///
// Rust line 303
/// Available in every build. Use it, rather than `cfg(feature =
// Rust line 304
/// "test-support")`, for behavior that must differ under tests, so that
// Rust line 305
/// compiling `test-support` into an application doesn't change it.
// Rust line 317
/// Creates a thread-safe handle that submits `Send` futures to this foreground executor.
// Rust line 324
/// Creates a new ForegroundExecutor from the given PlatformDispatcher.
// Rust line 363
// The deterministic test scheduler does not invoke GPUI's task profiler
// Rust line 364
// hooks, so an increment here would have no matching decrement.
// Rust line 376
/// Enqueues the given Task to run on the main thread.
// Rust line 385
/// Enqueues the given Task to run on the main thread with the given priority.
// Rust line 395
// Priority is ignored for foreground tasks - they run in order on the main thread
// Rust line 399
/// On platforms with dedicated support, enqueues the given future to run
// Rust line 400
/// on the main thread during platform idle time. Without a `timeout`,
// Rust line 401
/// polls may be deferred indefinitely while the platform stays busy;
// Rust line 402
/// with one, a poll still waiting after that long runs as ordinary main-thread work.
// Rust line 403
/// Each poll occupies part of one idle slice, so long synchronous stretches
// Rust line 404
/// should bound themselves against [`Self::idle_time_remaining`] and yield.
// Rust line 405
///
// Rust line 406
/// On platforms without dedicated support, schedules the given future to run
// Rust line 407
/// with a low priority, ignoring `timeout`.
// Rust line 430
/// The time remaining in the current idle slice, when called from a task
// Rust line 431
/// spawned via [`Self::spawn_when_idle`] on a platform that meters idle
// Rust line 432
/// time. `None` when idle time is unmetered (or the caller is not inside
// Rust line 433
/// an idle slice); work that must bound itself should then fall back to a
// Rust line 434
/// budget of its own.
// Rust line 439
/// Used by the test harness to run an async test in a synchronous fashion.
// Rust line 453
// In async GPUI tests, we must allow foreground tasks scheduled by the test itself
// Rust line 454
// (which are associated with the test session) to make progress while we block.
// Rust line 455
// Otherwise, awaiting futures that depend on same-session foreground work can deadlock.
// Rust line 461
/// Block the current thread until the given future resolves.
// Rust line 462
/// Consider using `block_with_timeout` instead.
// Rust line 468
/// Block the current thread until the given future resolves or the timeout elapses.
// Rust line 489
/// Scope manages a set of tasks that are enqueued and waited on together. See [`BackgroundExecutor::scoped`].
// Rust line 514
/// How many CPUs are available to the dispatcher.
// Rust line 519
/// Spawn a future into this scope.
// Rust line 527
// SAFETY: The 'a lifetime is guaranteed to outlive any of these futures because
// Rust line 528
// dropping this `Scope` blocks until all of the futures have resolved.
// Rust line 547
// Wait until the channel is closed, which means that all of the spawned
// Rust line 548
// futures have resolved.
