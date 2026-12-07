# Popover menu translation

All 31 source functions and all production comments are mapped in the companion
translation inventory. The translated module owns trigger construction, open and
close transitions, shared handle state, refresh behavior, focus restoration,
the two-frame deferred focus task, anchor and attachment resolution, scaled
offsets, doubled offsets after trigger measurement, layout ordering, tooltip
suppression, prepaint measurement, consuming paint state and bubble-phase mouse
suppression. The on-open hook is captured when the trigger is constructed, while
the external handle receives the hook present during request-layout, as in Rust.

## Native adapters

`Platform` is the missing GPUI window, renderer and event-system boundary.
`MenuBuilder`, `OpenHook`, `ClickHandler` and `TooltipBuilder` are typed, owning callback interfaces.
They receive the native platform explicitly; local callbacks retain their own
context in `TriggerClick`, `Dismissal`, `DeferredFocus` and `ToggleMouse` values.
`Trigger` and `Placement` preserve renderer inputs, including margin, occlusion,
deferred priority, bounds, attachment, selection and tooltip eligibility.
The native tooltip view and arbitrary trigger widget are adapter concerns;
their owned label, tooltip factory, native widget owners and callback state
travel with the trigger model. The platform calls a retained tooltip factory
only while the trigger's tooltip eligibility flag is true.

The native platform must retain mounted element owners through each frame,
retain transferred callbacks until the native event subscription expires, call
`DeferredFocus.next_frame` once per actual frame until it returns true, and
dispose subscriptions when their originating native menu is destroyed. Native
anchoring must honor `Placement`'s snap margin and flip attachment when space is
insufficient. `MissingPlatform` and `MissingMenuBuilder` expose explicit failures
for operations requiring that integration. Native GPUI drawing and event routing
are not claimed to be implemented by the standalone module.

## Ownership

Rust consuming fluent methods move V values. Rust shared references become V
borrowed receivers; layout, prepaint and paint use exclusive mutable receivers.
Retained menu entities, focus handles, builders, hooks, element-state cells and
external handles use actual `sync.arc.Arc` ownership. The two source RefCells use
small private cells guarded by atomic exclusive-borrow flags. Only private
guarded operations obtain mutable access through the retained Arc; public APIs
never expose a cell reference. Callback dispatch happens after releasing guards.

Optional owning fields use zero-or-one-element owner arrays so ownership is
explicit on transfer via `pop()`. This avoids upstream ownership-code-generation
problems for individual owned fields extracted from aggregate options. Custom
cell destructors explicitly destroy every owned field because the current V
compiler does not automatically drop fields inside a user-defined Drop body.
Owned snapshots of menu and binding state use explicit scoped destructors to
release cloned shared owners on normal return and propagated adapter errors.
Partially built frame elements and consumed child builders likewise release
their owners on native layout errors; painting releases each consumed native
element after dispatching its paint operation.
Captured callbacks are owned interface/struct values, not `?fn` closure slots.
The native release function on each native owner is a required scalar handle
release function; shared ownership of the native resource is provided by Arc.

Behavior tests cover default and explicit geometry, handle sharing, two-frame
focus, conditional focus restoration, native-menu expiry through Weak, open-hook
capture timing, builder refresh, declined menu construction, mouse dispatch
phases, one-shot frame painting, cleanup after native layout errors, and release
of captured owning builder fields.
Imported positive and negative ownership fixtures check borrowing and moves.
