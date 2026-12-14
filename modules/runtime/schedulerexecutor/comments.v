module schedulerexecutor

// Original production comments from crates/scheduler/src/executor.rs.
/// A `!Send` executor pinned to a single session. Tasks spawned on it run in
/// order on whichever thread drains the dispatch destination supplied at
/// construction time — typically the main thread for the default session, or
/// a dedicated OS thread for sessions created by `spawn_dedicated_thread`.
// Spawned tasks' schedule callbacks each hold an `Arc` clone of this
// closure, so the destination it captures stays alive as long as work
// could still land on it.
/// Constructs a local executor that runs spawned tasks by sending their
/// runnables through `dispatch`. The `scheduler` is retained for access to
/// clocks, timers, and other scheduler-level services.
///
/// For the common case of routing runnables through
/// `Scheduler::schedule_local`, callers pass a closure that does exactly
/// that. `spawn_dedicated_thread` instead passes a closure that sends to
/// the dedicated thread's channel.
/// Creates a thread-safe handle that submits `Send` futures to this executor's dispatch destination.
/// Whether this executor runs on a [`TestScheduler`](crate::TestScheduler).
/// Like [`Self::spawn`], but routes the task's runnables through the
/// given dispatch destination instead of this executor's own. The
/// destination must deliver runnables to this executor's thread: the
/// future is polled and dropped on the spawning thread.
/// Block until the future completes or timeout occurs.
/// Returns Ok(output) if completed, Err(future) if timed out.
/// Spawn a closure on a fresh session pinned to its own [`LocalExecutor`].
/// The closure runs on a new OS thread under `PlatformScheduler`, or on
/// the test scheduler's loop under `TestScheduler`.
///
/// The returned `Task` represents the dedicated work: dropping it cancels
/// the dedicated closure, `.await`ing it yields the closure's return
/// value, `.detach()`ing it lets the dedicated work run independently of
/// the caller.
/// Submits `Send` futures from any thread to a [`LocalExecutor`]'s dispatch destination.
///
/// Retains the scheduler and dispatch destination independently of the original executor.
/// Spawns a future whose polls run on the original executor's dispatch thread.
/// Boxes the user-supplied dedicated closure into the type-erased shape
/// expected by [`Scheduler::spawn_dedicated`]. The user's `Fut::Output` is
/// boxed as `Box<dyn Any + Send + Sync>` on the dedicated side and downcast
/// back to `Fut::Output` by [`Task::downcast`] in the wrapper.
/// Spawns a future on a dedicated realtime thread for audio processing.
/// Whether this executor runs on a [`TestScheduler`](crate::TestScheduler).
/// Spawn a closure on a fresh session pinned to its own [`LocalExecutor`].
/// The closure runs on a new OS thread under `PlatformScheduler`, or on
/// the test scheduler's loop under `TestScheduler`.
///
/// The returned `Task` represents the dedicated work: dropping it cancels
/// the dedicated closure, `.await`ing it yields the closure's return
/// value, `.detach()`ing it lets the dedicated work run independently of
/// the caller.
/// A long-lived handle to one dedicated session: every future spawned on it
/// runs on that session's single thread, never on the background pool.
///
/// Use this when tasks rely on thread-local state being coherent across
/// spawns, or when the per-thread setup cost of the work is high enough that
/// it should be paid once. Creating the session costs a thread (on the web, a
/// worker — expensive); each spawn afterwards is just a channel send.
///
/// Dropping the handle cancels the session: queued and future spawns resolve
/// to cancelled tasks.
/// Starts a dedicated session on `executor` and returns a handle that
/// spawns futures onto it. Under `TestScheduler` the session runs on the
/// deterministic test loop; no real thread is created.
/// Spawns a future onto the dedicated session's thread.
///
/// The returned task has the usual semantics: dropping it cancels the
/// future, `.await`ing it yields the output, `.detach()`ing it lets it
/// run to completion on its own.
/// Task is a primitive that allows work to happen in the background.
///
/// It implements [`Future`] so you can `.await` on it.
///
/// If you drop a task it will be cancelled immediately. Calling [`Task::detach`] allows
/// the task to continue running, but with no way to return a value.
/// A task that is ready to return a value
/// A task that is currently running.
/// A typed view of a [`Task<Box<dyn Any + Send + Sync>>`] obtained via
/// [`Task::downcast`]. The inner task drives the actual work; the
/// downcast layer just unwraps the `Box<dyn Any + Send + Sync>` on poll.
/// A task whose real handle is delivered later by another thread (see
/// [`Task::rendezvous`]). Once delivered, polling replaces this state
/// with the delivered task's state.
/// State shared between the two halves of a [`Task::rendezvous`] pair.
/// No task delivered yet; holds the consumer's waker if it polled.
/// The producer delivered before the consumer consumed the task.
/// The consumer was dropped before delivery; delivery cancels the task.
/// The consumer was detached before delivery; delivery detaches the task.
/// The consumer took the delivered task.
// The producer applies the detached disposition on delivery.
// `Taken`, `Detached`, and `Cancelled` record dispositions that
// this drop must not overwrite: the receiver is also dropped as a
// normal side effect of taking or detaching.
/// Hands the real task to the rendezvous, applying the consumer's
/// disposition if it was dropped or detached before delivery.
/// Creates a new task that will resolve with the value
/// Creates a task whose real handle arrives later through the returned
/// sender, typically from another thread. Until delivery the task is
/// pending; afterwards it behaves exactly like the delivered task.
/// Dropping or detaching the task before delivery is honored on delivery.
/// Creates a Task from an async_task::Task
/// Detaching a task runs it to completion in the background
/// Converts this task into a fallible task that returns `Option<T>`.
/// Reinterprets the boxed output as a concrete `T` via downcast on
/// completion. Used by [`LocalExecutor::spawn_dedicated`] and
/// [`BackgroundExecutor::spawn_dedicated`] to recover the user closure's
/// `Fut::Output` from the dyn-safe [`Scheduler::spawn_dedicated`].
///
/// Panics on poll if the inner output is not in fact a `T` -- a logic
/// error in whatever produced the inner task, since the downcast type is
/// chosen by the caller of `downcast`.
/// A task that returns `Option<T>` instead of panicking when cancelled.
/// A task that is ready to return a value
/// A task that is currently running (wraps async_task::FallibleTask).
/// Mirror of [`TaskState::Downcast`] for fallible tasks.
/// Mirror of [`TaskState::Rendezvous`] for fallible tasks.
/// Creates a new fallible task that will resolve with the value.
/// Detaching a task runs it to completion in the background.
/// Variant of `async_task::spawn_local` that includes the source location of the spawn in panics.
// SAFETY: `inner` is wrapped in `ManuallyDrop`, so this is the only
// place it is dropped. The thread check above ensures local futures
// are dropped on the thread that created them.
// SAFETY: We don't move any fields out of `self`; this mutable
// reference is only used to check metadata and to project the pin to
// `inner` below.
// SAFETY: `inner` is structurally pinned by `Checked`; after
// `Checked` is pinned, `inner` is never moved. The thread check
// above ensures the local future is only polled by its spawning
// thread.
// SAFETY: `Checked` enforces the invariants required by `spawn_unchecked`:
// the non-`Send` future is only polled and dropped on the thread that
// spawned it.
