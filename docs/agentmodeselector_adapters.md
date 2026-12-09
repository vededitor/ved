# Agent mode selector adapters

Rank 914 preserves mode ordering, wraparound, unknown-mode fallback, saving the
default before applying it, busy state, notifications, async completion, menu
selection and render/tooltip properties. `SessionApi` and `ServerApi` are typed
native sibling boundaries; their required callbacks supply actual mode data,
persist defaults and start asynchronous changes. `TaskHost.spawn` takes ownership
of a detached continuation. The host must eventually call `PendingMode.complete`
after scheduling it, or cancel/drop it when its executor shuts down.

The selector owns Arc handles for the connection, server and filesystem. A
pending continuation owns its task and holds only a Weak reference to the view
state. It logs failures even if the view has disappeared, and updates busy state
and notification count only after a successful Weak upgrade. Menu actions and
the deferred menu builder also hold Weak handles. Native releases run once at
the last strong owner. Callback environments must remain alive through their
native owner; borrowed stack captures are not supported.

The source's Rc handles become Arc handles because V's ownership library supplies
Arc/Weak. Atomic flags and notification counters allow shared callbacks to update
their scalar state without storing mutable borrowed pointers. The host forwards
notification-count changes to its GPUI entity notification mechanism. As in the
source, finishing any pending change clears the single busy flag; no extra
generation filtering has been introduced.

`RenderPlan` owns the trigger, tooltips, shared menu handle and weak menu builder.
The caller supplies the current documentation-aside side when building a menu.
`Renderer` attaches the popover to GPUI. Missing renderer/scheduler placeholders
fail explicitly. Focused tests use a deterministic queue to cover ordering,
busy transitions, menu callbacks, unknown and empty lists, task errors, Weak
expiry and native final-owner release.
