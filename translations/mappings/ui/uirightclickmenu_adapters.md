# Right-click menu (rank 939)

The consuming builders preserve FnOnce child construction and shared menu
callbacks. Layout orders the deferred menu before the trigger, uses an eight
pixel snap margin, priority one and occlusion, and consumes the child builder
once. Prepaint and paint preserve child-before-menu ordering. Mouse handling
requires a hovered right button in the bubble phase and stops propagation and
default processing before asking an optional builder for its menu.

State clones share an Arc-owned cell corresponding to Rust Rc/RefCell. This cell
is confined to the UI thread; pointer mutation is isolated inside synchronous
setters and no mutable reference escapes. Its destructor releases the menu and
allocation. Menu entities, registered callbacks and frame tasks own their native
resources through typed handles and explicit release functions. Callback
captures use owned arrays; callers supply noncapturing functions and place
captured data in those arrays.

`Backend` is the missing GPUI boundary: it supplies persistent element-state
storage, layouts, hitboxes, native drawing, mouse/dismiss registrations, focus,
frame scheduling and refresh. Every callback registration transfers its owning
handler to the backend, which must run or drop it. Registered handlers and state
expose idempotent `drop` for foreign storage; tests exercise explicit teardown.

Focus is delayed for exactly two frame callbacks. A frame task retains the menu
entity while Rust retains its focus handle; this is a safe extension of the
menu's lifetime. Dismissal restores previous focus only when the menu contains
the focused element, then clears shared state and refreshes. Attachment selects
the requested trigger corner when bounds exist and otherwise the mouse position.
The native renderer and event loop are placeholders; all those decisions execute
in V and are tested through the typed backend.
