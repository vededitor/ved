# GPUI window rendering and layout translation

This partition translates 106 production declarations from the pinned
`crates/gpui/src/window.rs` at revision
`1ee5d079e0c70319134f3579db345be210b808bb`. It covers lines 3537–5985 and
the three element-state helpers at 7962–7992. Four declarations guarded by
test-only configurations are deliberately excluded, including
`present_if_needed`, whose guard is `all(test, feature = "profiler")`.
The declaration map is `docs/window_render_map.json`; root-level metadata
and the comment ledger retain source provenance and exact comments.

## Logic executed in V

The V implementation owns the source control flow: scoped element IDs,
styles, rem sizes, masks, opacity, offsets, images, and tab groups; frame
construction and focus notifications; input-handler take/restore slots;
tooltip priority and placement; nested deferred rounds and stable priority
ordering; frame-cache index ranges and taken optional entries; state lookup,
ownership transfer, and keyed state observation; transaction rollback;
layout registration and measurement callbacks; hitboxes; all window-local
painting calculations and branches.

Geometry follows the pinned helpers: half-toward-zero logical pixel snapping,
nonzero stroke minimums, outward shadow coverage, half-open point containment,
clamped intersections, and the zero-width-or-zero-height test for raster bounds.
Image texture cropping uses ties-away-from-zero rounding, as the Rust image
path does. Border splitting retains the complete quad coordinate system for
gradient, corner, and dashed-border shaders. Underline exclusions are clipped,
sorted, and merged before visible spans are emitted.

Native entity, layout, font, raster, GPU, platform, style, profiler, and
accessibility implementations belong to sibling modules. They are explicit
boundaries here; the port does not create substitute glyph images, fake layout
metrics, successful native presents, or ready assets.

## Ownership and callback lifetime

Owning values implement `IClone` and cross a borrow boundary only through
explicit clones or value transfer. Geometry and numeric handles are plain
values. Retained map reads go through readonly getters, avoiding accidental
consumption by `-ownership`. `Frame` swaps transfer the ownership represented
by numeric callback IDs; cached optional handlers/listeners are taken in place
so their indices remain stable. Production old-frame cleanup uses
`clear_with_callbacks` to release surviving callback leases once.

`Scene` is an owning command stream containing primitives and layer markers.
It records clipping, cache replay, and animation descriptors locally. The
native scene adapter performs sibling-module batching and GPU order assignment
when realizing this stream. `present` serializes an explicit scene clone, so
successive presents and cached replay retain the original frame. A native draw
failure leaves `needs_present` set. An unsuccessful `draw` balances the App
arena scope, resets the draw phase, and leaves the window dirty for a retry.

The callback tables are actual callable V functions, not success flags or
deferred descriptions of source closures:

| Registry | Required operation |
| --- | --- |
| `RenderHost.elements` | Native element request-layout, layout-as-root, prepaint-as-root, prepaint, and paint with mutable `Window` and `App`. |
| `RenderHost.tooltip_callbacks` | Evaluate visibility and update the tooltip's live state. |
| `RenderHost.layout_compute` | Execute native layout while invoking registered V measurements with the same mutable window and app. |
| `RenderState.layout_measures` | Preserve a measurement key, key-reuse function, and callable measurement for the native node's lifetime. |
| `RenderHost.input_handler_accepts` | Query the real input handler with mutable window and app before installation. |
| `RenderHost.create_state_entity` | Implement native `App::new`, invoking `StateInitializer` with a real `StateInitContext` containing its entity ID and native context payload. |

The native layout engine receives a `measure_callback_id` with each measured
request. It invokes `Window.measure_layout`, `Window.reuse_layout_measure`, and
`Window.release_layout_measure` at the corresponding lifecycle points. The
unkeyed variant always rejects reuse. The keyed convenience variant compares
the complete typed key. Their simple callbacks receive neither the erased key
nor the final-measurement flag, matching the source wrapper closures. The
general keyed variant receives both. `compute_layout` explicitly marks the
layout engine taken until the native callback returns, preserving the source's
exclusive borrow.

Native element callback registrations must be released with their native
element/arena lifetime. Reusable frame state owns entity/native handles through
the supplied native entity registry. Old-frame cleanup emits the matching native
box destructor or entity release. `EntityValue.retain` and `release` implement
explicit Arc ownership; `clone()` creates a nonowning transport snapshot. A
caller releases each owned entity returned by `use_keyed_state`/`use_state`. `observe_keyed_state` registers a detached
native observation; the host calls `App.keyed_state_changed`, whose V loop
notifies the corresponding view. `use_state` takes an explicit `CodeLocation`,
because V has no Rust `track_caller` attribute.

## Native request and response protocol

Synchronous `App.native_call`/`native_value` calls require an installed handler.
Missing handlers, explicit failures, and cancellation return an error. Typed
JSON payload records in the implementation specify the request and response
shape. Ordered effects represent external void operations. Before a native query,
`App.native_call` sends pending effects through `native.execute_effects` and
requires an actual acknowledgement. A guarded flush prevents recursive replay;
failed effects remain pending rather than allowing the dependent query to run.

| Native family | Values and completion |
| --- | --- |
| `view.into_any_element` | Returns `NativeElement` and installs its real lifecycle callbacks in `RenderHost.elements`. |
| `layout_engine.*` | Receives scope identity, full native style, rem size, scale, children, and measurement registration. Bounds and IDs are actual native results. |
| `window_text_system.*` | Returns opaque layout indices and executes replay/truncate/frame-finalization. Rollback waits for actual truncate completion. |
| `sprite_atlas.lookup` / `insert` / `remove` | Uses `NativeAtlasKey` and actual `AtlasTile` values. A known cache miss executes the translated rasterization closure, then native insertion. |
| `text_system.*` | Returns actual font modes, dilation, raster bounds, and raster bytes. Cheap subpixel support is checked before background appearance and font-mode queries. |
| `svg_renderer.render_alpha_mask` | Returns `NativeSvgRasterResult`; a known `None` inserts no primitive. |
| `painted_path.new` | Constructs the native path geometry from its complete payload, scale, mask, and opacity-adjusted background. |
| `platform_window.prepare_frame` / `take_input_handler` / `set_input_handler` / `draw` | Require actual native results or successful completion. A queued request alone never marks a frame presented. |
| `asset_entry.use_by` / `app.fetch_asset` | Return `AssetResult` with optional output and pending ID. The external asset entry owns shared in-flight loading and view notification. |
| `a11y.begin_frame` / `end_frame` | Return `NativeA11yFrameResult` containing the actual `A11yState` snapshot; the end result also contains tree-update payload and node count. Listener leases are reconciled before replacement. |
| Profiler/debug-overlay operations | Preserve feature gating, timestamps, invalidation data, phase durations, and actual histogram/overlay results. |

The text/SVG backend supplies its actual subpixel variant counts and SVG
smoothing scale in `RenderHost`. Missing constants are reported instead of
silently inventing rendering parameters. Text rendering preference is the
canonical `CoreHost.text_rendering_mode` enum, reflecting the source's shared
App preference cell. Apple surface painting retains the source's macOS/iOS
platform gate and uses a native retained image-buffer handle.

## Verification

`gpuiwindow/render_focused_test.v` exercises geometry and exclusions; border
strip coverage and image cropping; rasterization only after a native atlas miss;
nested deferred rounds and stable recorded ranges; state movement between
frames and error cleanup; keyed initialization in a native entity context;
draw/paint sequencing and input-handler slot preservation; retained scenes
across repeated presents; and missing/failed native completion. These tests
use actual callable fixtures and reject unexpected native requests. They run
with `-ownership -enable-globals -nocache -no-parallel` and compile to native code.
They validate the translated logic and adapter protocol, not an installed Zed
GPU backend or a complete desktop application.
