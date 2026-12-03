# GPUI div translation and dependency boundaries

Source: `crates/gpui/src/elements/div.rs` at
`1ee5d079e0c70319134f3579db345be210b808bb` (rank 37). The 4,538
production lines contain 210 function bodies and one trait declaration. The
1,327-line inline test module is outside the translation scope specified in
`top 200.txt`. The port and its preserved comments retain the upstream
Apache-2.0 license.

## Executed logic

`Interactivity` registers mouse, keyboard, action, drag, drop, focus, hover,
tooltip and accessibility handlers. `FrameListener` is a defunctionalized
Rust closure: its enum selects an implemented handler and its owned fields
retain exactly the state that handler needs. The window adapter dispatches
mouse capture in insertion order and mouse bubble in reverse order. Keyboard
handlers retain insertion order within each node, with the native dispatch
path reversed only for the bubble phase. Actions stop propagation by default
in the bubble phase; capture-only handlers explicitly propagate that phase. Click capture clears
pending mouse state before bubble handlers can stop propagation. Keyboard
activation uses the focus generation, including the focus-away-and-back case.

`Div` requests child layout, collects content bounds, updates scroll anchors,
clamps scrolling, runs the configured prepaint order, invokes the child-bounds
listener, and paints children inside the inherited image/style scopes.
`Interactivity` composes base, focus, hover, drag and active styles in source
order. `ScrollHandle` implements the source binary searches and all scroll
strategies. The original empty child-bounds listener result when a tracked
scroll handle collects bounds is preserved.

The tooltip state machine has empty, waiting-for-show, visible and
waiting-for-hide states. Timers use weak owners and a generation token.
Cancellation destroys pending builder captures immediately; stale queue
entries retain only a weak allocation and scalar deadline metadata. Hoverable
tooltips delay hiding for 500 ms, and reentry cancels that delay. Long press
shows immediately and holds visibility until the gesture ends or is cancelled.
The host calls `advance_time` and `prepaint_tooltips` from its executor and
window prepaint hooks. The absolute-bounds occlusion limitation documented by
upstream remains documented beside the corresponding implementation.

## Ownership and API adaptation

Compile with **`v -ownership -W`**. Warnings are errors so installing an unsafe static trampoline requires an explicit `unsafe` block. Owning element builders consume and return the
element. `Stateful[E]` delegates the source traits to its element with V generic
methods. `Div.id` is the consuming builder, while the source `Element::id`
getter is named `element_id` to avoid V method-name overloading. The synthetic
accessibility child builder is `with_synthetic_children`; its execution hook
keeps the name `a11y_synthetic_children`.

`Resource` is an `Arc` owner of one native/user environment and its release
function. `Callback` owns that resource, and cloning a callback retains the
same environment rather than copying its native value. Raw function-pointer
installation is an explicitly unsafe, static-trampoline boundary: callers must
pass a named or noncapturing function and put every retained native reference
inside the supplied owning resource. A borrowed V closure must not be passed
as a static trampoline. This prevents accidental retention of stack references
behind erased Rust `dyn Fn`/`dyn Any` adapters.

`Value` carries the host's type identifier together with an owning resource.
Runtime drag/drop checks compare this identifier before dispatch. DragMoveEvent
getters return an explicit shared owner instead of an erased reference that
could outlive its source. `FocusHandle`, scroll handles, anchors, per-element
interaction state and tooltip cells use explicit `Arc` clones. Shared mutable
state is accessed only inside lock scopes. No mutable pointer to a shared
cell is exported.

Rust optional owning fields use zero-or-one arrays where convenient, allowing
ownership transfer through `pop`/`pop_left`. Short-lived owning aggregates and
returned callback responses remain tracked by V's ownership compiler. Small
geometry, enums and numeric state remain copyable. Public `style` and `interactivity` reads return independent owned snapshots.
Mutations use consuming builders, `set_style`, or a synchronous
`update_interactivity` callback. Reference-returning mutation helpers are
private and used only within the owning builder call. This avoids exposing
returned-field references across the known ownership-checker gap.

Explicit `drop_owned` scope guards release temporary callback results, drag
events and upgraded weak owners even on branches where this compiler omits
implicit local cleanup. Custom destructors release their owned array contents
and backing storage. The native release hook is a separate scalar owner so
ordinary generated cleanup also destroys each resource's text and byte buffers.
The pinned V compiler does not reclaim the internal allocation that backs a
`shared` field. This remaining runtime allocation limitation affects the small
shared state wrappers; it does not retain their native callback/view owners or
their explicitly destroyed arrays. No compiler patch or manual wrapper free is
used to hide that limitation.

Immediate style factory closures are evaluated against `StyleRefinement{}` by
the caller, and their produced refinement is moved into the builder. Key
context conversion is an explicit `KeyContextInput`: successful validated
context text is stored; a conversion error is logged without replacing the
existing context. The synchronous layout/prepaint closures become explicit
style/prepaint results consumed immediately by Div's corresponding pipeline.

## Typed placeholders for external modules

| Rust dependency | V boundary and required behavior |
| --- | --- |
| GPUI/Taffy layout engine | `Window.layout_adapter` receives a `request_layout` event containing owned style and child layout IDs; it returns `CallbackResult.layout_id` and supplies child `layout_bounds`. Missing layout results fail explicitly. |
| Child `AnyElement` | `NativeElement.callback` handles `child_layout`, `child_prepaint` and `child_paint`; its resource owns native child state. |
| Style painter and text system | `Window.paint_adapter` and `debug_adapter`; paint records preserve bounds, computed styles, clipping and opacity for inspection. Unavailable debug shaping skips its decoration, as a failed source shaping result does. |
| Arbitrary user views, drag values and image caches | Owned `Resource` values and `Value.type_id`; view construction and image-cache provision return zero or one resource through a callback response. |
| Native accessibility | `A11yNode`, action records and focus maps; the host translates these typed values to AccessKit. |
| Executor tasks and window lifecycle | `begin_frame`, `finish_frame`, `dispatch`, `advance_time`, `set_tooltip_bounds` and `prepaint_tooltips` supply frame/input/timer boundaries. |
| Element arena / stacker optimization | `InteractivityBox` owns a one-element array, preserving the inexpensive moved header and safe lifetime. Native arena allocation and stack-safe native child recursion are deferred to the host. |

Debug/inspector callers use `div_at` or `Interactivity.at` with a supplied
`SourceLocation`. The native adapter replaces Rust’s caller-location intrinsic;
release/no-location callers use `div` or `Interactivity.new`.

The adapter's known style fields are evaluated in V. Additional native style
properties remain in the owned `extra` map and are passed to the layout and
paint adapters. This module does not claim that placeholder adapters implement
a native GPU, text shaper, window, or the complete Zed application.

## Validation

`python3 scripts/audit_ranks_35_37_73.py /path/to/pinned/zed --rank 37`
verifies source identity, function coverage, 688 original and adapted comment
entries, macros, closures and derives. A declaration audit establishes coverage,
not behavioral equivalence.

`V_COMPILER=/path/to/v_ownership python3 scripts/check_gpui_div_ownership.py`
compiles every declaration with `-no-skip-unused -shared`, instantiates all 88
`Stateful[Div]` builders in the native harness build, executes the behavioral
harness in `examples/gpui_div`, and verifies moved-value and live direct-borrow rejection diagnostics. The generated validation JSON records the actual
compiler hash, commands and observed outcomes; a build success alone is not
recorded as a running native Zed UI.
