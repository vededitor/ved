# Outline panel models, search and events

The translated models correspond to the production prefix of
[`outline_panel.rs`](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/outline_panel/src/outline_panel.rs).
Their partition map is `outline_panel_models_map.json`. It covers the 31
model/search helpers and the editor subscription after the render implementation.
The constructor's observer closures live in `events.v` and are associated with
`OutlinePanel.new` in the combined map.

## Native identity and captured snapshots

An `Anchor` is a native identity, with a buffer, excerpt and sentinel kind.
`AnchorPosition` records the host's offset, point and comparison order in one
captured snapshot. Distinct anchors can resolve to equal offsets; comparison
uses the explicit native order. Missing projections do not resolve to zero.
Offset-to-anchor calls require actual native before/after identities, and
buffer/excerpt projections require actual native mappings.

The external value shapes were checked against their pinned definitions:

- [`ExcerptRange`](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/multi_buffer/src/multi_buffer.rs)
  contains a context range and a nonoptional primary range. Its containment
  predicate includes both endpoints.
- [`OutlineItem`](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/language/src/outline.rs)
  retains selection, source-text, body and annotation ranges, highlight styles
  and name ranges alongside its label and depth.
- [`RangeToAnchorExt`](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/editor/src/editor.rs)
  uses two before anchors for an empty range. For a nonempty range it uses an
  after anchor at the start and a before anchor at the end.
- [`StringMatch`](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/fuzzy/src/strings.rs)
  contains the candidate ID, score, byte positions and matched string. Its
  `ranges` helper executes locally: adjacent matched Unicode characters merge
  using each character's UTF-8 byte length. Invalid offsets stop iteration,
  preserving only ranges completed before the invalid position. Native fuzzy
  replies must include the valid UTF-8 `string` used to produce the positions.
  The V field is `text` with the JSON alias `string`, avoiding a V type-name
  collision while retaining the native reply shape.

`FsEntryPath.equals` compares paths alone. File and external-file identity is
the buffer ID, including equality between those two filesystem entry variants.
Directory identity includes the worktree, first buffer and path. Search entry
identity includes the match range and search kind, and excludes its shared render
cache identity. Code comparing these tagged models must use their `equals`
methods, rather than comparing unused tagged-record fields.

The `hash_key` methods preserve the source's equality classes using canonical V
map keys; they are not a wire representation of a Rust hasher's numeric output.
Collapsed entries and outline-child records likewise have explicit identity keys.

## Outline collection

The V implementation retains the well-formed and overlapping-outline paths.
The former sweeps sorted endpoints and excludes descendants of collapsed
ancestors. The latter keeps the segment tree and its start/depth predicates so
out-of-order and overlapping language outlines preserve source iteration order.
Cache owners are the last expanded excerpt intersecting an outline. Prefix
minimum values representing `Reverse<usize>` use negative owner indices.
Endpoint intersections remain inclusive, while a collapsed ancestor's start
containment uses the source's half-open range.

`BufferOutlines` distinguishes fetched, invalidated and not-fetched state.
Invalidating a fetched outline retains its data for rendering while a refresh
is pending. Returned model snapshots own their arrays and strings; retained
maps are read through readonly accessors and explicit clones.

## Search context and highlighting

`SearchState.new` reuses the shared render-data identity for unchanged match
ranges. `SearchCache` has independent once-initialized data and highlight slots.
A missing highlight slot differs from a successfully initialized empty array.
The context width is 40 UTF-8 bytes on each matching row. Unicode whitespace
trimming, saturation of relative match offsets, the extended-border ellipsis
conditions and native anchor biases execute locally in V.

The native snapshot supplies syntax/diagnostic chunks and the captured theme
maps syntax highlight IDs to complete native style records. The background
highlighter's local continuation clips chunks, translates their ranges, checks
that highlighted text agrees with the captured context, initializes each slot
once and coalesces notifications.

When a captured snapshot lacks a native projection or chunk sample,
`SearchState.advance_highlights` emits
`multibuffer.resolve_search_snapshot`. Its `NativeSearchSnapshotInput` carries
the captured snapshot, match range, render-data identity, optional computed
context range and missing native requirement. Complete it with a
`NativeSearchSnapshotResult` containing the enriched snapshot. The continuation
rejects a changed snapshot identity or text. Invalid native results terminate
the highlighter once; they do not fabricate a successful empty result.

The host should update only the requested native projections and chunks of that
same captured snapshot. Search-context and highlight decisions are already V
code and are not host callbacks. Replacing a search state drops its pending
worker; the integration cancels the corresponding native resolution request.
Cached render-data IDs must remain available while any cached entry, selected
entry or pending generation retains them.

## Event input

`subscribe_for_editor_events` registers the native subscription; the host calls
`OutlinePanel.on_editor_event` with the corresponding `OutlineEditorEvent` after
updating the editor/buffer snapshots. The V handler implements the active-panel
gate, local selection reveal, buffer removal and range changes, fold-selection
preservation, reparses, title updates and coalesced LSP outline refreshes.
The delayed LSP callback reads the current active editor when it runs.

Constructor observers are explicit methods for filter edits, active-item
changes, file icons, global theme and settings. Settings inputs are resolved
native settings: the document-symbol map contains the project-owned buffers
whose native language settings exist. A theme-settings change skips the
document-symbol comparison for that event, matching the source closure.
The remembered document-symbol map begins empty.

Changing expansion depth clears only outline-collapse entries, then uses the
known child cache to collapse parents at the requested depth. Directory and
excerpt collapse state is retained. Native icon/theme changes invalidate the
renderer adapter's icon snapshots before the next render.

The focused model tests compare overlapping collection with an independent
interval scan and exercise repeated cache reads, Unicode context boundaries,
native completion ordering and rejected generations. Event regressions cover
depth changes, theme/document-symbol sequencing and fold-selection precedence.
