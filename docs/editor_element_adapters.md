# Editor element host adapters

`editorelement` translates the production portion of Zed's editor element into
V with ownership checking. The module implements the element lifecycle, layout
decisions, text processing, geometry, paint ordering and retained callbacks.
The host supplies the surrounding editor/display-map state and executes the
native GUI, text-system, task and sibling-module operations described here.

## Source and translation scope

The source is the seventh entry in `top 200.txt`. The exact provenance is recorded
in [editor_element_upstream.json](editor_element_upstream.json).

| Item | Pinned value |
| --- | --- |
| Repository | <https://github.com/zed-industries/zed> |
| Commit | `1ee5d079e0c70319134f3579db345be210b808bb` |
| Source | `crates/editor/src/element.rs` |
| Git blob SHA | `26f4c90cd8bfd6852100f6923c7e3aed1db89727` |
| SHA-256 | `47a2c4a49dff50193bd1298c593f63463fe28f75840fc3d69c0f2522f94d9de5` |
| Complete source file | 586,974 bytes; 14,365 lines |
| Production prefix | 473,022 bytes; 11,440 lines |
| Production inventory | 168 function entries; 262 comment entries |
| License | GPL-3.0-or-later |

The inline Rust test module is outside this production scope. The function
inventory is in
[editor_element_source_inventory.json](editor_element_source_inventory.json).
The comment ledger is in
[editor_element_comment_preservation.json](editor_element_comment_preservation.json),
with the preserved source comments in
[source_comments.v](../editorelement/source_comments.v). The
[complete translation map](editor_element_translation_map.json) identifies all
168 entries and their V symbols; the core, layout, text and geometry mapping
files retain the corresponding implementation groups. The source pin can be inspected directly at
[the upstream element](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/editor/src/element.rs).

## Runtime objects and supplied state

Keep one `ElementContext` associated with the native editor and its ongoing
requests. `EditorElement.editor_id` and `ElementContext.editor.id` must identify
the same editor. A minimap also has a distinct parent editor and a distinct
minimap editor identity; those identities are used by different operations.

| Contract | Host responsibility |
| --- | --- |
| `EditorState` | Supply mode, focus handle, liveness, singleton/read-only state, action availability, selection-parent identity, scroll requests and other current editor predicates. Preserve its retained bindings, action continuations and geometry between the relevant calls. |
| `FrameHost` / `FrameSnapshot` | Supply coherent display rows, maximum/longest row, current scroll position, gutter dimensions, highlights, native selection-anchor conversions, syntax chunks, diagnostic projections and results of sticky-header, prediction and mouse-menu queries. |
| `LayoutHost` | Supply selection/collaboration queries, cursor graphemes and animation results, row metadata, folds, hunks, block inputs, blame entries, native control trees and popover state. Local layout functions perform the filtering and placement. |
| `TextHost` | Supply exact native shaping, renderer, underline-bounds and contrast results, and consume typed native paint requests. |
| `GeometryHost` | Supply scrollbar/minimap settings, active editor and drag state, native hovered-hitbox IDs, document-wide cursor/marker inputs and the state retained by marker jobs and mouse callbacks. |
| `ElementContext` environment | Supply font metrics, theme colors, layout theme, geometry palette, positive device scale, rem size, viewport bounds, current content mask, pointer position and modifiers. |

`FrameSnapshot.rows` is indexed by absolute display row. Full prepaint derives
the visible `LayoutHost.rows` slice from it. Chunk arrays must correspond to the
requested row interval and syntax/diagnostic flags. Supply the longest-row
chunks separately, and keep all these inputs consistent after wrapping, folding
or block-height changes. Optional native results distinguish absence of a
feature from a result that still needs to be obtained; enabling a feature does
not manufacture its native element or editor query result.

Display columns, text-run lengths, glyph indices and diagnostic byte offsets
use UTF-8 byte coordinates. `ScrollPoint` retains `f64` fractional positions;
`PixelPoint` and `PixelSize` use `f32` logical pixels. Preserve the supplied
native metrics and the module's conversion order, especially when large display
rows are reduced by the scroll offset.

`PositionSnapshot.line_lengths`, `clips` and `inlay_spans` are the display-map
adapter. Supply `PointClip` exceptions for folds, expanded tabs, multibyte glyph
interiors and inlays, including the applicable inlay bias. Ordinary points are
clamped to the supplied line lengths. These contracts do not reconstruct a
buffer-to-display mapping from text alone. Point-diagnostic inputs similarly
carry the native excerpt, anchor, deleted-range and projection results; the
translated diagnostic code applies its own admission, deduplication and severity
rules to them.

The canonical structures are in [types.v](../editorelement/types.v),
[frame_types.v](../editorelement/frame_types.v),
[layout_types.v](../editorelement/layout_types.v),
[text_types.v](../editorelement/text_types.v) and
[geometry_types.v](../editorelement/geometry_types.v).

## Ownership and request identity

Build the module with V's `-ownership` mode. `EditorElement.new` has a compile
guard requiring it. The repository's validation also uses `-enable-globals` and
`-nocache`; compiler and build details belong to the repository validation
documentation.

Owning arrays, maps, strings, optional elements and captured snapshots are held
in `implements IClone` records. Read-only helpers borrow records; retained
callbacks and asynchronous jobs explicitly clone the values they must keep.
`mut` receivers are used where the source changes state or consumes an element.
The host should preserve those distinctions when connecting native handles.

There are intentional consumptions. `LineWithInvisibles.prepaint` takes native
replacement elements out of their fragments and places them in the frame's
element list. Prepainting the same fragment again is an error. Painting also
takes per-frame scrollbar/minimap layouts and some optional elements, while
retaining separate callback snapshots. Obtain a fresh prepaint result for the
next frame; do not reuse a consumed layout as a reusable render template.

`ElementContext.emit` allocates a monotonically increasing ID and appends an
owned `HostEffect`. `PaintCommand.request_id` associates drawing with a typed
native paint record where necessary. IDs are local to the originating context:
route a reply to that context and editor, preserve the ID, and consume requests
once. An emitted request records work to perform; it does not report that the
external operation succeeded. Avoid replaying state mutations merely because a
candidate frame must be rebuilt.

## Frame lifecycle and retries

The normal integration path is `request_layout`, `prepaint`, then `paint`.

1. Refresh the native input snapshots and call `EditorElement.request_layout`.
   Honor `window.request_layout` or `window.request_measured_layout`. For the
   measured callback, call `compute_auto_height_layout` with the native known
   dimensions and available width. It returns no size until a definite width
   and the required metrics/state are available.
2. Call `prepaint(bounds, mut request.state, mut cx)` using the same request
   state for its recursive attempts. The guard restores its depth on every
   return. The default maximum depth is five.
3. Service missing native data and state-update requests. Rebuild after their
   real results are installed. Keep candidate draw commands and listeners
   separate from the last published frame.
4. Call `paint(mut layout, mut cx)` only for a layout whose `ready` field is
   true. Check `layout.ready` again afterwards before publishing the candidate
   frame, its deferred draws and its event listeners.
5. Retain the accepted frame's `PositionMap` and callback state for events.
   Deliver completions for native paints and tasks through the methods below.

At the start of a top-level prepaint, the module resets
`frame.request_pending`, `text.incomplete` and `missing_measurements`. The
returned `EditorLayout.ready` is true only if all three remain false. Missing
font metrics or shaping/renderer results can stop prepaint early. A late missing
measurement or native predicate also prevents the returned frame from becoming
ready.

The source sequence is preserved by the full lifecycle: establish wrapping and
vertical scroll, derive the clipped visible rows, lay out selections and gutter
items, build text, settle renderer widths and block heights, establish final
horizontal scroll, then place cursors, overlays, menus, minimap and diagnostics.
The lower-level `layout_before_blocks`, `layout_after_blocks` and `layout_ui`
facades are available for explicit component integration. Full
`EditorElement.prepaint` is the entry point that coordinates all text, geometry
and reflow stages.

### Display-map updates

`FrameHost.updates` contains `SnapshotUpdate` records. A matching update supplies
the fresh `FrameSnapshot` and, when necessary, replacement layout inputs,
visible chunks and longest-line chunks.

| Update kind | Trigger |
| --- | --- |
| `wrap_width` | `editor.set_wrap_width` changes the display-map wrapping width. |
| `vertical_autoscroll` | The supplied vertical-autoscroll result reports that the editor moved. |
| `renderer_widths` | `editor.update_renderer_widths` changes inline replacement widths. |
| `block_heights` | `editor.resize_blocks` changes the custom-block heights. |

The module consumes these records at the corresponding mutation point. Without
a required update it sets `frame.request_pending` and returns. The queue is for
updates consumed during that pass; it is not a general response mailbox that
every later pass drains. If the native result arrives after prepaint returned,
install the fresh frame inputs before beginning the next top-level attempt.
For example, the requested wrap width is already recorded in `EditorState`, so
a later pass can see an unchanged width and skip that mutation point.

Renderer-width and block-height changes retry before final cursor/popover
geometry. At the recursion limit, a remaining block resize emits `debug.error`
as in the source's bounded retry path. Missing native measurements must be
resolved separately; treating an unknown size as an actual zero would corrupt
the display-map update.

### Paint-time incompleteness

Painting may discover another shape, underline-bounds, contrast or inlay-command
query. `paint` then removes commands appended during that paint call, clears its
native text/line-number paint continuations, sets `layout.ready = false` and
emits `element.frame_pending`. Requests are retained for the host to answer.
Calling `paint` on an already unready frame also emits `element.frame_pending`.

Prepaint may already have queued deferred elements, hitbox effects and other
frame-scoped work. The host therefore needs a candidate-frame boundary covering
both prepaint and paint, rather than publishing every appended command
immediately. Preserve necessary native data requests and editor mutations while
discarding unpublished drawing/listener work from a failed candidate. A new
accepted frame replaces its native listeners. Keep geometry for the last
accepted frame available while a replacement is pending; a latest attempted
prepaint result is not automatically the published event geometry.

The implementation is in [core.v](../editorelement/core.v),
[prepaint.v](../editorelement/prepaint.v) and
[element_paint.v](../editorelement/element_paint.v).

## Native text and measurement contracts

Native results are matched by their complete inputs. Cache keys must change
when the text, font/style, available space, row projection or relevant native
state changes.

| Request / input | Required result |
| --- | --- |
| `text.font_metrics` | Set `cx.metrics.available` and supply the actual em width, em advance, em layout width, ascent and descent for the current style. The style's line height is the resolved logical-pixel height used by the element. |
| `text.shape_line` | Read the matching `ShapeRequest` from `cx.text.shape_requests`; supply a `ShapingSample` keyed by exact text, font size and complete runs. Its `ShapedLine` includes width, glyph byte indices/positions/font IDs and runs. Empty text has a valid local empty shape. |
| `element.measure` | Supply `UiElement.measured_size` or `cx.measurements[element.id]` with the actual native measurement for the requested available space. Preserve the block request's `quantized_block` phase; its separate result is `BlockSnapshot.quantized_size`. |
| `text.render_chunk` | Supply `ChunkRendererSample` keyed by renderer ID, maximum width, optional available width and line height, including the native element and measured size. A missing renderer is an invisible pending placeholder, not a zero-width completed renderer. |
| `text.underline_bounds` | Read `UnderlineBoundsRequest` and supply `UnderlineBoundsSample` for its exact origin, width and style, including thickness and waviness. |
| `text.ensure_minimum_contrast` | Read `ContrastRequest` and supply `ContrastSample` for foreground, background and requested minimum. The native helper's actual result is required when the minimum is positive. |
| `text.paint_with_underline_handler` | Read `UnderlinePaintRequest` and supply `UnderlinePaintSample` for the exact shaped line, origin, line height, content mask and scale. Record the performed native operation, its actual callback sequence and its success/error result as described below. |

Available-space conventions are passed through the translated call sites:
block requests use negative extents for minimum-content constraints, while
default/min-size calls also use default `PixelSize` fields. Interpret those
constraints according to the requesting adapter and phase. Do not confuse a
returned local placeholder size with a native measured size. Element IDs remain
stable across a block's initial and quantized layout, and the quantized result
must come from the second native layout.

Two other native predicates can suspend a frame. Supply
`FrameHost.staged_statuses` for the exact `${kind}:${secondary}` key requested by
`diff_renderer.render_hunk_as_staged`. For
`editor.hovered_inlay_command_contains_glyph`, the module first resolves the
inlay glyph using the retained `PositionMap`; supply the matching
`InlayCommandHitSample` in `frame.text_paint_state.hovered_inlay_command_hits`,
including a `none` glyph when that is the query. The native editor decides
whether its hovered command contains that glyph.

### Native paint completion

Text-related `PaintCommand` entries carry a request ID. Use that ID to locate
the full `NativeTextPaint` record in `cx.text.paint_requests`; the command's
short text field does not contain all shaping or decoration data.

The kinds `text` and `text_background` require their corresponding native
operations. Lines containing point diagnostics use the prepared handler
operation below so the translated diagnostic sweep receives only callbacks
that the native operation actually invoked.
`underline` records carry their exact style and exclusion ranges for native
rasterization. Preserve content masks and drawing layers around these commands.

For native text/background operations returning a result, call
`EditorElement.complete_text_paint(request_id, failure, mut cx)`, where `none`
means success and a string is the actual native error. The continuation consumes
its pending ID once and emits the source's error logging. Native underline
rasterization has no result continuation.

Line-number text has a success-dependent cursor change. The same
`complete_text_paint` entry point routes it to `complete_line_number_paint`:
success applies the retained hitbox's `ibeam` or `pointing_hand` cursor;
failure logs the error and skips that cursor change. New or discarded paints
clear pending text IDs, so stale and duplicate native replies have no effect.
Do not report speculative success merely because a command was queued.

### Recorded underline callbacks

When point diagnostics require an underline handler, run the requested native
`paint_with_underline_handler` operation once into an unpublished recording.
For each callback it actually invokes, append an `UnderlinePaintStep` containing
the native drawing recorded since the previous callback and that callback's
exact range, absolute logical-pixel origin, width and style. Store subsequent
drawing in `tail_native_record_id` and retain the actual error in `failure`, or
`none` on success. A record ID of zero denotes an empty drawing segment. The
prepared result belongs in `cx.text.underline_paint_samples` with the complete
request input. Missing results make the candidate frame incomplete.

A native glyph or emoji failure can return before the final underline callback.
Do not derive or complete the callback list from shaped decorations. For
example, callbacks issued before a failed glyph remain present, while an
underline still open when that glyph fails contributes no callback. Shaping
alone cannot establish this distinction.

V surrounds the recorded operation with `layer.begin`/`layer.end`, replays each
native segment immediately before its callback, and runs the translated
callback's splitting and immediate underline drawing in that position. It then
replays the tail, logs the recorded failure, and continues point diagnostics,
invisibles and the final diagnostic sweep in the source order. Preserve the
native layer's contents when capturing segments, leaving this outer layer to
the V commands.

`NativeTextPaint{kind: 'text_handler_segment'}` references each recorded segment
through `native_record_id`. Replay its already performed native drawing; do not
invoke a second independent rasterization, which could fail at a different
glyph and produce a different callback sequence. Segment replay has no
`complete_text_paint` call because the prepared operation's result is already
known. Keep its recording alive through candidate-frame replay, and replace
samples when the relevant native state changes.

See [text_adapters.v](../editorelement/text_adapters.v) and
[paint.v](../editorelement/paint.v) for the current completion names and routing.

## Element trees, deferred painting and external UI

`UiElement` is an owned declarative tree containing kind, ID, text, icon, style
metadata, children, action data and selected/disabled/visible state. The native
host creates and measures the corresponding GUI elements, honors clipping and
hitbox behavior, and renders `PaintCommand` primitives and element trees.
`kind: external` identifies a missing-module rendering contract. Supplying a
tree and measurement is the integration point for that renderer.

`layout_defer` emits both `window.defer_draw` metadata and a
`PaintCommand{kind: 'deferred_element'}` containing the retained tree. These are
two representations of the same deferred drawing operation; do not draw the
element twice. Keep the priority in `data['priority']` and preserve source order
within a priority:

| Priority | Elements |
| --- | --- |
| `1` | Cursor/gutter code menus and edit-prediction cursor popovers placed by the shared above/below-line layout. |
| `2` | Menu asides, hover and signature-help popovers, blame popovers, and the hover-gap occluders. |

Defer those elements through the native window drawing order after ordinary
editor content. Hover occluders have interaction meaning even when visually
transparent. Their mouse blocking must survive native materialization.

The sibling `mouse.rs` and `header.rs` files are outside the requested source.
Their boundaries remain explicit:

| Boundary | Host integration |
| --- | --- |
| `mouse.paint_listeners` | Install the sibling editor mouse listeners against the accepted `PositionMap`, including text/gutter hitboxes, inline-blame identity, display hunks and diff-control bounds. |
| `mouse.layout_context_menu` | Supply the native menu through `FrameHost.mouse_context_menu`; the translated paint stage renders that element. |
| `header.render_buffer_header` | Render the supplied buffer/excerpt identity, folded/selected state, latest selection anchor and header geometry; use the returned native element/measurement in `BlockSnapshot`. |
| `header.layout_sticky_buffer_header`, `header.layout_sticky_headers`, `header.paint_sticky_headers` | Supply `sticky_buffer_header`, `sticky_headers` and the sticky excerpt identity for the current snapshot/scroll position. Full prepaint binds the sticky buffer ID into block rendering. |
| Editor controls, hover, signature help, blame and custom blocks | Implement the corresponding `editor.render_*`, `snapshot.render_*`, `hover_state.render`, `signature_help.render`, `blame_renderer.*` and `custom_block.render` requests using their supplied snapshots and native elements. |
| Cursor animation | Execute the `cursor_animations.*` state updates and supply exact four-corner results keyed by selection ID. Honor `window.request_animation_frame`. The translated cursor code computes geometry and animated-corner overlap; it does not simulate the external animation state machine. |

Native focus handles, hover occlusion, project paths, collaboration colors,
blame details and display-map query results must remain real host values. The
module's snapshot fields make these dependencies compilable without an embedded
editor database, workspace, language server, debugger or GPUI runtime.

## Actions and mutable callbacks

`register_actions` preserves source registration order and availability gates.
`window.on_action` records a native action type tag and retained handler
identity. Register the listener under its emitted ID, then deliver an
`ActionEvent` to `EditorElement.dispatch_action`. Forward the native action
payload through the event's text/data fields and preserve its bubbling phase;
capture-phase events, dead editors and mismatched editor identities are ignored.

`editor.invoke_action` crosses into editor methods outside this source file.
Its binding's result policy determines the continuation:

| Policy | Host/result behavior |
| --- | --- |
| `direct` | Invoke the requested editor handler. No result continuation is installed. |
| `handle_input` | Forward nonempty input text; empty input is suppressed locally. |
| `scroll` | Forward the retained scroll amount and unit. |
| `rewrap` | Use the captured default rewrap options. |
| `log_error` | Return the actual result through `complete_action`; an error emits `log.error`. |
| `detach_log_error` | Return task identity/result; the continuation emits the requested task detach/error behavior. |
| `optional_notify`, `optional_log` | Return `ActionReply.has_task` and, when present, `task_id` and actual error. An absent task propagates the event; a present task follows the captured detach/notify or detach/log policy. |

Call `EditorElement.complete_action(request_id, reply, mut cx)` for retained
action results. Synchronous optional results must be delivered before native
event propagation advances to another listener, since the continuation can emit
`event.propagate`. Handle `task.detach_and_notify_error`,
`task.detach_and_log_error`, `editor.notify_error` and `log.error` according to
their native meanings. `editor.register_custom_action` and
`extension.apply_related_actions` remain external registration requests.

Modifier listeners retain an owned `PositionMap` under their registration ID.
Route events to `dispatch_modifiers_changed` with the current modifiers and
phase. The handler reads current inlay-toggle and hover-focus state while using
the captured geometry; `editor.handle_modifiers_changed` identifies that
registration for the sibling mouse adapter.

For rendered excerpt expansion buttons, forward the captured action and data
to `dispatch_layout_action`; it preserves the original anchor and expansion
direction. Breadcrumb clicks use `dispatch_breadcrumb_action` with their
captured `BreadcrumbInput`. Refresh the weak-editor liveness and applicable
callback/path availability before delivery. The handler chooses outline toggle
or clipboard write according to those inputs. Do not resolve a callback against
whichever row or editor happens to be current when the event arrives.

See [actions.v](../editorelement/actions.v),
[action_registrations.v](../editorelement/action_registrations.v),
[layout_stages.v](../editorelement/layout_stages.v) and
[layout_breadcrumbs.v](../editorelement/layout_breadcrumbs.v).

## Scrollbar/minimap events and marker jobs

Scrollbar and minimap painting retain their own geometry in
`GeometryHost.scrollbar_callbacks` and `minimap_callbacks`, then emit
`window.register_mouse_callbacks`. Its action selects `scrollbar` or `minimap`;
the requested event set is `move,down` or `move,up` according to the captured
drag state.

Deliver `GeometryMouseEvent` through `handle_scrollbar_mouse` or
`handle_minimap_mouse`. Update `geometry.hovered_hitboxes` from native hit testing
before delivery; captured bounds do not replace native occlusion. Supply
`kind`, pointer position, capture phase, left-button state and active-drag state
accurately. These handlers update the retained previous pointer position,
scrollbar/minimap state and current scroll, and emit native scroll-manager,
editor-scroll and propagation effects. A frame with no corresponding control
clears that control's retained callbacks.

Minimap dragging uses the actual visible thumb travel per editor line. The host
must pass events to the translated handler rather than substituting the full
track's scale. The minimap's inner editor receives its own scroll-position
request, distinct from the primary editor's scroll update.

Fast cursor markers are computed directly for the frame. Slow diff, search,
selection, symbol and diagnostic markers use a retained job:

1. `refresh_slow_scrollbar_markers` captures its scrollbar, settings, palette and
   input ranges in `geometry.marker_refreshes`, and emits
   `background.scrollbar_markers` with the job ID.
2. Schedule that job and call
   `EditorElement.complete_slow_scrollbar_markers(request_id, mut cx)` when it is
   ready to run its retained continuation. Marker filtering, diagnostic severity
   ordering, range coalescing and quad construction execute in V from the
   captured snapshot.
3. Completion replaces the marker cache, clears its pending ID and emits
   `context.notify`. The previous cache remains drawable while the replacement
   is pending.

Honor `task.cancel` for a discarded marker job. A cancelled/replaced request ID
cannot overwrite a current cache, and an editor released before completion does
not receive new markers. Update `marker_state.dirty` when the native marker
inputs change; the translated refresh predicate also checks scrollbar size.
Cursor markers obey the source's drawing limit while retaining the separate
out-of-view-cursor visibility decision.

See [geometry_events.v](../editorelement/geometry_events.v),
[geometry_paint.v](../editorelement/geometry_paint.v) and
[geometry_position.v](../editorelement/geometry_position.v) for event delivery,
job completion and retained hit testing.

## Verification boundary

The inventory and comment ledgers establish the tracked production scope.
Ownership compilation and the repository's behavior regressions exercise the
translated algorithms and their state transitions. They do not establish full
behavioral equivalence with Zed's native GUI, platform text system, editor model
or asynchronous runtime. Native rendering, display-map synchronization, sibling
modules and external editor methods still require the host integrations above.
Validation commands and results are maintained separately so this adapter
contract does not imply a test count or an unperformed native integration test.
