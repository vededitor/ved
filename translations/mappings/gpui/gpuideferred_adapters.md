# Deferred drawing boundaries

The rank855 port retains all eight functions. A `Deferred` owns one type-erased
child until `prepaint` takes it and transfers it to the window's deferred queue.
Layout delegates to the child's required native callback. Both priority builders
consume the wrapper. The empty paint method is the original Rust behavior.

`AnyElement` requires native layout and release callbacks. Its unique owner
releases exactly once, including when never queued. `Window.draws` is the typed
boundary for the missing GPUI scheduler: each entry owns its child, captured
offset, pointer-width unsigned priority and optional content mask. The source
passes no mask. Native later-stage painting must consume or release these draws.

The gate checks layout dispatch, offset/priority transfer, consumed-owner
rejection and destruction of both queued and unqueued children. Native GPUI
painting is not exercised by those boundary tests.
