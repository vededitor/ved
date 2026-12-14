# Rank 13: GPUI window translation and native contracts

The `gpuiwindow` module translates the production portion of
`crates/gpui/src/window.rs` at Zed revision
`1ee5d079e0c70319134f3579db345be210b808bb`. Its source records contain **432
function bodies, one Focusable interface declaration, 15 excluded test helpers,
and 1,124 comments**. Both trailing inline test modules are outside the port.
The source and this modified translation are Apache-2.0 licensed; see
[the retained license](../LICENSES/Apache-2.0.txt).

The implementation preserves window-local decisions and control flow in V.
Other GPUI modules, native OS windows, graphics and font systems, Taffy,
AccessKit, keymaps, gesture recognition, asset loaders, native views, and the
application executor remain explicit adapter boundaries. The module compiles
without those backends. Executing an operation that requires a native result
requires its actual adapter; an absent synchronous adapter returns an error.
The implementation does not create guessed layout measurements, GPU tiles,
entity identities, gesture matches, action bindings, or successful native
results.

See the [complete function map](window_translation_map.json),
[constructor field map](window_constructor_fields.json),
[models and ownership guide](window_models_adapters.md),
[rendering guide](window_render_adapters.md), and
[input guide](window_input_adapters.md) for the individual entry points.

## State ownership

`Window` is an owned value. `WindowState` holds lifecycle, cached native state,
focus, frame callbacks and pacing. `RenderState` owns the drawing stacks and
layout bookkeeping. `InputState` owns per-window input, pending chords,
gesture state, prompt and accessibility state. Two `Frame` values hold the
rendered and next-frame state.

`App` supplies stable registries through `ModelsContext`, `CoreHost`,
`RenderHost` and `InputHost`. A native host must retain one canonical App
instance for those identities; copying a diagnostic snapshot does not create
an independent native application. Readonly map accessors borrow retained
records and clone independent metadata. Mutations explicitly write records
back. The application-wide text rendering mode remains shared in `CoreHost`.
Native input handlers are indexed by window ID, so one window cannot consume
or overwrite another window's input handler.

### Strong handles and snapshots

`FocusHandle`, `EntityValue`, and `NativeEntitySnapshot` distinguish an owned
lease from a metadata snapshot. `retain(mut cx)` corresponds to the source's
strong clone; `release(mut cx)` is idempotent and drops that lease. Their V
`clone()` methods produce nonowning metadata. The native entity retain/release
commands must update the real native registry. Focus retain/release counts
are maintained by the translated focus registry, including zero-count weak
upgrade rejection and registry-identity checks.

`RootBuilder` returns the native `App::new` entity with one owned lease. That
lease is returned by `replace_root`. The method obtains a second lease for
the window and releases the previous root. `Window.root(type_key, mut cx)`
returns an independently retained lease when the type matches. Its
`RootLookup.has_root` bit preserves the difference between no root and a
root of a different type. A caller that retains the returned entity releases
it when finished. Window-handle read snapshots are borrowed metadata;
`WindowHandle.entity(mut cx)` acquires an owned entity lease.

`remove_window()` marks the window for removal, as in the source. When App
actually removes it, the host calls `Window.release(mut cx)` to implement
Rust's automatic field destruction. This drops root ownership, both frames,
registered observers, pending input tasks, next-frame and deferred callbacks,
and native window resources. Repeated release is harmless. Construction
failure explicitly releases native resources already allocated before the
failure.

### Callback references

`App.register_callback` registers a real V `WindowCallback` and returns one
owned reference. `retain_callback` and `release_callback` preserve shared
closure identity. Generated wrappers retain their delegate. Frame snapshots
copy IDs; operations that keep another owning frame acquire references, and
frame clearing or prepaint rollback releases the corresponding references.

Observer registration borrows its callback ID and retains its own reference.
Removing a subscription releases that reference. Callbacks scheduled through
`on_next_frame` or `defer_callback` transfer an owned reference and release it
after their one invocation, including when a closed window prevents delivery.
Work registered from inside a callback belongs to the next batch.

`notify_observers` snapshots IDs, then rechecks each live subscription. Event
and global observers filter by the registered type before invocation. Entity
observers distinguish a known dead entity from an entity absent from the
local snapshot registry: the latter requires an actual `entity.is_alive`
query. Release listeners run once, and event callback failures follow the
source's removal rules.

## Native calls, effects and completions

The transport records are `HostRequest`, `HostEffect` and `HostReply`.
Requests retain window/entity/handler identities, callback IDs, payloads,
duration values and native properties. Payloads use named V structs at call
sites and `json2` for encoding. Optional values remain optional; wrappers
such as `NativeOptionalBytes`, `NativeOptionalDisplay`, `OptionalKeyBinding`
and `NativeOptionalId` preserve native absence separately from adapter errors.

`App.native_call` invokes the supplied `NativeCall` synchronously, records the
request, and rejects failures or cancellation. `native_value[T]` decodes the
actual result as `T`. `Window.native_window_operation` uses
`CoreHost.native_window_handler` when a sibling operation needs mutable access
to the live Window and App, including composition/focus transitions and native
view input callbacks. Its fallback is the explicit native-call boundary.
Native callbacks must honor the source's borrow and lifetime constraints.

The source's infallible external calls can be recorded as ordered effects.
Before a synchronous native query, `flush_native_effects` invokes the actual
`native.execute_effects` adapter with the pending `[]HostEffect` batch. The
adapter executes the batch in order before acknowledging. This is a real
barrier: native layout, state and frame queries cannot run ahead of earlier
platform commands, arena scope changes, or native reference operations.
The constructor also flushes its registrations and initial commands before
mapping the native window. Bounds changes synchronously clear layout caches
and update the App window record before observers run. Focus changes finish
native composition before changing focus, then synchronize native focus
before subsequent window work.

The effect log remains available for inspection. `executed_effects` advances
only after acknowledgement. The request's `effect_start` and `effect_end`
properties identify stable positions in that App's effect stream. A native
adapter must either fail before applying a batch or remember the applied
prefix and deduplicate those positions on retry. A failed batch remains
pending; partial execution must not be silently replayed. Nested effect
flushing is rejected, so a reentrant OS callback cannot submit the same
in-flight batch twice. The host queues that callback until the current App
borrow ends. A host should flush remaining effects at its event-cycle boundary
even when no subsequent native query occurs.

`App.request` starts an asynchronous native operation. The host supplies
`HostReply` through `App.complete(id, reply)`. Pending input, prompt and timer
state advances only from actual completions. `task.cancel` records cancellation
locally, discards a supplied reply and rejects late completions. The native
executor must also stop the actual task. Subscription cancellation releases
the corresponding local callback owner.

## Construction and native window state

`Window.new` resolves the requested display, active-window placement and
fallback display before calculating cascade bounds. Explicit bounds do not
inherit an unrelated active display. Cascading preserves windowed, maximized
or fullscreen state, and independently handles horizontal and vertical
overflow against visible display bounds.

`platform.open_window` receives `NativeOpenWindow` and returns an available
`PlatformWindowSnapshot`. The snapshot supplies the actual native window ID,
display, atlas, frame waker, geometry, scale, appearance, visibility, activity,
hover state, mouse/modifier state, tab information and native capabilities.
The constructor creates the text system, two dispatch trees, layout engine,
gesture recognizer and optional profiler through their native contracts.
Platform callback registration precedes the initial frame-source wake.

The [constructor field record](window_constructor_fields.json) accounts for
all 76 source fields. Defaults such as 16-pixel rem size, unit opacity,
enabled focus, mouse modality and touch prediction remain explicit or typed
defaults. Platform and font/layout defaults are supplied by the native host.

`WindowOptions` preserves platform-specific values, including macOS tabbing
and display-P3 options. `WindowBackgroundAppearance` includes opaque,
transparent, blurred, Mica and Mica Alt. Native document state remains opaque
bytes. `set_input_region(None)` emits an explicit null reset; `Some([])` emits
an empty region. Cached window appearance, viewport and scale are distinct
from fresh native snapshot values. `debug_state` reports both when the source
does so.

## Reentrancy and native callback delivery

The native platform owns `PlatformCallbackIngress` separately from App. Call
`receive(event, draw_active_on_thread)` before borrowing App. A reentrant
frame request is skipped without entering App and preserves `force_render`
for the next request. Close and appearance callbacks enqueue safely while
native destruction or AppKit appearance changes may hold an App borrow.

Accessibility activation updates ingress state immediately and returns the
initial window-role tree. Activation, deactivation and action messages are
then delivered through their queue. The initial tree uses symbolic
AccessKit root constants, which the actual native adapter resolves. Draining
an older activation message does not overwrite a newer deactivation flag;
those messages request a fresh frame. Accessibility action handlers run in V
against the current node/listener state.

When the App borrow is available, the host delivers immediate events through
`platform_callback_event` and drains queued events through
`drain_platform_ingress`. Source input dispatch, active/hover/visibility
updates, control-hit testing, tabs, display changes and appearance observers
execute in V. Native-view focus and key callbacks receive mutable Window/App
access through the native window callback boundary.

Deferred operations share App's queue. `run_deferred` processes only the
leading batch for that window; the host then borrows the window identified by
the next queued operation. It must not skip ahead to a later window. Newly
queued work follows older work, and a failed appearance update logs its error
without losing later operations. Deferred action dispatch uses the focus ID
captured when dispatch was requested and resolves its node in the current
rendered frame at delivery.

## Frames, rendering and time

`App.now_ns` is the host's monotonic time sample, in nanoseconds. Frame pacing,
input-rate sustain, pending-key deadlines and animation epochs share that
clock. The host must not substitute wall-clock time or move it backwards.

Frame demand includes dirty state, forced rendering, callbacks, required
presentation, pending presentation, high-rate input and scene animations.
Inactive, low-power and thermal limits combine by the source's longest
applicable interval. Animation-only limits do not delay other demand.
Required presentation bypasses throttling. Idle ticks neither consume a
pacing slot nor wake a demand-driven frame source. A throttled forced render
remains forced on retry, and deferred force state is taken before short-circuit
OR so it cannot cause a redundant extra frame.

Next-frame callbacks are drained before execution. Rendering returns an owned
`ArenaClearNeeded` token; presentation and scene animation advancement finish
before that token clears the arena. Nested arena scopes restore the previous
UI-thread arena identity. Hosts interleaving Apps on one UI thread must carry
the same `ArenaRuntime` between them. Separate per-App current-thread pointers
would permit invalid nested drawing.

Rendering preserves ordered prepaint/paint state, focus-loss restoration,
tooltip placement, deferred draw rounds, cached frame ranges, input-handler
slots, keyed state and source-local pixel geometry. Native measurements,
atlas results, text styles and GPU realization are explicit services. Scene
and frame snapshots do not consume retained state. Getter phase assertions
remain active when `CoreHost.debug_assertions` is enabled.

## Integration limits

The combined repository example exercises the translated ownership and model
paths; it does not initialize an OS window or a renderer. The regression
fixtures supply explicit native replies and callbacks and verify the documented
control-flow and ownership boundaries. Source maps establish declaration
coverage, comment ledgers establish preservation, and ownership builds and
tests establish compilation and exercised behavior. They do not prove full
equivalence to native Zed across every platform or replace the missing native
services.
