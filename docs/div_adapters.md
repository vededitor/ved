# GPUI Div translation

This module translates rank 37, `crates/gpui/src/elements/div.rs`, at
`zed-industries/zed@1ee5d079e0c70319134f3579db345be210b808bb`.
The source file has 5,865 lines; its production prefix ends at line 4,538.
The trailing test module and the test-support-only `debug_selector` variant
are excluded. The production no-op variant remains. The inventory records
209 production function bodies and one interface declaration.
All 688 comments in the prefix are retained with source-line markers in
`gpuidiv/source_comments.v`; adapted comments also accompany the implementation.

## Module layout

| File | Responsibility |
| --- | --- |
| `types.v` | Owned callback, resource, element and state types; native service contracts |
| `ownership.v` | Explicit Arc cloning, weak tooltip owners, resource destruction, groups |
| `listener_builders.v` | Interactivity registration predicates and callback ownership |
| `builders.v`, `stateful.v` | Consuming fluent builders and Stateful forwarding |
| `style.v` | Refinement precedence, drag predicates, hitbox decisions, accessibility |
| `layout.v`, `paint.v` | Layout, prepaint and paint order, scopes, children and registration |
| `events.v` | Original callback registration order, propagation, clicks, drag and hover |
| `tooltip.v` | Weak timer continuations, hoverable tooltips, touch lifetime and cancellation |
| `geometry_scroll.v` | ScrollHandle, ScrollAnchor, current-frame clamping, gesture filtering |

The function map links each production Rust body to executable V symbols.
Forwarding bodies and the two conditional constructors intentionally share
implementation where their behavior is identical.

## Ownership correspondence

Build with `v -ownership`. Ordinary string and array fields are inferred as
owners; explicit `Owned` markers also make scalar/native handle wrappers
noncopyable. Fluent Div/Stateful receivers consume the prior builder.
Inspection methods use `&T`; mutation uses exclusive `mut` parameters.

Rust `Rc<RefCell<T>>` state is represented by an `arc.Arc` owning a
private heap cell with ordinary data and a separately allocated `sync.RwMutex`. Cloning ScrollHandle, ScrollAnchor or ElementState
increments the reference count and shares the same mutable data. It does not
copy a snapshot. Immutable snapshots are limited to copyable event/geometry
values and are used only to end a lock before invoking callbacks.

Native resources use `HostResource`, whose final strong owner calls the
provided release function exactly once. Closures are represented by typed
function pointers plus an owned resource lease for the captured environment.
The function pointer receives its environment and event arguments by borrow.
Callback registration retains that environment until the owning frame releases
the registration. Replacing a registration releases its previous environment.

Tooltip timers contain a `WeakTooltipState`; a timer cannot keep its own
tooltip alive. Pending mouse state is retained separately and has no back
reference to the tooltip. Timer generations reject stale completions.
Dropping the last tooltip owner releases its pending timer, view and mouse-state
leases. Native timer lease destruction must cancel the corresponding scheduled
callback. Custom Drop methods release their owning fields explicitly; each final-owner destructor cleans the cell's ordinary data with `drop_owned`,
destroys and frees the mutex, and frees the cell. Borrowed private cell accessors
are tied to their public owner, and each use has a lexical lock/unlock scope.
This does not rely on V's hidden `shared` wrapper allocations being reclaimed.

## Native and sibling contracts

The source relies on the rest of GPUI, platform widgets, layout, text shaping,
image caches, the event loop and AccessKit. These dependencies are explicit
required fields in `NativeHooks` or typed callback wrappers. They are the
placeholders for missing modules; there is no default successful implementation
that conceals an absent backend.

The host supplies:

- Resource creation/release, focus handles, focus queries and focus changes.
- Layout requests and child layout bounds.
- Hitbox insertion, hover queries, scroll hit testing and cursor/window-control APIs.
- Native text/style/content-mask/image-cache/opacity/tab-group scopes.
- Native style padding conversion and overflow masks, including rem and percentage
  lengths. The V layer preserves refinement order and performs Div's own clamping.
- Accessibility focus, active descendants, author properties, actions and synthetic nodes.
- Tooltip installation and timer scheduling, next-frame scroll anchors and deferred hover.
- Optional inspector state, text shaping/painting and source-location reporting.

A style refinement can retain opaque native style fragments, while the typed
fields expose the properties Div itself examines. All native style fragments
follow the same ownership rules as other resources.

A host maintains the optional per-element `ElementState` associated with the
global element ID and passes zero or one state to layout/prepaint/paint.
This corresponds to Window's external `with_optional_element_state` service.
A frame owns its `PaintedBindings`. The host releases the previous frame's
bindings when replacing that frame.

Native adapters set input modality, mouse position, focus generation,
default-prevention state and the current view on Window. They reset propagation
at the beginning of each independent native event, then dispatch capture along
the native element path and bubble in the reverse path while propagation remains
enabled. Within each element, mouse capture runs registrations in insertion
order and mouse bubble runs them in reverse order. Keyboard listeners retain
insertion order within a node in both phases, matching GPUI Window.
Modifiers-changed notifications are delivered once per native notification.
A stopped original closure suppresses subsequent independent registrations.
The array of click callbacks remains one original closure, so those callbacks all
run even if one stops propagation.

`Event.payload_id` is a borrowed native payload identifier. It is valid during
the listener call and must not be retained as an unowned pointer. Retain an
explicit HostResource lease if the native payload must outlive the call.
Drag type identifiers must match the registered type; dragged values and views
remain owned by ActiveDrag.

Timer scheduling consumes a TooltipTimer and returns the cancellation lease.
Once the timer fires, the host calls `TooltipTimer.complete` on the UI thread.
The same pattern applies to `DeferredHover.complete` and
`ScrollAnchor.apply_next_frame`. The scheduler must not invoke a newly
scheduled timer synchronously before returning its lease.

## Representation adaptations

V owns the Interactivity value directly. Rust's arena-versus-heap allocation
optimization is folded into that V storage representation; no arena pointer or
borrow is allowed to escape. Element lifecycle and callback ownership remain
explicit. The native element facade stores external request/prepaint state in
its owning resource, providing one uniform layout-state contract to Stateful.

The source's automatic debug caller location is accepted explicitly through
`div_at` and `new_interactivity_at`. The parameterless forms use no location.
Inspector state and debug rendering remain native contracts.

`key_context` accepts a prevalidated context. `try_key_context` retains the
fallible conversion path: successful parsing replaces the context, and a parse
error is reported without replacing the prior context.

`OngoingScroll::filter_at` is a small supporting translation from
`crates/gpui/src/gestures.rs` at the same source pin. It retains the 28 ms
gesture separation, 1.9 direction-unlock ratio, six-pixel threshold and touch
phase behavior. Native events may supply a monotonic millisecond timestamp;
otherwise the V monotonic clock is used.

## Verification

The build should compile every production body with:

```sh
v -ownership -gc none -cc gcc -enable-globals -nocache -no-parallel -no-skip-unused -shared gpuidiv
```

`behavior_test.v` instantiates Stateful[Div] fluent builders and the generic
layout/prepaint/paint forwarding paths. Its focused cases cover shared scroll
identity, pending requests before the first frame, oversized children, top
alignment, snapped padding, gesture direction changes, callback resource
retention, weak tooltip expiration, prompt suppression, mouse phase ordering,
propagation cancellation, keyboard focus-generation protection and long-press
tooltip lifetime.

`scripts/check_gpuidiv_ownership.py` requires moved-value, live-borrow and
escaping-local-reference and private cell-lifetime fixtures to fail at their marked lines, then compiles
and runs a positive control. The positive control checks shared handle identity
and exactly-once resource release and rejects runtime diagnostics even when a
process exits successfully.

These checks validate the V logic and adapter contracts. A live GPUI platform
backend is still supplied by the host.
