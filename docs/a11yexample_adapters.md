# Accessibility example (rank 938)

The five production functions and all 39 original comment tokens from
`crates/gpui/examples/a11y.rs` are translated at pinned Zed revision
`1ee5d079e0c70319134f3579db345be210b808bb`.

The view owns one `arc.Arc[DemoState]`. Shared atomics retain the count and toggle
state; every generated handler owns a `Weak` reference to that state. Dispatch
upgrades the weak reference before accessing state and safely ignores events
after the view is destroyed. Increment, decrement clamped at zero, reset,
toggle, focus-next and focus-previous behavior execute in V. Every state update
notifies through the typed host. Atomics allow a retained callback to remain
safe even if a host delivers it across threads; native hosts should still route
GPUI notifications to their UI thread.

The owned element tree preserves IDs, accessibility roles and labels, heading
level, counter numeric bounds, tab stops, toggle value, list position/set size,
style properties, text and event registrations. It does not encode a borrowed
view pointer. The source's introduction says that toggling the switch “does
nothing”; its actual click handler flips the displayed enabled state, which the
port preserves without adding any external feature action.

`FocusHost`, `EventHost` and `ApplicationHost` are typed GPUI/platform boundaries.
The startup sequence installs native logging or web initialization, starts the
application, aborts cleanly if fonts fail, binds Tab/Shift-Tab, opens the centered
500 by 400 window through a factory, focuses the new view and activates the app.
Missing native operations report errors or panic explicitly. Actual window
creation, AccessKit submission and painting require a connected host.

Behavior checks cover the complete tree, every event branch, dead weak handlers,
native/web startup order and missing fonts. Imported fixtures check repeated
borrowed rendering and reject use of a moved element tree.
