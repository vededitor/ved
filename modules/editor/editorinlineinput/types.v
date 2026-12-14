// SPDX-License-Identifier: GPL-3.0-or-later
// Translation of crates/editor/src/inline_input.rs.
module editorinlineinput

import sync.arc
import modules.gpui.gpuistyle

pub struct Resource implements Owned, Drop {
pub:
	id u64
	release fn (u64) = no_release
}
fn no_release(_ u64) {}
fn (mut resource Resource) drop() { if resource.id != 0 { resource.release(resource.id) } }
pub fn handle(id u64, release fn (u64)) arc.Arc[Resource] { return arc.new(Resource{id: id, release: release}) }
pub struct Anchor implements Copy { pub: id u64 }
pub struct Snapshot {
pub:
	rows map[u64]u32
	anchors_before_row map[u32]Anchor
	max_row u32
}
pub enum ScrollKind { fit center }
pub struct Autoscroll implements Copy { pub: kind ScrollKind anchor ?Anchor }
pub enum InlineInputHistoryDirection { older newer }
pub enum PreviewKind { text error }
pub struct InlineInputPreview implements IClone { pub: kind PreviewKind text string }
pub struct DisplayText { pub: text string height_in_lines u32 }
pub struct ByteRange implements Copy { pub: start int end int }
pub struct HighlightRun implements Copy { pub: range ByteRange highlight_id u32 }
pub struct Language implements IClone {
pub:
	resource arc.Arc[Resource]
	highlight fn (&Resource, &string, ByteRange) []HighlightRun = missing_highlight
}
fn missing_highlight(_ &Resource, _ &string, _ ByteRange) []HighlightRun { panic('editorinlineinput: connect Language.highlight_text_resolved') }
pub struct RenderedPreview implements IClone { pub: text string highlights []HighlightRun height_in_lines u32 is_error bool }

pub struct TaskSlot implements Owned { pub mut: tasks []Resource }
pub struct Callback implements IClone {
pub:
	resource arc.Arc[Resource]
	call fn (&Resource, mut Editor, string, &Host) TaskSlot = missing_callback
}
fn missing_callback(_ &Resource, mut _ Editor, _ string, _ &Host) TaskSlot { panic('editorinlineinput: connect callback') }

pub struct InputEventHandler implements IClone {
mut:
	on_change Callback
}

pub struct InlineInputState implements Owned {
pub:
	editor arc.Arc[Resource]
mut:
	block_id u64
	position Anchor
	confirm_tasks []Resource
	preview_tasks []Resource
	preview []InlineInputPreview
	preview_language []Language
	block_height u32
	history []string
	history_ix ?int
	draft string
	subscription Resource
	on_confirm Callback
	handler InputEventHandler
}
pub struct InlineInputView implements IClone {
pub:
	editor arc.Arc[Resource]
	block_id u64
	position Anchor
	preview []InlineInputPreview
	block_height u32
	history_ix ?int
	draft string
}
pub struct Editor implements Owned {
pub:
	id u64
pub mut:
	visible_line_count ?f64
mut:
	states []InlineInputState
}

// The shared render closure retains its child editor and preview. Explicit
// destruction releases owned aggregate members inside the Arc allocation.
pub struct BlockCapture implements Drop {
mut:
	inputs []arc.Arc[Resource]
	previews []RenderedPreview
}
fn (mut capture BlockCapture) drop() { capture.inputs.clear(); capture.previews.clear() }
pub struct RenderBlock implements IClone { capture arc.Arc[BlockCapture] }

// Player colors are a Copy snapshot. Syntax and status retain opaque shared
// native identity. Text style uses the complete existing GPUI translation.
pub struct PlayerColor implements Copy {
pub:
	cursor gpuistyle.Hsla
	background gpuistyle.Hsla
	selection gpuistyle.Hsla
}
pub struct EditorStyle implements IClone {
pub:
	background gpuistyle.Hsla
	local_player PlayerColor
	text gpuistyle.TextStyle
	scrollbar_width f32
	syntax arc.Arc[Resource]
	status arc.Arc[Resource]
}
pub struct BlockContext {
pub:
	anchor_x f32
	elevated_surface_background gpuistyle.Hsla
	transparent gpuistyle.Hsla
	error_color gpuistyle.Hsla
	muted_color gpuistyle.Hsla
	editor_style EditorStyle
	theme_syntax map[u32]gpuistyle.HighlightStyle
}
pub struct StyledHighlight implements Copy { pub: range ByteRange style gpuistyle.HighlightStyle }
pub struct StyledPreview { pub: text string style gpuistyle.TextStyle highlights []StyledHighlight }
pub struct RenderedBlock {
pub:
	vertical bool = true
	block_mouse_except_scroll bool = true
	full_width bool = true
	background gpuistyle.Hsla
	padding_left f32
	input arc.Arc[Resource]
	editor_style EditorStyle
	preview []StyledPreview
}

// Native callbacks must preserve source ordering, retain consumed render
// blocks, and route input events through the captured InputEventHandler. They implement the
// missing GPUI/window and editor-buffer services rather than target logic.
pub struct Host {
pub:
	resource arc.Arc[Resource]
	new_single_line fn (&Resource) arc.Arc[Resource] = missing_new
	set_placeholder fn (&Resource, u64, &string) = missing_text_ref
	set_text fn (&Resource, u64, string) = missing_text
	select_all fn (&Resource, u64) = missing_id
	text fn (&Resource, u64) string = missing_get_text
	subscribe fn (&Resource, u64, InputEventHandler) Resource = missing_subscribe
	insert_block fn (&Resource, u64, Anchor, RenderBlock, u32, Autoscroll) []u64 = missing_insert
	focus_input fn (&Resource, u64) = missing_id
	input_is_focused fn (&Resource, u64) bool = missing_focused
	focus_parent fn (&Resource, u64) = missing_id
	remove_block fn (&Resource, u64, u64, Autoscroll) = missing_remove
	replace_block fn (&Resource, u64, u64, RenderBlock) = missing_replace
	resize_block fn (&Resource, u64, u64, u32, ?Autoscroll) = missing_resize
	snapshot fn (&Resource, u64) Snapshot = missing_snapshot
	emit_focused_in fn (&Resource, u64) = missing_id
}
fn missing_new(_ &Resource) arc.Arc[Resource] { panic('editorinlineinput: connect Editor.single_line') }
fn missing_text_ref(_ &Resource, _ u64, _ &string) { panic('editorinlineinput: connect placeholder') }
fn missing_text(_ &Resource, _ u64, _ string) { panic('editorinlineinput: connect set_text') }
fn missing_id(_ &Resource, _ u64) { panic('editorinlineinput: connect native editor/window operation') }
fn missing_get_text(_ &Resource, _ u64) string { panic('editorinlineinput: connect text') }
fn missing_subscribe(_ &Resource, _ u64, _ InputEventHandler) Resource { panic('editorinlineinput: connect subscription') }
fn missing_insert(_ &Resource, _ u64, _ Anchor, _ RenderBlock, _ u32, _ Autoscroll) []u64 { panic('editorinlineinput: connect insert_blocks') }
fn missing_focused(_ &Resource, _ u64) bool { panic('editorinlineinput: connect focus state') }
fn missing_remove(_ &Resource, _ u64, _ u64, _ Autoscroll) { panic('editorinlineinput: connect remove_blocks') }
fn missing_replace(_ &Resource, _ u64, _ u64, _ RenderBlock) { panic('editorinlineinput: connect replace_blocks') }
fn missing_resize(_ &Resource, _ u64, _ u64, _ u32, _ ?Autoscroll) { panic('editorinlineinput: connect resize_blocks') }
fn missing_snapshot(_ &Resource, _ u64) Snapshot { panic('editorinlineinput: connect buffer snapshot') }
