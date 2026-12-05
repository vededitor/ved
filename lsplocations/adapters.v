// SPDX-License-Identifier: GPL-3.0-or-later
module lsplocations

import sync.arc

// Required native GPUI/project/buffer primitives. Pending task owners cancel
// native work on final release. Executors drive the local poll state machines.
pub interface Host {
mut:
	observe_new_editors() arc.Arc[NativeEntity]
	detach(resource arc.Arc[NativeEntity])
	editor_is_full(editor u64) bool
	editor_lsp_enabled(editor u64) bool
	register_action_renderer(editor u64) arc.Arc[NativeEntity]
	register_navigation(editor u64, kind PickerKind, handle arc.Weak[NativeEntity]) arc.Arc[NativeEntity]
	register_definition_listener(editor u64)
	propagate()
	open_results_setting() OpenResultsIn
	definition_fallback_references() bool
	can_resolve(editor u64, position Anchor) bool
	workspace(editor u64) []arc.Arc[NativeEntity]
	project(workspace u64) arc.Arc[NativeEntity]
	spawn_open(task OpenTask)
	toggle_modal(workspace u64, kind PickerKind, matches []LocationMatch, project arc.Arc[NativeEntity], editor arc.Weak[NativeEntity], origin []NavigationEntry)
	begin_references(editor u64, project u64) []arc.Arc[NativeEntity]
	begin_definition(editor u64, kind DefinitionKind) []arc.Arc[NativeEntity]
	poll_locations(task u64) QueryPoll
	log_error(message &string)
	log_unavailable(entity_kind &string)
	show_error(workspace u64, message &string)
	show_toast(workspace u64, message &string, unique_notification_type &string, autohide bool)
	open_location(editor u64, location Location, split bool) arc.Arc[NativeEntity]
	navigate_hover_location(editor u64, location Location, origin NavigationEntry, split bool) arc.Arc[NativeEntity]
	detach_and_log_error(task arc.Arc[NativeEntity])
	poll_open(task u64) OpenPoll
	create_preview(project arc.Arc[NativeEntity]) arc.Arc[NativeEntity]
	create_picker(delegate LspLocationsDelegate, preview arc.Arc[NativeEntity]) arc.Arc[NativeEntity]
	subscribe_dismiss(picker u64) arc.Arc[NativeEntity]
	focus_handle(picker u64) arc.Arc[NativeEntity]
	emit_dismiss()
	snapshot(buffer u64) Snapshot
	buffer_has_file(buffer u64) bool
	offset_for_anchor(snapshot u64, anchor Anchor) u64
	offset_to_point(snapshot u64, offset u64) Point
	point_to_offset(snapshot u64, point Point) u64
	line_length(snapshot u64, row u32) u32
	text_for_range(snapshot u64, range ByteRange) string
	chunks(snapshot u64, range ByteRange, tree_sitter bool, diagnostics bool) []Chunk
	begin_fuzzy(candidates arc.Arc[CandidateSet], query string, smart_case bool, penalize_length bool, limit int) arc.Arc[NativeEntity]
	poll_fuzzy(task u64) FuzzyPoll
	notify()
	path_file_name(path &ProjectPath) string
	path_parent_display(project u64, path &ProjectPath) string
	file_icons_enabled() bool
	file_icon(path &ProjectPath) ?string
	base_spacing_04_rems() f32
	base_spacing_06_rems() f32
	font_settings() FontSettings
	theme_colors() ThemeColors
	syntax_style(id u32) ?HighlightStyle
	combine_highlights(syntax []StyledHighlight, overlay StyledHighlight) []StyledHighlight
}
