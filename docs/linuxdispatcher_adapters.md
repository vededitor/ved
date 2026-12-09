# Linux dispatcher translation

Rank 868 preserves the minimum worker count, thread naming, main-thread identity,
priority forwarding, timer scheduling and closure behavior, profiler boundaries,
realtime priority setup and warning behavior, and every calloop queue-source
branch. Generic sender and receiver wrappers remain generic V types.

The missing GPUI queues, calloop event loop/ping implementation, profiler, and
native thread services are explicit typed adapters. Queue sends consume values
and return a zero-or-one array containing the rejected value. Queue receives
yield message, empty, or closed events; a blocking receive must block until a
message or closure. Native priority-queue adapters must respect `Priority`.
Thread spawn and timer schedule calls consume `Worker`, `TimerThread`,
`RealtimeTask`, or `TimerTask` and retain their owners until execution or
cancellation. A timer-loop adapter must initialize its native event loop before
running `TimerThread.run`, surface initialization failures through spawn, and
cancel its timers when `stop_timers` is called. Thread-handle release detaches,
matching Rust `JoinHandle` destruction.

`Handle` clones share an `Arc` around a native owner. `Runnable` owns a native
task payload, including its closure and cancellation state; its destructor calls
the supplied release function exactly once. A failed main-thread or timer send
intentionally forgets that payload, preserving the Rust shutdown rule that a
non-Send future must not be destroyed on a background thread. Metadata storage
is still released. No failed send pretends to have executed the task.

Deterministic adapters test empty/message/closed queue processing, ping behavior,
worker counts, timer one-shot behavior, profiler boundaries, realtime fallback,
and the two intentional shutdown leaks. Actual Linux event-loop/thread
integration remains an external adapter task.

Consumed Worker, TimerThread, and RealtimeTask receivers forward to ordinary
by-value helpers, whose generated cleanup releases the retained runtime and queue
receiver owners. Focused Weak-expiry checks cover closed worker/timer queues and
realtime priority setup failure. Timer and realtime payload transfer uses a
one-element owning array and destructive pop, so moving a runnable cannot leave a second destructor
attached to its previous aggregate field.
