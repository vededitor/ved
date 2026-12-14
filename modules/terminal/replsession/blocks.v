// SPDX-License-Identifier: GPL-3.0-or-later
module replsession

import sync.arc

pub fn new_editor_block(weak_editor WeakEntity, code_range AnchorRange, status ExecutionStatus, on_close arc.Arc[CloseBlockAction], api &NativeApi) !EditorBlock {
	mut editor := weak_editor.upgrade() or { return error('editor is not open') }
	defer { editor.release() }
	mut workspace := api.editor_workspace(&editor) or { return error('workspace dropped') }
	defer { workspace.release() }
	execution_view := api.new_execution_view(status, workspace.downgrade())
	buffer := api.editor_buffer(&editor)
	initial := api.buffer_snapshot(&buffer)
	end_point := api.anchor_to_point(code_range.end, &initial)
	next_row_start := Point{ row: end_point.row + 1, column: 0 }
	if point_after(next_row_start, initial.max_point) {
		api.edit_buffer(&buffer, TextEdit{ start: initial.max_point, end: initial.max_point, text: '\n' })
	}
	// Re-read snapshot after potential buffer edit and create a fresh anchor for
	// block placement. Using anchor_before (Bias::Left) ensures the anchor stays
	// at the end of the code line regardless of whether we inserted a newline.
	snapshot := api.buffer_snapshot(&buffer)
	placement := api.anchor_before(&snapshot, end_point)
	invalidation := api.anchor_before(&snapshot, next_row_start)
	// Take up at least one height for status, allow the editor to determine the real height based on the content from render
	block := BlockProperties{ below: placement, height: 1, sticky: true, renderer: create_output_area_renderer(execution_view.clone(), on_close), priority: 0 }
	block_id := api.insert_block(&editor, block)
	return EditorBlock{ code_range: code_range, invalidation_anchor: invalidation, block_id: block_id, execution_view: execution_view }
}

fn point_after(first Point, second Point) bool {
	return first.row > second.row || (first.row == second.row && first.column > second.column)
}

pub fn (mut block EditorBlock) handle_message(message &Message, api &NativeApi) {
	if message.content.kind == .input_request {
		api.handle_input_request(&block.execution_view, message)
	} else {
		api.push_message(&block.execution_view, &message.content)
	}
}

pub fn create_output_area_renderer(execution_view Entity, on_close arc.Arc[CloseBlockAction]) OutputRenderer {
	return OutputRenderer{ state: arc.new(OutputRendererState{ execution_view: execution_view, on_close: on_close }) }
}

pub fn (renderer &OutputRenderer) render(context &BlockContext) OutputElement {
	state := renderer.state.get()
	height := context.text_line_height
	max_height := if context.output_max_height_lines > 0 {
		?f32(height * f32(context.output_max_height_lines))
	} else {
		?f32(none)
	}
	// 2px is a magic number to nudge the button just a bit closer to
	// the line number start
	button := CloseButton{ id: 'close_output_area', tooltip: 'Close output area', icon: 'Close', icon_size: 'Small', icon_color: 'Muted', button_size: 'Compact', shape: 'Square', absolute: true, horizontal: true, centered: true, flex_none: true, top: height / 2, right: context.gutter_width / 2 - height / 2 - 2, width: height, height: height, block_id: context.block_id, action: state.on_close.clone() }
	return OutputElement{ id: context.block_id, block_mouse_except_scroll: true, flex: true, items_start: true, min_height: height, full_width: true, border_y: 1, border_color: context.border_color.clone(), background_color: context.background_color.clone(), gutter_relative: true, gutter_width: context.gutter_width, gutter_height: height * 2, close_button: button, scroll_id: 'output-scroll', scroll_flex: 1, overflow_x_hidden: true, padding_y: height / 2, margin_right: context.right_margin, padding_right_units: 2, max_height: max_height, overflow_y_scroll: max_height != none, execution_view: state.execution_view.clone() }
}

pub fn (action &CloseBlockAction) run(block_id u64) {
	action.api.update_session(&action.session, SessionUpdate{ kind: .close_block, message_id: action.message_id.clone() })
	mut editor := action.editor.upgrade() or { return }
	defer { editor.release() }
	action.api.remove_blocks(&editor, [block_id])
	action.api.remove_gutter_highlights(&editor, [action.code_range])
}

fn remove_block(mut session Session, message_id string) []EditorBlock {
	if message_id !in session.blocks { return []EditorBlock{} }
	block := session.blocks[message_id] or { return []EditorBlock{} }
	session.blocks.delete(message_id)
	return [block]
}

fn block_removal_effects(session &Session, blocks []u64, inlays []u64, ranges []AnchorRange, always_blocks bool) {
	mut editor := session.editor.upgrade() or { return }
	defer { editor.release() }
	if always_blocks || blocks.len > 0 { session.api.remove_blocks(&editor, blocks) }
	if inlays.len > 0 { session.api.splice_inlays(&editor, inlays, []Inlay{}) }
	if ranges.len > 0 { session.api.remove_gutter_highlights(&editor, ranges) }
}

pub fn (mut session Session) on_buffer_event(buffer Entity, event BufferEvent) {
	if event != .edited { return }
	snapshot := session.api.buffer_snapshot(&buffer)
	mut block_ids := []u64{}
	mut ranges := []AnchorRange{}
	mut keys := []string{}
	for id in session.blocks.keys() {
		block := block_metadata(session.blocks[id] or { continue })
		if !session.api.anchor_valid(block.invalidation_anchor, &snapshot) {
			if block.block_id !in block_ids { block_ids << block.block_id }
			ranges << block.code_range
			keys << id.clone()
		}
	}
	for id in keys { session.blocks.delete(id) }
	mut inlays := []u64{}
	mut inlay_keys := []string{}
	for id, inlay in session.result_inlays {
		start := session.api.anchor_to_offset(inlay.code_range.start, &snapshot)
		end := session.api.anchor_to_offset(inlay.code_range.end, &snapshot)
		current := if end > start { end - start } else { u64(0) }
		if current != inlay.original_len {
			inlays << inlay.id
			ranges << inlay.code_range
			inlay_keys << id.clone()
			keys << id.clone()
		}
	}
	for id in inlay_keys { session.result_inlays.delete(id) }
	if block_ids.len > 0 || inlays.len > 0 || ranges.len > 0 {
		block_removal_effects(session, block_ids, inlays, ranges, false)
		session.api.notify(&session.identity)
	}
}

pub fn (mut session Session) replace_block_with_inlay(message_id string, text string) {
	mut blocks := remove_block(mut session, message_id)
	if blocks.len == 0 { return }
	replace_owned_block_with_inlay(mut session, blocks.pop(), message_id, text)
}

fn replace_owned_block_with_inlay(mut session Session, block EditorBlock, message_id string, text string) {
	mut editor := session.editor.upgrade() or { return }
	defer { editor.release() }
	replace_removed_block_with_inlay(mut session, block, &editor, message_id, text)
}

fn replace_removed_block_with_inlay(mut session Session, block EditorBlock, editor &Entity, message_id string, text string) {
	code_range := block.code_range
	session.api.remove_blocks(editor, [block.block_id])
	buffer := session.api.editor_buffer(editor)
	snapshot := session.api.buffer_snapshot(&buffer)
	start := session.api.anchor_to_offset(code_range.start, &snapshot)
	end := session.api.anchor_to_offset(code_range.end, &snapshot)
	original_len := if end > start { end - start } else { u64(0) }
	point := session.api.anchor_to_point(code_range.end, &snapshot)
	position := session.api.anchor_after(&snapshot, point)
	id := session.next_inlay_id
	session.next_inlay_id++
	session.api.splice_inlays(editor, []u64{}, [Inlay{ id: id, position: position, text: '    ${text}' }])
	session.result_inlays[message_id.clone()] = ResultInlay{ id: id, code_range: code_range, original_len: original_len }
	session.api.insert_gutter_highlight(editor, code_range)
	session.api.notify(&session.identity)
}

pub fn (mut session Session) clear_outputs() {
	mut blocks := []u64{}
	for id in session.blocks.keys() {
		block := block_metadata(session.blocks[id] or { continue })
		if block.block_id !in blocks { blocks << block.block_id }
	}
	mut inlays := []u64{}
	for _, inlay in session.result_inlays { inlays << inlay.id }
	clear_editor_outputs(session, blocks, inlays)
	session.blocks.clear()
	session.result_inlays.clear()
}

fn clear_editor_outputs(session &Session, blocks []u64, inlays []u64) {
	mut editor := session.editor.upgrade() or { return }
	defer { editor.release() }
	session.api.remove_blocks(&editor, blocks)
	session.api.splice_inlays(&editor, inlays, []Inlay{})
	session.api.clear_gutter_highlights(&editor)
}

pub fn (mut session Session) clear_output_at_position(position Anchor) {
	mut editor := session.editor.upgrade() or { return }
	defer { editor.release() }
	buffer := session.api.editor_buffer(&editor)
	snapshot := session.api.buffer_snapshot(&buffer)
	mut message_id := []string{}
	mut removed_block_id := u64(0)
	mut range := AnchorRange{}
	for id in session.blocks.keys() {
		block := block_metadata(session.blocks[id] or { continue })
		if session.api.range_includes(block.code_range, position, &snapshot) {
			message_id = [id.clone()]
			removed_block_id = block.block_id
			range = block.code_range
			break
		}
	}
	if message_id.len == 0 { return }
	mut inlays := []u64{}
	if inlay := session.result_inlays[message_id[0]] { inlays << inlay.id }
	session.blocks.delete(message_id[0].clone())
	if inlays.len > 0 { session.result_inlays.delete(message_id[0]) }
	block_removal_effects(session, [removed_block_id], inlays, [range], true)
	session.api.notify(&session.identity)
}

struct BlockMetadata implements Copy {
	code_range          AnchorRange
	invalidation_anchor Anchor
	block_id            u64
}

fn block_metadata(block EditorBlock) BlockMetadata {
	return BlockMetadata{ code_range: block.code_range, invalidation_anchor: block.invalidation_anchor, block_id: block.block_id }
}
