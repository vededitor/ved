# Outline panel UI and native adapters

The rendering partition translates the 19 rendering/layout functions in
`outline_panel.rs`, plus the 15 Panel/Focusable methods. Source-local closures
have executable V dispatch methods; native rendering, icon lookup and settings
file serialization remain explicit external contracts.

## Rendering tree and callbacks

`OutlinePanel.render` returns an owning `UiNode` tree. It retains the source's
layout hierarchy, ordered action registrations, labels, selection/deletion
styles, search header, filter footer, context menu layer and native helper inputs.
`UiNode.native_id` preserves the distinction between string IDs and named-number
IDs. Its `id` string is also suitable for deterministic lookup in an adapter.

`UiColor` describes either a named theme color, `entry_label_color(active)`, or
`entry_git_aware_label_color(git_summary, ignored, active)`. The latter retains
the actual serialized `GitSummary`. Resolve these descriptors with the native
editor/items helpers; they do not contain a replacement color-selection rule.
Theme names, `tab_container_height`, `default_icon_rems`, spacing units and
scrollbar settings are symbolic inputs to the corresponding native UI helpers.

An `outline_item` node is the external `outline::render_item` call. Its `outline`
contains the original range, selection/source/body/annotation ranges, text,
highlights and name ranges. `match_ranges` is the chosen native fuzzy/search
range list. Highlighted file labels retain the native fuzzy `positions` array.
The V code performs the source's selection, fallback and truncation decisions;
the host draws the resulting text.

Dispatch node callbacks through `OutlinePanel.dispatch_ui_callback`. They own
captured entries, so an old row's click does not silently target a new entry at
the same list index. Row and expansion-icon clicks ignore right clicks and
first-focus clicks. Row clicks select first, then navigate; double clicks request
editor focus. Expansion and row context-menu handlers stop propagation before
calling their local methods. The panel-wide context menu uses the current
selection, falling back to the first filesystem entry.

Install only the ordered action names in the current root node's `actions`
array, then route those actions to `dispatch_ui_action`. File-manager actions
are registered only for local projects; terminal actions are registered for
local and SSH projects. Unknown actions return false for normal native action
propagation. The names in this array identify the source actions; the host maps
them to the corresponding native action types and namespace.

Clearing the filter updates the supplied single-line editor snapshot and emits
`editor.set_text`, followed by `notify`. The native editor supplies its normal
edited event to `on_filter_buffer_edited`, which preserves the source debounce.

## Native icon results

Icon availability affects the number and placement of icon slots. An unknown
native result therefore differs from a completed lookup returning `None`.

`resolve_icon` emits a `file_icons.lookup` `HostRequest` with a JSON
`UiIconQuery`. Its `kind` selects the exact native helper:

| Query kind | Native helper | Reply fields |
| --- | --- | --- |
| `file` | `FileIcons::get_icon(path)` | Optional `path` |
| `chevron` | `FileIcons::get_chevron_icon(expanded)` | Optional `path` |
| `folder_indicators` | `FileIcons::get_folder_indicators(folder_indicator, expanded, path)` | Optional `chevron` and `icon` |

Complete the request with a `HostReply` containing a JSON `UiIconResult`, then
schedule the next native view render. The lookup continuation consumes the
reply when rendering resumes. Completion itself means the result is known;
the host does not need to set its `ready` field. A known absent icon follows
the source's empty-slot rules. A canceled/failed/malformed response is retained
as a failed lookup rather than becoming a successful absent icon.

For a synchronous native registry snapshot, `UiHost.set_icon_result(query,
result)` supplies a known result directly. Query identities include all helper
arguments and the native icon/theme generation. Repeated reads retain cached
results. File-icon and global-theme observers call `invalidate_ui_icons`, which
cancels pending icon lookups and drops the old generation's results.

A row or tree with `ready == false` still awaits a required native result; do
not commit it as a complete frame. Native uniform-list callbacks must also
check the returned rows' readiness. The parent list itself is a lazy descriptor,
so it cannot know whether an as-yet-unrequested row will need an icon lookup.

## Lazy list and indent-guide callbacks

The `uniform_list` node specifies source sizing behavior, item count, optional
width-estimation index, scroll-handle identity and the native scrollbar proxy.
`width_from_item == -1` in the descriptor means `None`; nonnegative values are
the source index.

Its `list_snapshot` is the optional multi-buffer snapshot captured when the
list was constructed. Invoke `render_list_range(start, end, snapshot, window,
context)` with that capture. The callback reads the current cached entries,
sets the rendered-entry count to the requested range length, and applies
Rust slice semantics: an invalid whole range yields no rows, without clamping
to a smaller partial range. Search rows preserve their shared `render_data_id`
and queue highlighting when their shared data has not yet initialized.

For indent decoration, call `compute_indents(start, end)` and pass the native
computed guide layouts to `render_indent_guides`. Supply the actual native
`indent_size`, item height and `ui::LIST_ITEM_INDENT_GUIDE_LEFT_OFFSET`; the port
does not guess that external constant. The V callback calculates each guide's
bounds and active state. Selecting a parent row activates its first child's
branch; invalidated selections activate no guide. Hitboxes remain absent, as
in the source.

## Panel lifecycle and settings callbacks

`set_active` schedules a root continuation and captures its requested flag.
`finish_set_active` performs the source transition after that deferred boundary.
On an actual active-state change it cancels LSP refresh and outstanding outline
fetches. Activation with a current workspace editor replaces or updates that
editor and returns before serialization, preserving the source's early return.
Deactivation clears prior state only when unpinned. Reapplying the same active
flag still serializes it.

`activation_focus_handle` returns the filter editor's actual supplied focus
identity, or `None` if that native editor is unavailable. Other Panel metadata
retains the source's names, priority, button visibility and docking behavior.
Bottom is an invalid offered dock position, but `set_position(Bottom)` still
maps to Left, matching the source fallback.

`set_position` emits `settings.update_file` with an `OutlineSettingsMutation`.
`hide_button_setting` returns a `HideStatusItem` holding the same typed mutation
form and performs no write by itself. The native settings adapter applies that
mutation to `OutlineSettingsDocument` at the source callback boundary, then
serializes/persists the result. `OutlineSettingsMutation.apply` creates a missing
outline-panel section and changes only the selected `dock` or `button` field.
Unrelated fields, including their raw JSON in `other_fields`, are retained.

The regression file `outlinepanel/render_test.v` covers icon completion and
retention, layout branches, captured callbacks, UTF-8 width estimates, shared
search metadata, native list snapshots, indent geometry, action gates, deferred
settings mutations and activation serialization boundaries. These tests use
explicit native fixture snapshots; they do not draw a GPUI window.
