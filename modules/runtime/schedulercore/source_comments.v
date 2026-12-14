// SPDX-License-Identifier: Apache-2.0
// Original production comment ledger. Source lines refer to crates/scheduler/src/scheduler.rs.
module schedulercore

// Source line 14
/// Whether this process has created a [`TestScheduler`].

// Source line 15
///

// Source line 16
/// Test harnesses create one before the test body runs, and applications never

// Source line 17
/// do. Code with no executor at hand, such as expensive data-structure invariant

// Source line 18
/// checks, can use this to run only in test processes. Code that has an

// Source line 19
/// executor should prefer [`BackgroundExecutor::is_test`], which is correct per

// Source line 20
/// executor.

// Source line 37
/// Task priority for background tasks.

// Source line 38
///

// Source line 39
/// Higher priority tasks are more likely to be scheduled before lower priority tasks,

// Source line 40
/// but this is not a strict guarantee - the scheduler may interleave tasks of different

// Source line 41
/// priorities to prevent starvation.

// Source line 45
/// Realtime priority

// Source line 46
///

// Source line 47
/// Spawning a task with this priority will spin it off on a separate thread dedicated just to that task. Only use for audio.

// Source line 49
/// High priority - use for tasks critical to user experience/responsiveness.

// Source line 51
/// Medium priority - suitable for most use cases.

// Source line 54
/// Low priority - use for background work that can be deprioritized.

// Source line 59
/// Returns the relative probability weight for this priority level.

// Source line 60
/// Used by schedulers to determine task selection probability.

// Source line 66
// realtime priorities are not considered for probability scheduling

// Source line 75
/// Metadata attached to runnables for debugging and profiling.

// Source line 78
/// The source location where the task was spawned.

// Source line 80
/// The moment the task was spawned.

// Source line 95
/// Block until the given future completes or timeout occurs.

// Source line 96
///

// Source line 97
/// Returns `true` if the future completed, `false` if it timed out.

// Source line 98
/// The future is passed as a pinned mutable reference so the caller

// Source line 99
/// retains ownership and can continue polling or return it on timeout.

// Source line 108
/// Schedule a runnable on the local (session-pinned) queue for `session_id`.

// Source line 109
/// Runnables scheduled here run in order on whichever thread drains the

// Source line 110
/// session — the main thread for ordinary sessions, or a dedicated OS

// Source line 111
/// thread for sessions created via `spawn_dedicated_thread`.

// Source line 114
/// Schedule a background task with the given priority.

// Source line 121
/// Spawn a closure on a dedicated realtime thread for audio processing.

// Source line 124
/// Schedule a background task with default (medium) priority.

// Source line 133
/// Spawn a closure on a fresh session pinned to its own [`LocalExecutor`].

// Source line 134
///

// Source line 135
/// `PlatformScheduler` runs the closure on a new OS thread (see

// Source line 136
/// [`spawn_dedicated_thread`]). `TestScheduler` runs it on the test

// Source line 137
/// scheduler's loop alongside everything else so determinism under

// Source line 138
/// `TestScheduler::many` is preserved.

// Source line 139
///

// Source line 140
/// This is the dyn-safe entry point: the closure's output is type-erased

// Source line 141
/// as `Box<dyn Any + Send + Sync>` so the trait stays object-safe.

// Source line 142
/// Callers typically reach for the type-safe wrappers on

// Source line 143
/// [`LocalExecutor::spawn_dedicated`] and

// Source line 144
/// [`BackgroundExecutor::spawn_dedicated`], which compose this method

// Source line 145
/// with [`Task::downcast`] to recover the closure's concrete return type.

// Source line 163
/// Spawn work on a fresh OS thread that's exclusive to the returned task and

// Source line 164
/// anything spawned on the executor it provides. Blocking syscalls inside that

// Source line 165
/// work don't disturb any other executor in the process.

// Source line 166
///

// Source line 167
/// `f` is called on the dedicated thread with a [`LocalExecutor`] pinned

// Source line 168
/// to it. The future `f` returns may freely be `!Send`. The returned `Task`

// Source line 169
/// resolves to that future's output: dropping it cancels the root, but

// Source line 170
/// detached children keep running until they finish. The thread shuts down

// Source line 171
/// once the executor and every task on it are gone.

// Source line 172
///

// Source line 173
/// This function never blocks: the returned task starts as an asynchronous

// Source line 174
/// rendezvous that resolves to the root task's handle once the dedicated

// Source line 175
/// thread has spawned it, and behaves like that handle from then on. That

// Source line 176
/// makes it safe to call from threads that must not block, such as the web

// Source line 177
/// main thread. On wasm targets the thread is a web worker and requires the

// Source line 178
/// `wasm-threads` cargo feature (and a shared-memory build); without it this

// Source line 179
/// panics. Spawning a worker is far more expensive than an OS thread —

// Source line 180
/// module instantiation plus a fresh function table — so on the web treat a

// Source line 181
/// dedicated session as a long-lived place to send work, not a per-job

// Source line 182
/// convenience.

// Source line 183
///

// Source line 184
/// The caller is responsible for supplying a `session_id` that's distinct from

// Source line 185
/// every other live session on `scheduler`. Concrete schedulers typically wrap

// Source line 186
/// this in an inherent method that allocates the id from their own counter.

// Source line 205
// If the caller already dropped or detached the rendezvous task,

// Source line 206
// delivery applies that disposition to the root task here.

// Source line 208
// After this drop, every strong reference to the runnable sender

// Source line 209
// lives inside a spawned task or a user-held executor clone. The

// Source line 210
// recv loop exits once all of those are gone.
