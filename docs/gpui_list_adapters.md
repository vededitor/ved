# GPUI variable-height list translation

This module translates rank 60, [`crates/gpui/src/elements/list.rs`](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/gpui/src/elements/list.rs), at Zed commit `1ee5d079e0c70319134f3579db345be210b808bb`. The source is Apache-2.0. All 75 production function bodies in lines 1–1747 are implemented, including their closures and seven macros. All 184 production comments are retained in the indexed V comment ledger. The trailing Rust inline tests, lines 1748–3884, are outside the production translation; the V behavior suite tests the translated implementation directly.

`gpuilist` implements variable-height virtualization, overdraw measurement, persistent list-state ownership, layout inference, item insertion/removal, remeasurement anchors, tail following, scrollbar offsets, focused-item retention, prepaint autoscroll retries, painting, and deferred wheel handling. It compiles on Linux with the unmodified pinned V ownership compiler. Attaching it to an actual GPUI window still requires the host functions described here; the headless regression host supplies concrete rendering behavior and tracks actual resource leases.

## Ownership and API

All operational entry points are ordinary functions. Read operations take `&ListState`; state mutations also take a shared state handle and apply the same interior mutability contract as Rust's `Rc<RefCell<StateInner>>`. The Arc-owned core contains synchronized storage and a dynamic borrow guard. The guard rejects reentry before acquiring the storage lock, matching the source's RefCell failure when a callback reenters an already mutably borrowed list. It does not silently defer a mutation or deadlock on a recursive lock. Use these APIs on the host UI executor; Arc's reference-counting safety does not make native UI callbacks thread independent.

`list(state, renderer)`, `with_sizing_behavior(list, behavior)`, `measure_all(state)` and `with_uniform_item_height(state, height)` consume their owning input. Clone a shared `ListState` explicitly with `clone_state` when the caller must retain a handle. `splice_focusable` consumes a `FocusItems` collection containing zero-or-one `FocusHandle` owners per `FocusEntry`. The aggregate boundary ensures the pinned compiler destroys the consumed iterator payload after cloning the retained handles into the immutable item tree. `focus_entry(handle)` consumes one focus handle. Missing focus handles use an empty entry.

`HostResource` is an Arc owner of a host lease. Construct it with `new_host_resource(id, release)` only after acquiring the corresponding native lease. Its `release` callback runs once when the final strong owner disappears. Explicit clones retain the shared lease; `WeakResource` and `WeakListState` use real `sync.arc.Weak` upgrades. Numeric IDs are only lookup keys and never substitute for ownership. An `Element`, `RenderItem`, `ScrollHandler`, `ItemReadiness` or `FocusHandle` carries an owning resource along with a typed callback. A callback must use the supplied borrowed resource during invocation and explicitly clone it if the host retains it afterwards.

`style(mut list, refine)` invokes a synchronous mutable callback on the actual `StyleRefinement` field. This implements Rust's `Styled::style` mutation without exporting an escaping mutable reference that the pinned ownership compiler cannot enforce reliably.

## Required external host functions

Every callback in `HostHooks`, every renderer callback and every element callback is required. There are no successful default placeholders for native rendering work.

| Boundary | Host responsibility | Logic retained in this module |
| --- | --- | --- |
| `resolve_style` | Resolve the default style and the complete native refinement represented by its optional attachment; honor the supplied initial overflow setting before applying the refinement. | The source chooses scroll overflow for inferred sizing, uses the resolved padding/border fields, and passes the complete resolved style to layout. |
| `push_text_style` / `pop_text_style` | Establish and restore the text style context, including inheritance from the surrounding native element. | Each request-layout branch brackets its work with the same text-style lifetime as the source closure. |
| `request_layout` | Allocate a native layout node and retain any native style data it needs. With a `MeasureLayout` value, retain that Copy capture and invoke `measure_layout` when the layout engine measures the node. | The inferred width/height closure is implemented by `measure_layout`, including known-width priority, intrinsic width and the definite-height cap. Known height is deliberately ignored, as in the source. |
| `insert_hitbox` / `should_handle_scroll` | Create a normal hitbox and decide whether that hitbox should handle this event, including actual pointer and native scroll-routing state. | The listener captures the hitbox, view, viewport height and initial scroll anchor and tests bubble phase before updating state. |
| Content-mask hooks | Apply and restore the supplied clipping bounds to native drawing. | Prepaint clips each child; paint clips the complete list. |
| Transaction hooks | Snapshot native prepaint bookkeeping and commit or roll it back. A rollback must truncate hitboxes, tooltips, deferred draws, dispatch-tree registrations, accessed element state and line-layout records, matching pinned `Window::transact`. | The module prepaints once to discover a child autoscroll request, rolls back that attempt, adjusts the anchor and retries once with autoscroll disabled. |
| `RenderItem.call` | Create an owning element for an index using the current window/app context. | The module decides which visible, overdraw, provisional, backfilled and focused items need rendering. |
| Element layout/prepaint/paint | Perform the actual native element operation. The layout callback receives the exact available-space mode. | The module controls measurement, size caching, positions, clipping, resource retention and release. |
| Focus and readiness callbacks | Query actual native focus containment and whether an item's measured height is authoritative. | Focus-summary pruning, retaining an off-screen focused element, pending anchors and provisional layout behavior remain local. |
| App notification | Notify the captured native view after an accepted scroll. | Event payload, notification timing, follow-state changes and scroll clamping remain local. |

The `attachment` and `text_style` owner arrays retain opaque external objects. `resolve_basic_style` is a concrete implementation for hosts that use only the represented padding, border, overflow and text-style fields. A complete GPUI attachment must refine any additional native style fields itself and pass them onward through the attachment owner; the list never discards that owner.

Padding uses `Length` values with pixels, rems and fractions. Borders use `AbsoluteLength` values with pixels and rems. Insets use horizontal parent size for horizontal fractions and vertical size for vertical fractions. `Pixels` behavior is represented by `f32`, including the pinned total-order fallback for NaNs. Fractional-anchor clamping and scroll-delta coalescing use the source's separate `f32` rules, preserving NaNs where Rust does.

## Frame and event integration

Create `Window` and `App` using acquired host owners and all required callbacks. Build the list, request layout, call `prepaint` with its resolved bounds, then call `paint` with that returned owning `ListPrepaintState`. Dropping the prepaint state releases its elements. Measurement-only overdraw elements are consumed immediately, and temporary inferred-layout elements are released when their size summary is produced.

The `Window` owns a frame's mouse listeners. `paint` registers the list listener before painting children. Child elements can register a `ChildScrollHandler`; `dispatch_scroll` runs bubble listeners in reverse registration order and observes `App.propagation_stopped`. This preserves the source's child-first scroll behavior. It also preserves the mutable coalesced delta captured by each source closure, including sign changes and switching between line and pixel units. It applies that coalesced delta to the captured frame anchor, rather than repeatedly adding it to the newly updated anchor.

Call `clear_mouse_listeners` when the native frame's registrations expire. Each list listener retains a strong `ListState` owner until it is cleared. Thus a deferred event may still operate after the `List` object itself was destroyed, exactly as the Rust move closure may. The host must retain the `Window` and `App` context until dispatch completes. No native callback or element may outlive its required host lease.

The local transaction wrapper manages the source's returned success/retry decision. The host owns its native rollback data. A host callback that cannot perform a required operation must report its failure through its host's failure mechanism; these synchronous, infallible source APIs must not manufacture success. The fixture host implements rollback of its prepaint log and validates the commit/rollback sequence.

## Aggregate tree and precision

The source's generic `SumTree` is represented by an immutable Arc-owned sequence plus a real 12-way summary tree. This is the branching factor of the pinned production `sum_tree` implementation. Each summary records item count, measured/unmeasured counts, accumulated height, focus-handle presence and unknown-height presence. Count and height seeks descend the summary tree with the source's left/right boundary rules. Forward height seeks retain the starting cursor index; zero-height entries are not skipped incorrectly by an unrestricted backward search. Focus lookup skips subtrees whose summary has no focus handles.

A snapshot is O(1) and keeps the original item/focus owners alive. Summary lookup is O(1), count/height seeking is O(log n), and focused lookup uses summary pruning. Structural mutations rebuild the immutable sequence in O(n), retaining focus handles explicitly. Upstream can reuse persistent tree paths; this translation does not claim the same mutation complexity. Rebuilt summaries use the pinned `from_iter` grouping. Because upstream append/slice may produce different legal B-tree shapes, pathological non-associative floating-point sums can round differently after structural changes. This is a documented adapter representation limit, not a replacement of list behavior with guessed heights or linear pixel searching.

## Deliberate source details

The implementation preserves details that can look surprising in isolation:

- The scroll handler receives a visible range calculated from the incoming frame anchor and a count equal to the total item count.
- The scrollbar's `max_scroll_offset` omits padding; wheel scrolling, drag positioning and `is_scrolled_to_end` include vertical padding.
- A drag freezes the content height at its start. Reaching that frozen end can resume following the live tail after content grows.
- A provisional upward backfill is measured and cached, but its visible elements are discarded when retaining the original anchor is necessary.
- Inferred first layout uses overdraw as its provisional viewport height and still applies the additional overdraw budget.
- The source does not update maximum inferred width from upward backfill or leading-overdraw measurements.
- Item bounds omit a separate padding-top addition, and visible ranges retain the source's `Bias::Left` endpoint behavior, including empty/end cases.

See the source map and compiler notes for exact function mapping, ownership lowerings and validation commands.

## Reproduce the validation

Use the pinned ownership driver as `V_COMPILER`; set `TMPDIR` to a writable location with room for the generated C and sanitizer binary.

```sh
V_COMPILER=../v/v_ownership bash scripts/test_gpuilist.sh
V_COMPILER=../v/v_ownership bash scripts/sanitize_ranks_56_58_60.sh gpuilist
../v/v_ownership -ownership -enable-globals -nocache -no-parallel \
  -no-skip-unused -shared -path "$PWD|@vlib|@vmodules" \
  -o build/gpuilist/final_library.so gpuilist
../v/v_ownership -ownership -enable-globals -nocache -no-parallel \
  -path "$PWD|@vlib|@vmodules" -o build/gpuilist/example examples/gpuilist
build/gpuilist/example
../v/v fmt -verify gpuilist examples/gpuilist
python3 scripts/record_gpui_list_translation.py ../upstream/crates/gpui/src/elements/list.rs
```

The recorded final run passes **22 behavior scenarios, seven exact-line rejected ownership misuses, one native ownership positive control, and all 22 scenarios under AddressSanitizer**. All **98 mapped V symbols** are present in the complete native library. `gpui_list_validation.json` records the source hashes, test names and log paths; `gpui_list_ownership_validation.json` records the actual diagnostic lines and native positive-control exits. The standalone example reports ten items, a splice-preserved anchor of `4 + 15px`, and active tail following.
