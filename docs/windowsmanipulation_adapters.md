# Direct Manipulation translation

Rank 866 preserves the constructor's operation order and error propagation,
pointer-hit filtering, native teardown, scroll/pinch classification, scale and
translation deltas, inertia interruption, viewport reset guard, empty updates,
and floating-point tolerance.

`Backend` is the typed boundary to Win32 COM, cursor/modifier APIs, and event
handler registration. Its default operations fail explicitly. A native adapter
must retain the consumed `EventHandler` passed to registration for as long as
COM can call it, and release that owner when abandoning the viewport. Native
handles acquire `NativeObject` ownership immediately, so subsequent constructor
errors release all acquired objects. `Content` carries the result of the native
six-float content-transform read; failures propagate before changing state.

The Rust `Rc<Cell<_>>`/`Rc<RefCell<_>>` state becomes an `Arc` containing a locked
cell. Only the implementation performs the documented interior-mutation cast,
under its mutex; clients receive no mutable pointer. Event handler clones keep
the same state and native host alive. Drain removes the queued values from their
original storage. The final handler's `Drop` sends Stop, Abandon, and Deactivate;
its owned COM handles and host are then destroyed.

Tests use a deterministic native adapter, verify event ordering and calculations,
and count all three COM releases plus the final host release. This is portable
gesture and ownership validation, not a Windows COM integration run.

Viewport reset commits its identity transform and releases the state lock before
calling native ZoomToRect. This gives synchronous native status/content callbacks
the same reset state as queued callbacks and avoids deadlock. A newer transform
delivered during the native call is retained rather than overwritten afterward.
The focused regression delivers a complete reset cycle and a new gesture
synchronously, verifies one zoom, and checks the following scroll delta.
