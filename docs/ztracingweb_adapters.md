# Browser tracing boundaries

The rank 843 translation implements all sixteen production functions. A bounded
channel owns each event, wakes a live reporter on enqueue or closure, and uses a
mutex and condition variable to avoid a race between checking an empty queue
and waiting. Sender and receiver are separate consuming owners of shared state.
Dropping either endpoint releases its resources and signals the other endpoint.

The reporter implements span stacks, thread separation, timestamp conversion,
4,096-event batches, the 65,536-event capacity, loss accounting and the browser
measurement error paths. Typed host callbacks supply worker-global Performance
objects, clock readings, JavaScript property assignment, measure calls and console
output. ThreadContext owns the worker-local lookup cache, including cached absence.

The C backend waits on an executor thread using native synchronization. Browser
event-loop integration remains a host responsibility. Native behavior tests cover
live sends, sender closure and the empty-check/wait race as well as the reporter's
batching, overflow, pairing and error behavior; they do not execute a browser engine.
