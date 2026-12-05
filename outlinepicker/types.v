// SPDX-License-Identifier: GPL-3.0-or-later
// Modified translation of Zed crates/outline/src/outline.rs.
module outlinepicker

import sync.arc

// An owning callable retains and destroys its concrete native release context.
// This avoids borrowing or leaking the captures of a stored raw fn pointer.
pub interface NativeRelease {
mut:
	release(id u64)
}

// A native lease is uniquely released after the last shared owner is dropped.
pub struct NativeHandle implements Drop {
pub:
	id u64
mut:
	releasers []NativeRelease @[required]
}

pub fn new_native_handle(id u64, releaser NativeRelease) arc.Arc[NativeHandle] {
	return arc.new(NativeHandle{ id: id, releasers: [releaser] })
}

fn (mut handle NativeHandle) drop() {
	// Taking the one owning interface also drops its concrete capture context.
	for handle.releasers.len > 0 {
		mut releaser := handle.releasers.pop()
		releaser.release(handle.id)
		drop_owned(releaser)
	}
	handle.releasers = []NativeRelease{}
}

pub struct Anchor implements Copy {
pub:
	buffer_id u64
	offset    u64
}

pub struct OffsetRange implements Copy {
pub:
	start u64
	end   u64
}

pub struct AnchorRange implements Copy {
pub:
	start Anchor
	end   Anchor
}

pub struct ScrollPosition implements Copy {
pub:
	x f32
	y f32
}

pub struct Color implements Copy {
pub:
	r f32
	g f32
	b f32
	a f32
}

pub struct HighlightStyle {
pub:
	background ?Color
	// Complete native style encoding, interpreted by the host adapter.
	native_style string
}

pub struct Highlight {
pub:
	range OffsetRange
	style HighlightStyle
}

fn clone_highlights(source &[]Highlight) []Highlight {
	mut result := []Highlight{cap: source.len}
	for item in source {
		result << Highlight{
			range: item.range
			style: HighlightStyle{ background: item.style.background, native_style: item.style.native_style.clone() }
		}
	}
	return result
}

pub struct RawOutlineItem {
pub:
	depth                 int
	range                 OffsetRange
	selection_range       OffsetRange
	source_range_for_text OffsetRange
	text                  string
	highlight_ranges      []Highlight
	name_ranges           []OffsetRange
	body_range            ?OffsetRange
	annotation_range      ?OffsetRange
}

pub struct OutlineItem {
pub:
	depth                 int
	range                 AnchorRange
	selection_range       AnchorRange
	source_range_for_text AnchorRange
	text                  string
	highlight_ranges      []Highlight
	name_ranges           []OffsetRange
	body_range            ?AnchorRange
	annotation_range      ?AnchorRange
}

pub struct Outline {
pub:
	items []OutlineItem
}

pub struct OutlineSearchEntry implements IClone {
pub:
	candidate_id int
	is_match     bool = true
	score        f64
	positions    []int
	ranges       []OffsetRange
}

pub struct Snapshot {
pub:
	handle    arc.Arc[NativeHandle] @[required]
	singleton bool
	buffer_id u64
}

// The missing language task must own its cancellation/release state. Awaiting
// it produces the owned items; a native implementation may suspend its worker.
pub interface OutlineSourceTask {
mut:
	await_items() []RawOutlineItem
}

// The native search task owns its outline/query captures and cancellation.
// Awaiting it runs independently of the UI delegate's mutable borrow.
pub interface OutlineSearchTask {
mut:
	await_matches() []OutlineSearchEntry
}

pub struct OutlineTask implements Owned, Drop {
mut:
	completed bool
	snapshots []Snapshot
	pending   []OutlineSourceTask
}

pub struct ModalRequest {
pub:
	outline Outline
	editor  arc.Arc[NativeHandle]
}

pub struct ToggleTask implements Owned, Drop {
mut:
	workspace    arc.Arc[NativeHandle] @[required]
	editors      []arc.Arc[NativeHandle]
	outline_task OutlineTask
}

pub struct RegisteredToggle {
	editor arc.Weak[NativeHandle]
}

pub struct GlobalToggleAction implements Copy {}

pub struct EditorObserver implements Copy {}

pub struct RowHighlightOptions implements Copy {
pub:
	autoscroll bool
}

pub struct PickerConfig {
pub:
	project         ?arc.Arc[NativeHandle]
	max_height_rems f32
	show_scrollbar  bool
}

pub struct ResolvedAnchor {
pub:
	buffer arc.Arc[NativeHandle]
	anchor Anchor
	offset u64
}

pub struct PreviewUpdate {
pub:
	buffer       arc.Arc[NativeHandle]
	anchor_range AnchorRange
	range        OffsetRange
}

pub struct TextStyle {
pub:
	font_size    f32
	native_style string
}

pub struct StyledText {
pub:
	text       string
	style      TextStyle
	highlights []Highlight
}

pub struct ListItem {
pub:
	id          int
	inset       bool
	sparse      bool
	selected    bool
	text_ui     bool
	indent_rems f32
	text        StyledText
}

pub struct RenderedOutline {
pub:
	vertical          bool
	dismiss_on_toggle bool
	picker            arc.Arc[NativeHandle]
}

// Typed placeholders for missing GPUI/editor/language/workspace services.
// Implementations must bind these to real services; there is no success stub.
pub interface Host {
mut:
	observe_outline_editors(observer EditorObserver)
	install_outline_toggle(action GlobalToggleAction) bool
	downcast_editor(view &arc.Arc[NativeHandle]) ?arc.Arc[NativeHandle]
	editor_is_full(editor_id u64) bool
	register_outline_action(editor_id u64, action RegisteredToggle)
	editor_workspace(editor_id u64) ?arc.Arc[NativeHandle]
	has_outline_modal(workspace_id u64) bool
	toggle_outline_modal(workspace_id u64, request ModalRequest)
	spawn_outline_toggle(task ToggleTask)
	window_available() bool
	editor_snapshot(editor_id u64) Snapshot
	begin_outline(editor_id u64, buffer_id u64) OutlineSourceTask
	anchor_in_buffer(snapshot_id u64, offset u64) ?Anchor
	project_for_editor(editor_id u64) ?arc.Arc[NativeHandle]
	create_outline_view() arc.Arc[NativeHandle]
	create_picker(config PickerConfig) arc.Arc[NativeHandle]
	viewport_height() f32
	rem_size() f32
	picker_focus(picker_id u64) arc.Arc[NativeHandle]
	scroll_position(editor_id u64) ScrollPosition
	clear_row_highlights(editor_id u64)
	set_scroll_position(editor_id u64, position ScrollPosition)
	editor_highlighted_line_background() Color
	highlight_rows(editor_id u64, range AnchorRange, color Color, options RowHighlightOptions)
	request_center_autoscroll(editor_id u64)
	cursor_offset(editor_id u64) u64
	range_offsets(editor_id u64, range AnchorRange) OffsetRange
	resolve_anchor(editor_id u64, anchor Anchor) ?ResolvedAnchor
	begin_outline_search(outline arc.Arc[Outline], query string) OutlineSearchTask
	first_highlight(editor_id u64) ?AnchorRange
	select_cursor_center_unfold(editor_id u64, anchor Anchor)
	focus_editor(editor_id u64)
	emit_outline_dismiss(view_id u64)
	buffer_text_style() TextStyle
	text_accent() Color
	combine_highlights(custom []Highlight, syntax []Highlight) []Highlight
}
