// SPDX-License-Identifier: GPL-3.0-or-later
// Native contracts for the translated Zed go_to_line.rs.
module gotoline

import sync.arc

// Concrete contexts declare Drop and release every captured owner in drop().
pub interface NativeRelease {
mut:
	release(id u64)
	drop()
}

pub struct NativeHandle implements Drop {
pub:
	id u64
mut:
	releasers []NativeRelease @[required]
	dropped   bool
}

pub fn native_handle(id u64, releaser NativeRelease) arc.Arc[NativeHandle] {
	return arc.new(NativeHandle{ id: id, releasers: [releaser] })
}

fn (mut handle NativeHandle) drop() {
	if handle.dropped { return }
	handle.dropped = true
	for handle.releasers.len > 0 {
		mut releaser := handle.releasers.pop()
		releaser.release(handle.id)
		drop_owned(releaser)
	}
	unsafe { handle.releasers.free() }
}

pub struct Point implements Copy {
pub:
	row    u32
	column u32
}

pub struct Anchor implements Copy {
pub:
	buffer_id u64
	position  Point
	native_id u64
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

pub struct UserCaretPosition implements Copy {
pub:
	line      u32
	character u32
}

pub struct BufferSnapshot {
pub:
	lease     arc.Arc[NativeHandle]
	buffer_id u64
	max_point Point
}

pub struct Excerpt implements Copy {
pub:
	context_end Anchor
}

pub struct ModalRequest {
pub:
	active_editor arc.Arc[NativeHandle]
	active_buffer arc.Arc[NativeHandle]
}

pub struct EditorObserver implements Copy {}

pub struct LineEditorListener implements Copy {}

pub struct ReleaseListener implements Copy {}

pub struct CancelAction implements Copy {}

pub struct ConfirmAction implements Copy {}

pub struct RegisteredToggle {
	editor arc.Weak[NativeHandle]
}

pub struct TabAction {
	editor arc.Weak[NativeHandle]
}

pub enum EditorEvent {
	blurred
	buffer_edited
	other
}

pub struct LineAndCharacter implements Copy {
pub:
	line      u32
	character ?u32
}

pub struct RowHighlightOptions implements Copy {
pub:
	autoscroll bool
}

// Complete view description consumed by the missing native UI renderer.
pub struct RenderedModal {
pub:
	vertical            bool
	width_rems          f32
	elevation           int
	key_context         string
	cancel              CancelAction
	confirm             ConfirmAction
	line_editor         arc.Arc[NativeHandle]
	input_border_bottom f32
	input_border_color  Color
	input_padding_x     int
	input_padding_y     int
	help_horizontal     bool
	help_padding_x      int
	help_padding_y      int
	help_gap            int
	help_muted          bool
	help_text           arc.Arc[string]
}

// Required boundaries to sibling/native GPUI, editor, buffer and UI services.
// Observers/actions are installed by value. Subscription leases retain the
// native registration and invoke listeners with the owning GoToLine receiver.
pub interface Host {
mut:
	observe_editors(observer EditorObserver)
	register_toggle(editor_id u64, action RegisteredToggle)
	workspace_for_editor(editor_id u64) ?arc.Arc[NativeHandle]
	active_buffer(editor_id u64) ?arc.Arc[NativeHandle]
	toggle_modal(workspace_id u64, request ModalRequest)
	user_caret_at_selection_end(editor_id u64) UserCaretPosition
	buffer_snapshot(buffer_id u64) BufferSnapshot
	editor_snapshot(editor_id u64) arc.Arc[NativeHandle]
	excerpts_for_buffer(snapshot_id u64, buffer_id u64) []Excerpt
	text_point(snapshot_id u64, anchor Anchor) Point
	scroll_position(editor_id u64) ScrollPosition
	create_single_line_editor() arc.Arc[NativeHandle]
	register_tab(editor_id u64, action TabAction)
	set_placeholder(editor_id u64, text string)
	placeholder_text(editor_id u64) ?arc.Arc[string]
	editor_text(editor_id u64) string
	set_text(editor_id u64, text arc.Arc[string])
	subscribe_line_editor(editor_id u64, listener LineEditorListener) arc.Arc[NativeHandle]
	subscribe_release(listener ReleaseListener) arc.Arc[NativeHandle]
	editor_focus(editor_id u64) arc.Arc[NativeHandle]
	clear_row_highlights(editor_id u64)
	set_scroll_position(editor_id u64, position ScrollPosition)
	notify_editor(editor_id u64)
	notify_modal()
	window_active() bool
	emit_dismiss()
	point_from_external_input(snapshot_id u64, row u32, character u32) Point
	buffer_point_to_anchor(editor_id u64, buffer_id u64, point Point) ?Anchor
	clip_point_left(snapshot_id u64, point Point) Point
	anchor_after(snapshot_id u64, point Point) Anchor
	highlighted_line_color() Color
	highlight_rows(editor_id u64, range AnchorRange, color Color, options RowHighlightOptions)
	request_center_autoscroll(editor_id u64)
	select_cursor_center_unfold(editor_id u64, anchor Anchor)
	focus_editor(editor_id u64)
	border_variant_color() Color
}
