# Browser performance tracing

This module translates the production portion of `crates/ztracing/src/web.rs` at
the pinned Zed revision. It keeps the 65,536-event bound, 4,096-event reporting
batches, reentrant span stacks per source thread, dropped-event deltas, relative
worker timestamps, and every early return and error label in measurement setup.

`PerformanceLayer` and `PerformanceReporter` are separate consuming owners of a
shared `sync.arc` allocation. Sending consumes the event. Receiver destruction
closes the channel and releases queued events; sender destruction wakes the
reporter. The native executor boundary uses a mutex and condition variable with
the queue/closure predicates checked under that mutex, including the interval
between an empty read and a wait. This C build waits on an executor thread;
integrating it with a browser event loop still requires that platform's executor
adapter.

`ThreadContext` is the embedder's worker-local `OnceCell` storage, including a
cached missing performance object. Native source-thread IDs use thread-local
storage and an atomic counter. `Performance` identifies a worker-global browser
object; the host owns that global object. A browser host supplies its lookup,
clock, `Reflect.set`, `measure`, and console operations. The V reporter contains
the ordering, span pairing, batching, option construction and error handling;
the host implements the missing browser APIs.

The behavior suite covers missing spans, reentry and thread separation, clock
clamping, replacement/closure, worker caches, all five reporting error points,
pre-origin measures, overflow and receiver closure, batch boundaries, live
producer delivery, wake on sender closure, and the empty-check/wait race.
