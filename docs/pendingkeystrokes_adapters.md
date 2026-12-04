# Pending keystrokes indicator (rank 198)

The module translates all fourteen production methods and every source-local
callback in `crates/which_key/src/pending_keystrokes_indicator.rs`, lines 1–407,
at Zed `1ee5d079e0c70319134f3579db345be210b808bb`. Trailing inline tests are
excluded by `top 200.txt`. `pendingkeystrokes_translation.json` records source
identity, method targets, and every retained production comment.

Settings and pending-input observer closures are exposed as
`on_settings_changed` and `on_pending_input`. The native `Host` wires these to
the corresponding subscriptions when constructing an indicator. Settings state
captured by the Rust observer is stored in the owning V indicator. Subscription,
scroll and timer resources are `Drop` values, so replaced/cancelled resources
release their native owners. The default external callbacks fail explicitly.

The popover state machine preserves hover and keyboard distinctions, generation
wrapping, timeout pausing, delayed hiding, settings updates, timer cancellation,
highest-precedence binding interception, and rendered-window identity checking.
`on_hide_timer` is the exact continuation of the 300 ms timer; the native
scheduler must suppress it once its cancellation token drops and handle a dead
entity as the source's logged update failure does.

The source's `Rc<IndicatorRenderState>` becomes `sync.arc.Arc`. Read-only state
is shared between the current indicator and previously rendered elements.
Optional shared state and the optional native scroll handle use zero-or-one
owned arrays so their payloads can be borrowed directly. `render_state['a]`
returns an optional borrowed Arc tied to the indicator; `render` clones that
owner explicitly, matching the source accessor and its caller's `.cloned()`.

`render` constructs an owning typed `RenderPlan`. It contains the original
element IDs, debug selectors, keybinding label style, sizes, reduced-motion
choice, progress animation parameters, popover placement and limits, hover
mode, occlusion, deferred priority and layout flags. A native GPUI adapter renders
that plan, connects click/hover callbacks, and uses the indicator's retained
scroll handle. Keyed interception belongs to the rendered element state, as in
the Rust source; `Host.install_keyed_interceptor` must replace/drop the listener
with that element. Native rendering is an explicit integration boundary.

Focused behavior tests exercise hover/timer cancellation, keyboard-opened
popover persistence across chords, window filtering, retained old render state,
countdown parameters, settings disabling and the status-item hide callback.
All production code must compile with `v -ownership`; no compiler patches or
historical pinned binaries are used.
