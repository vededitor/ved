# Scheduler executor native adapters

This module translates `crates/scheduler/src/executor.rs` at the revision recorded in `schedulerexecutor_translation.json`. Production code owns task transitions and scheduler routing. The operating system scheduler, `async_task` allocation/pinning implementation, and flume channel primitives are missing external modules and remain required typed integrations.

## Execution contracts

`TaskFactory[T].create` takes ownership of a `Future[T]`, a `Schedule`, and source metadata. It must pin future storage, retain the schedule while work can be woken again, and return exactly one runnable and one task driver. Creation does not schedule the initial runnable: the translated executor performs that operation once. A driver's `poll` returns Pending, Ready with one owned output, or Cancelled. Its `cancel` destroys the future according to native thread rules; `detach` relinquishes the handle without cancelling scheduled work. Native runnable destruction cancels discarded runnable work. Ready output ownership transfers once.

A `Scheduler` adapter provides clocks/timers, blocking, platform/test dedicated sessions, background dispatch, realtime threads, and queues. Its dedicated method receives an owned cloned scheduler handle for session setup. `block` borrows a future only for that call and must not retain it. It returns after completion or timeout. The executor recovers the same future on timeout, including its polling progress.

`runnable_queue(Some(1))` supplies the bounded realtime channel; `runnable_queue(none)` supplies the unbounded dedicated channel. Each result contains one owning sender and receiver in single-element arrays, popped to move them independently. A disconnected sender silently destroys a submitted runnable. Receiver destruction disconnects the queue and destroys pending runnables. A blocking receive never returns Pending; an asynchronous receive registers the supplied waker before returning Pending.

The realtime receive loop and dedicated asynchronous loop are implemented in V. DedicatedExecutor retains its session task; destruction cancels the session and disconnects the queue, cancelling queued and subsequent submissions. Dedicated outputs are boxed into `AnyOutput` on the session side and downcast on polling the typed task. A mismatched boxed native output is a programming error and panics.

## Ownership and affinity

`Task[T]` and `FallibleTask[T]` own outputs and native handles. `detach`, `fallible`, rendezvous `deliver`, and downcast consume their inputs. Observations borrow receivers. Scheduler and dispatch handles use real `sync.arc.Arc` clones. Background callbacks hold weak scheduler references; failure to upgrade destroys the runnable. Local/send callbacks retain their dispatch destination independently of the original LocalExecutor.

A mutex protects rendezvous Pending, Delivered, Cancelled, Detached, and Taken states. Polling replaces the pending waker. Delivery wakes after unlocking; delivered task destruction also occurs after unlocking. Receiver destruction preserves Taken, Detached, and Cancelled. Polling a delivered rendezvous replaces its wrapper state with the delivered task state.

Rust Send/Sync and `track_caller` have no identical generic bounds here. Native adapters must accept only thread-safe futures for background, SendLocalExecutor, realtime, and dedicated submission. Callers supply source-location strings explicitly. LocalExecutor records its creation thread; checked futures validate the thread on both poll and destruction. Adapters must preserve pinned future storage.

The module uses the current unmodified compiler with `-ownership`. Explicit generic interface casts preserve concrete native callback specialization. Receiver cleanup is explicitly invoked before clearing its owned array; the receiver destructor is idempotent. A non-generic thread-affinity guard preserves the local future destruction check when generic aggregate cleanup walks its fields.

## Validation scope

Deterministic native adapters exercise task moves/cancellation/detach, rendezvous wakers and dispositions, state replacement, source metadata, local/send/custom routing, weak scheduler lifetime, priorities, timeout recovery, timers, dedicated boxing/queue shutdown, and realtime draining. Subprocess probes exercise thread-affinity failures. Ownership fixtures reject consumed-task reuse and provide imported positive controls. Batch validation records actual compiler revision, flags, fingerprints, behavior results, and sanitizer runs. A production OS scheduler and async_task native binding are not supplied by this module.
