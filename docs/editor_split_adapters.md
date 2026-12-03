# Editor split translation and adapters

Rank 42 translates `crates/editor/src/split.rs` at Zed commit
`1ee5d079e0c70319134f3579db345be210b808bb`. The file has 205,899 bytes and
6,631 lines; its SHA-256 is
`c46c22390bc47c1975ef309ccb0eba9bab777e1a85168b152abc2db8cd46db9f`.
The production prefix ends at line 2350. All 79 production function bodies
are mapped to V. Eight diagnostic functions in the `#[cfg(test)]` implementation
and the trailing Rust test module are excluded under `top 200.txt`'s scope.
The exact ledger retains all 40 prefix comments: 16 production comments and
24 comments inside excluded diagnostic helpers.

## Local behavior

The module implements patch grouping by buffer, unions of excerpt contexts,
source/target excerpt pairing, edit clipping and coalescing, whole-line
base-text projection, split configuration, excerpt synchronization and merging,
focus tracking, width thresholds, cursor projection and callback suppression,
scroll-anchor teardown, action propagation, soft-wrap copying, selection
translation, event routing, search-side tokens, deferred search ownership,
Item forwarding, toolbar descriptions and render-time width updates.

The existing `multibuffer` module supplies owned snapshots, anchors, excerpt
ranges, paths and UTF-8 byte/point conversions. `blockmap` supplies `PointEdit`
and `CompanionPatch`. Selection results use an owned array keyed by native
buffer identity; later insertion replaces the earlier entry for that buffer,
matching the source hash map without promising iteration order. Native entity
IDs and remote buffer IDs are distinct; buffer lookups use the snapshot's
remote ID.

## Ownership and hosted state

Compile with `-ownership`. `NativeHandle` contains a real
`sync.arc.Arc[NativeResource]`; its explicit clone retains that allocation.
`WeakHandle` contains `arc.Weak`. Its upgrade fails after the final strong
owner releases. A native ID routes a call; it does not substitute for ownership.

`new_splittable_editor` borrows an external `.split_editor` owner and returns
the V state to install in that owner's native registration. The state stores
only a weak self reference. The external registration must retain the returned
state until its last strong entity handle releases. The native release callback
then removes and destroys the stored V state. Outward searchable handles,
type conversions, toolbar actions and split-view elements retain that same
registration. This avoids a state-to-self strong-reference cycle.

Install the returned state before servicing deferred initialization. The host
must serialize editor mutations on its event loop and honor scoped borrows.
Atomic reference counting does not permit concurrent mutation of the V state.
Host function pointers and context registrations must remain valid while their
entities exist.

`SplittableEditor` owns the RHS editor/multibuffer, optional LHS state, split
state and subscriptions. Custom destructors first convert shared scroll anchors
while both display maps remain alive, then release native fields. Subscription
release unregisters its callback; task release cancels unfinished native work
or releases completed work. The final resource callback runs exactly once.
The only local `unsafe` blocks free private owned array buffers after element
destruction; guards prevent duplicate teardown. No reference fabrication or
ownership-check suppression is used.

Public editor accessors return `EditorRef['a]`, an explicit named-lifetime view
containing a borrow of the owning `SplittableEditor`. `id` and `strong_count`
inspect it, `retain` explicitly creates an owning native handle, `downgrade`
creates a weak handle, and `invoke` scopes native access to the borrowed view.
Raw field pointers remain private. The optional LHS and token accessors use
the same view with an explicit presence tag. Call `is_some()` before using an
optional-side view; an absent view cannot yield a native handle. Attempting a
native operation on an absent view asserts, corresponding to an invalid Rust
Option unwrap. The owner loan remains explicit even when the view is absent.
This avoids the pinned compiler's loss of lifetime provenance through a V
`Option<EditorRef>`. The public gate requires rejection of escaping views,
moving their editor, and mutable unsplit calls while either side's view is live.

Private zero-or-one arrays represent the optional LHS state, pending search
task and resource lookups. Taking an owner explicitly pops it from storage.
This avoids observed compiler problems with copying owning Option fields;
the reproduction and diagnosis are in `editor_split_compiler_limitations.md`.

The lifecycle fixture installs the actual V state in a native-owner registry,
retains an outward entity handle and then releases the last external owner.
It verifies state removal, both editor releases, split-state release, all eight
subscription releases, and one ordered scroll conversion.

## Typed host operations

`Host.call(context_id, &NativeHandle, HostCall) !HostReply` connects this module
to external Editor, GPUI, Workspace, settings, buffer-diff entity and split-view
operations. The target handle is borrowed only for the call. Requests own
captured handles, arrays, queries and snapshots; a host retaining them must
move or clone those values. Replies own returned values.

`Host.request` checks the expected reply tag. A `.resource` reply must contain
exactly one entry in `resources`; `.optional_resource` allows zero or one.
Extraction pops from that owned array. Wrong reply tags, invalid cardinality
and missing required resources are errors. The default host callback always
returns a named missing-adapter error.

| Operation family | Required host behavior |
| --- | --- |
| Entity creation | Construct the native object with the supplied configuration and return a real owner. `SplitEditorState` belongs to `split_editor_view.rs`. |
| Subscription | Register the specified editor/search/focus/settings/release hook with weak self capture. Settings and release kinds refer to global settings and the owning split entity, not RHS editor events. Return an owning subscription. |
| Deferred init/cursor/width | Queue the supplied weak capture and later invoke `complete_deferred_*` after resolving live state. Acknowledgment means queued, not executed. |
| Snapshots and entity lookup | Return current owned snapshots or real handles. An absent optional lookup differs from a missing adapter error. |
| Editor flags, companion state, scrolling, selections, focus and wrapping | Perform the native mutation in request order; V determines routing and ordering. |
| Display coordinates | Convert through the real source display map, clip in the target map and convert back using the current snapshot. |
| Excerpt and diff mutations | Apply supplied anchors, ranges, paths, context-line counts and expansion direction. Pairing and merging are implemented locally. |
| Settings and settings navigation | Submit the actual settings update or open the requested setting. A queued update is not a completed save. |
| Event emission and opening buffers | Emit the supplied event identity or open the translated selections with their requested split side. |
| Item methods | Return real RHS metadata and tasks; navigation, deactivation, cursor position and focus target the locally selected side. |
| Search/replacement | Use the provided side token, query and matches. Return a real native task for pending search. |
| Hunk rendering | Invoke the RHS editor's current renderer with its row, status, range, created-file flag, line height and editor owner. An expired split owner deliberately renders nothing. |

`UiElement` describes source-local UI choices: icons, selection and pending
state, tooltip text, secondary-modifier action, layout, canvas bounds and
action capture. The host supplies platform modifier glyphs, theme/font
interpretation, native layout and GPUI rendering. These descriptions do not
create a working graphical window without the adapters.

`UiElement.layout` preserves the source layout helper: `flow` uses an ordinary
`div`, `horizontal_flex` uses `h_flex`, and `vertical_flex` uses `v_flex`, including
the native helper's alignment defaults. A tooltip applies this field to its
content. The toolbar is horizontal, the split tooltip content is vertical, and
its modifier-hint row is horizontal. `small_text` on that row requests
`text_ui_sm`; on its modifier node it requests the explicit `TextSize::Small`
glyph size. The hint inherits the muted text color and keeps its half-unit gap.
The regression checks these descriptors for unified, pending-split and realized
split states, preserving the separate selection, icon and message branches.

## Buffer-diff callbacks

`DiffAdapters` supplies four functions from the separate buffer-diff module.
Snapshot arguments are scoped borrows and returned edit arrays are owned.
Both patch callbacks accept `InclusivePointRange`: both start and end are
included, preserving Rust's `RangeInclusive<Point>`. An insertion at the final
union point must be included. This type is distinct from ordinary text/edit
`multibuffer.PointRange` values.

`buffer_point_to_base_text_range` provides the diff's mapping interval for a
RHS point. Local code uses the mapped rows and the actual base line length to
form whole-line contexts. `base_text_point_to_buffer_point` provides the
corresponding RHS point. Missing callbacks error; identity mapping exists only
in the explicit behavior fixture.

Pending excerpt records own range metadata and a buffer ID. A flush resolves
the buffer in the borrowed source snapshot; it never keeps a reference to a
temporary cloned snapshot.

## Search completion and cancellation

`find_matches_with_token` consumes an `Arc[SearchQuery]` and captures a weak
editor plus the current side token. `PendingTokenSearch.start()` consumes the
capture. An expired editor yields an immediate empty result with the original
token and releases the captured query. A live editor causes native dispatch
with a cloned query owner that the native task must retain.

`StartedTokenSearch.has_task()` borrows for inspection. `take_task()` requires
a mutable receiver and pops the task; afterward `has_task()` is false. The
caller owns the returned task. `complete(matches, host)` consumes it only when
native work has actually completed and requires a `finish_task` acknowledgment
before returning matches and the original token. Errors propagate through `!`.
Dropping an unfinished task invokes native cancellation through its release
callback. Tests check completed and abandoned task registration release.

## Reproduction

```sh
V_COMPILER=/path/to/v_ownership_serial ./scripts/test_editorsplit.sh
V_COMPILER=/path/to/v_ownership_serial ./scripts/test_editorsplit_asan.sh
V_COMPILER=/path/to/v_ownership_serial python3 scripts/check_editorsplit_ownership.py
python3 scripts/audit_editor_split.py /path/to/pinned/split.rs
```

Exact compiler/source hashes and results are in `editor_split_validation.json`.
The V regressions exercise local behavior and native resource contracts. The
excluded Rust suite and full GPUI end-to-end integration are not claimed as
executed.
