// SPDX-License-Identifier: GPL-3.0-or-later
module editorcore

import rand

// editor.rs:8882. The workspace supplies the most recently active editor.
pub fn editor_toggle_focus(workspace_id u64, mut cx EditorContext) {
	item_id := cx.events_host.recent_active_editor or { return }
	mut request := EventHostRequest{
		operation:    .activate_workspace_item
		workspace_id: workspace_id
		properties:   {
			'item_id':       item_id.str()
			'activate_pane': 'true'
			'focus_item':    'true'
		}
	}
	request.id = cx.request(EditorRequest{ workspace_id: workspace_id, kind: 'events.activate_workspace_item', payload: request.properties.clone() })
	cx.events_host.requests << request
}

pub fn (mut editor Editor) set_gutter_hovered(hovered bool, mut cx EditorContext) {
	if hovered != editor.events.gutter_hovered {
		editor.events.gutter_hovered = hovered
		cx.notify(editor.id)
	}
}

pub fn (mut editor Editor) insert_blocks(blocks []EventBlock, autoscroll ?Autoscroll, mut cx EditorContext) []u64 {
	mut ids := []u64{cap: blocks.len}
	mut inserted := []EventBlock{cap: blocks.len}
	for block in blocks {
		mut owned := block.clone()
		owned.id = editor.events.next_block_id
		editor.events.next_block_id++
		ids << owned.id
		inserted << owned.clone()
		editor.events.blocks[owned.id] = owned
	}
	mut request := EventHostRequest{ operation: .insert_blocks, ids: ids.clone(), blocks: inserted }
	editor.event_request(mut request, mut cx)
	editor.event_external(.inlay_visibility_changed, 0, mut cx)
	editor.event_autoscroll(autoscroll)
	cx.notify(editor.id)
	return ids
}

pub fn (mut editor Editor) resize_blocks(heights map[u64]int, autoscroll ?Autoscroll, mut cx EditorContext) {
	mut properties := map[string]string{}
	for id, height in heights {
		if id in editor.events.blocks { editor.events.blocks[id].height = height }
		properties[id.str()] = height.str()
	}
	mut request := EventHostRequest{ operation: .resize_blocks, properties: properties }
	editor.event_request(mut request, mut cx)
	editor.event_autoscroll(autoscroll)
	cx.notify(editor.id)
}

pub fn (mut editor Editor) replace_blocks(renderers map[u64]string, autoscroll ?Autoscroll, mut cx EditorContext) {
	mut properties := map[string]string{}
	for id, renderer in renderers {
		if id in editor.events.blocks { editor.events.blocks[id].renderer = renderer.clone() }
		properties[id.str()] = renderer.clone()
	}
	mut request := EventHostRequest{ operation: .replace_blocks, properties: properties }
	editor.event_request(mut request, mut cx)
	editor.event_autoscroll(autoscroll)
	cx.notify(editor.id)
}

pub fn (mut editor Editor) remove_blocks(ids []u64, autoscroll ?Autoscroll, mut cx EditorContext) {
	for id in ids { editor.events.blocks.delete(id) }
	mut request := EventHostRequest{ operation: .remove_blocks, ids: ids.clone() }
	editor.event_request(mut request, mut cx)
	editor.event_external(.inlay_visibility_changed, 0, mut cx)
	editor.event_autoscroll(autoscroll)
	cx.notify(editor.id)
}

pub fn (editor &Editor) row_for_block(block_id u64) ?int {
	block := editor.events.blocks[block_id] or { return none }
	return block.display_row
}

pub fn (mut editor Editor) set_focused_block(block_id u64) {
	editor.events.focused_block = block_id
}

pub fn (mut editor Editor) take_focused_block() ?u64 {
	result := editor.events.focused_block
	editor.events.focused_block = none
	return result
}

pub fn (editor &Editor) longest_row() int { return editor.display.longest_row() }

pub fn (editor &Editor) max_point() DisplayPoint { return editor.display.max_point() }

pub fn (editor &Editor) text() string { return editor.buffer.text.clone() }

pub fn (editor &Editor) is_empty() bool { return editor.buffer.text.len == 0 }

pub fn (editor &Editor) text_option() ?string {
	value := editor.buffer.text.trim_space()
	if value.len == 0 { return none }
	return value.clone()
}

pub fn (mut editor Editor) set_text(text string, mut window EditorWindow, mut cx EditorContext) {
	// The Rust operation deliberately requires a singleton buffer.
	if !editor.buffer.singleton {
		cx.errors << 'set_text requires a singleton buffer'
		return
	}
	editor.start_transaction_at(cx.now_ms, mut window, mut cx)
	editor.buffer.apply_edits([TextEdit{ range: OffsetRange{ start: 0, end: editor.buffer.text.len }, text: text.clone() }]) or {
		cx.errors << err.msg()
	}
	editor.display.buffer = editor.buffer.clone()
	editor.end_transaction_at(cx.now_ms, mut window, mut cx)
}

pub fn (editor &Editor) display_text() string { return editor.display.text() }

pub fn (mut editor Editor) create_minimap(mut window EditorWindow, mut cx EditorContext) {
	if cx.settings.minimap_enabled && editor.buffer.singleton {
		editor.initialize_new_minimap(mut window, mut cx)
	} else {
		editor.events.minimap = none
	}
}

pub fn (mut editor Editor) initialize_new_minimap(mut window EditorWindow, mut cx EditorContext) {
	child_value := Editor.new_internal(EditorMode{ kind: .minimap, parent_id: editor.id }, editor.buffer.clone(), none,
		editor.display.clone(), mut window, mut cx)
	mut child := &Editor{ ...child_value }
	child.scroll = editor.scroll.clone()
	child.events.text_style_refinement = EventTextStyleRefinement{ font_size: minimap_font_size, font_weight: 900, font_family: '.ZedMono' }
	child.update_minimap_configuration(cx)
	style := child.create_style(cx)
	child.style = style.clone()
	editor.events.minimap = EventMinimap{
		id:                     child.id
		parent_id:              editor.id
		buffer:                 child.buffer.clone()
		display:                child.display.clone()
		scroll:                 child.scroll.clone()
		text_style:             style.text.clone()
		current_line_highlight: child.state.current_line_highlight or { cx.settings.current_line_highlight.clone() }
	}
	cx.editors[child.id] = child
}

pub fn (mut editor Editor) update_minimap_configuration(cx &EditorContext) {
	value := cx.events_host.settings.minimap.current_line_highlight or { cx.settings.current_line_highlight.clone() }
	if editor.mode.kind == .minimap { editor.state.current_line_highlight = value.clone() }
	if mut minimap := editor.events.minimap {
		minimap.current_line_highlight = value.clone()
		editor.events.minimap = minimap
	}
}

pub fn (editor &Editor) minimap() ?EventMinimap {
	if !editor.events.minimap_visibility.visible() { return none }
	return editor.events.minimap
}

pub fn (mut editor Editor) set_masked(masked bool, mut cx EditorContext) {
	if masked != editor.events.masked {
		editor.events.masked = masked
		editor.display.masked = masked
	}
	cx.notify(editor.id)
}

pub fn (editor &Editor) target_file() ?BufferFile {
	buffer := editor.event_buffer_info(editor.event_active_buffer_id()) or { return none }
	file := buffer.file or { return none }
	if !file.local { return none }
	return file
}

pub fn (mut editor Editor) reveal_in_finder(mut cx EditorContext) {
	file := editor.target_file() or { return }
	if file.absolute_path.len == 0 { return }
	mut request := EventHostRequest{ operation: .reveal_path, text: file.absolute_path.clone(), project_id: editor.project_id or { 0 } }
	editor.event_request(mut request, mut cx)
}

pub fn (mut editor Editor) copy_path(mut cx EditorContext) {
	if file := editor.target_file() {
		if file.absolute_path.len > 0 {
			editor.event_clipboard(file.absolute_path, mut cx)
			return
		}
	}
	editor.event_propagate(mut cx)
}

pub fn (mut editor Editor) copy_relative_path(mut cx EditorContext) {
	if editor.project_id != none {
		if buffer := editor.event_buffer_info(editor.event_active_buffer_id()) {
			if file := buffer.file {
				editor.event_clipboard(file.path, mut cx)
				return
			}
		}
	}
	editor.event_propagate(mut cx)
}

fn event_file_name(file BufferFile) string {
	if file.file_name.len > 0 { return file.file_name.clone() }
	normalized := file.path.replace('\\', '/')
	return normalized.all_after_last('/').clone()
}

pub fn (mut editor Editor) copy_file_name_without_extension(mut cx EditorContext) {
	buffer := editor.event_buffer_info(editor.event_active_buffer_id()) or { return }
	file := buffer.file or { return }
	name := event_file_name(file)
	if dot := name.last_index('.') {
		if dot > 0 {
			editor.event_clipboard(name[..dot], mut cx)
			return
		}
	}
	if name.len > 0 { editor.event_clipboard(name, mut cx) }
}

pub fn (mut editor Editor) copy_file_name(mut cx EditorContext) {
	buffer := editor.event_buffer_info(editor.event_active_buffer_id()) or { return }
	file := buffer.file or { return }
	name := event_file_name(file)
	if name.len > 0 { editor.event_clipboard(name, mut cx) }
}

fn (editor &Editor) event_buffer_ranges(range OffsetRange) []EventDeletedRange {
	if editor.buffer.singleton {
		return [EventDeletedRange{ source: range, buffer_id: editor.buffer.id, range: range }]
	}
	mut results := []EventDeletedRange{}
	for excerpt in editor.buffer.excerpts {
		if range.end < excerpt.range.start || range.start > excerpt.range.end { continue }
		start := if range.start > excerpt.range.start { range.start } else { excerpt.range.start }
		end := if range.end < excerpt.range.end { range.end } else { excerpt.range.end }
		if start == end && range.start != range.end { continue }
		results << EventDeletedRange{
			source:    OffsetRange{ start: start, end: end }
			buffer_id: excerpt.buffer_id
			range:     OffsetRange{
				start: excerpt.buffer_range.start + start - excerpt.range.start
				end:   excerpt.buffer_range.start + end - excerpt.range.start
			}
		}
	}
	return results
}

pub fn (mut editor Editor) copy_file_location(mut cx EditorContext) {
	selection := editor.event_latest_selection() or { return }
	mut ranges := editor.event_buffer_ranges(selection.offsets(&editor.buffer))
	if ranges.len != 1 {
		head := editor.buffer.resolve_anchor(selection.head())
		ranges = editor.event_buffer_ranges(OffsetRange{ start: head, end: head })
	}
	if ranges.len == 0 || editor.project_id == none { return }
	location := ranges[0]
	info := editor.event_buffer_info(location.buffer_id) or { return }
	file := info.file or { return }
	snapshot := BufferSnapshot{ id: info.id, text: info.text.clone(), version: info.version }
	start := snapshot.offset_to_point(location.range.start)
	end := snapshot.offset_to_point(location.range.end)
	start_line := start.row + 1
	mut end_line := end.row + 1
	if end.column == 0 && end_line > start_line { end_line-- }
	text := if start_line == end_line {
		'${file.path}:${start_line}'
	} else {
		'${file.path}:${start_line}-${end_line}'
	}
	editor.event_clipboard(text, mut cx)
}

pub fn (mut editor Editor) insert_uuid_v4(mut window EditorWindow, mut cx EditorContext) {
	editor.insert_uuid(false, mut window, mut cx)
}

pub fn (mut editor Editor) insert_uuid_v7(mut window EditorWindow, mut cx EditorContext) {
	editor.insert_uuid(true, mut window, mut cx)
}

pub fn (mut editor Editor) insert_uuid(version_seven bool, mut window EditorWindow, mut cx EditorContext) {
	if editor.read_only { return }
	editor.start_transaction_at(cx.now_ms, mut window, mut cx)
	mut edits := []TextEdit{cap: editor.selections.len}
	for selection in editor.selections {
		uuid := if version_seven { rand.uuid_v7() } else { rand.uuid_v4() }
		edits << TextEdit{ range: selection.offsets(&editor.buffer), text: uuid }
	}
	editor.buffer.apply_edits(edits) or { cx.errors << err.msg() }
	editor.display.buffer = editor.buffer.clone()
	editor.end_transaction_at(cx.now_ms, mut window, mut cx)
	mut request := EventHostRequest{
		operation:  .refresh_edit_prediction
		flag:       true
		properties: {
			'reason':   'buffer_edit'
			'debounce': 'false'
		}
	}
	editor.event_request(mut request, mut cx)
}

pub fn (mut editor Editor) open_selections_in_multibuffer(mut cx EditorContext) {
	if !editor.buffer.singleton { return }
	workspace_id := editor.workspace_id or { return }
	mut ranges := []AnchorRange{cap: editor.selections.len}
	for selection in editor.selections {
		ranges << AnchorRange{ start: selection.start, end: selection.end }
	}
	mut request := EventHostRequest{
		operation:    .open_locations
		workspace_id: workspace_id
		buffer_id:    editor.buffer.id
		ranges:       ranges
		text:         "Selections for '${cx.events_host.title}'"
		properties:   {
			'preview': 'false'
			'split':   'false'
			'context': 'all'
		}
	}
	editor.event_request(mut request, mut cx)
}
