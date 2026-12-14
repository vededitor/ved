// SPDX-License-Identifier: GPL-3.0-or-later
module editorcore

import os
import encoding.utf8

fn editing_trim_end(text string) string {
	chars := text.runes()
	mut end := chars.len
	for end > 0 && utf8.is_space(chars[end - 1]) { end-- }
	return chars[..end].string()
}

// editor.rs:6027.
pub fn (e &Editor) enable_wrap_selections_in_tag(cx &EditorContext) bool {
	if e.buffer.singleton && !cx.editing_host.language.has_wrap && !cx.editing_host.diff_base_has_wrap {
		return false
	}
	for selection in e.selections {
		language := e.editing_language_at(e.buffer.resolve_anchor(selection.start), cx)
		if language.has_wrap { return true }
	}
	return false
}

// editor.rs:6053. Pairs of anchors retain both insertion boundaries while
// prefix/suffix lengths locate the two editable tag-name cursors afterward.
pub fn (mut e Editor) wrap_selections_in_tag(mut window EditorWindow, mut cx EditorContext) {
	if e.is_read_only() { return }
	mut edits := []TextEdit{}
	mut boundaries := []EditingTagBoundary{}
	for selection in e.selections {
		range := selection.offsets(&e.buffer)
		language := e.editing_language_at(range.start, &cx)
		if !language.has_wrap { continue }
		open := language.wrap_start_prefix + language.wrap_start_suffix
		close := language.wrap_end_prefix + language.wrap_end_suffix
		boundaries << EditingTagBoundary{ start: e.buffer.anchor_before(range.start), end: e.buffer.anchor_after(range.end), prefix_len: language.wrap_start_prefix.len, suffix_len: language.wrap_end_suffix.len }
		edits << TextEdit{ range: OffsetRange{ start: range.start, end: range.start }, text: open }
		edits << TextEdit{ range: OffsetRange{ start: range.end, end: range.end }, text: close }
	}
	if edits.len == 0 { return }
	e.editing_begin(mut window, mut cx)
	e.editing_apply(edits, mut cx)
	mut cursors := []EditingOffsetSelection{}
	for boundary in boundaries {
		start := e.buffer.resolve_anchor(boundary.start) + boundary.prefix_len
		end := editing_saturating_sub(e.buffer.resolve_anchor(boundary.end), boundary.suffix_len)
		cursors << EditingOffsetSelection{ id: e.editing.next_selection_id, range: OffsetRange{ start: start, end: start } }
		e.editing.next_selection_id++
		cursors << EditingOffsetSelection{ id: e.editing.next_selection_id, range: OffsetRange{ start: end, end: end } }
		e.editing.next_selection_id++
	}
	e.editing_select_offsets(cursors, true, mut cx)
	e.editing_end(mut window, mut cx)
}

pub struct EditingTagBoundary {
pub:
	start      Anchor
	end        Anchor
	prefix_len int
	suffix_len int
}

// editor.rs:6127. Permanent read-only capability cannot be toggled away.
pub fn (mut e Editor) toggle_read_only(mut window EditorWindow, mut cx EditorContext) {
	if !e.buffer.singleton { return }
	match e.buffer.capability {
		'read_write' {
			e.buffer.capability = 'read'
			e.buffer.read_only = true
		}
		'read' {
			e.buffer.capability = 'read_write'
			e.buffer.read_only = false
		}
		else { return }
	}
	e.read_only = e.buffer.read_only
	e.editing_effect('buffer_set_capability', {
		'capability': e.buffer.capability
	}, mut cx)
}

pub fn (mut e Editor) reload_file(mut window EditorWindow, mut cx EditorContext) {
	project := e.project_id or { return }
	cx.request(EditorRequest{
		editor_id:  e.id
		project_id: project
		kind:       'reload_file'
		payload:    {
			'detach_and_notify_error': 'true'
		}
	})
}

// editor.rs:6155. Canonical path wins over the worktree-derived absolute path;
// opening a terminal uses the containing directory, never the file itself.
pub fn (mut e Editor) open_active_item_in_terminal(mut window EditorWindow, mut cx EditorContext) {
	buffer_id := e.active_buffer(&cx) or { return }
	project_id := e.project_id or { return }
	mut path := ''
	for buffer in cx.editing_host.buffers {
		if buffer.id == buffer_id {
			path = if buffer.canonical_path.len > 0 {
				buffer.canonical_path.clone()
			} else {
				buffer.path.clone()
			}
			break
		}
	}
	if path.len == 0 {
		if buffer := e.buffer.buffers[buffer_id] {
			if file := buffer.file { path = file.absolute_path.clone() }
		}
	}
	if path.len == 0 {
		if file := e.buffer.file { path = file.absolute_path.clone() }
	}
	if path.len == 0 { return }
	parent := os.dir(path)
	cx.request(EditorRequest{
		editor_id:  e.id
		project_id: project_id
		kind:       'open_terminal'
		payload:    {
			'working_directory': parent
			'local':             'false'
		}
	})
}

// editor.rs:6184.
pub fn (mut e Editor) set_gutter_context_menu(display_row int, position ?Anchor, clicked_point PixelPoint, mut window EditorWindow, mut cx EditorContext) {
	source := e.display.anchor_at(DisplayPoint{ row: display_row, column: 0 }, .left)
	anchor := position or { source }
	buffer_position := cx.editing_host.buffer_position(anchor, &e.buffer) or { return }
	mut worktree_backed := false
	for buffer in cx.editing_host.buffers {
		if buffer.id == buffer_position.buffer_id && buffer.has_worktree_file {
			worktree_backed = true
			break
		}
	}
	if buffer := e.buffer.buffers[buffer_position.buffer_id] {
		if file := buffer.file { worktree_backed = file.worktree_id != 0 }
	}
	if e.buffer.singleton {
		if file := e.buffer.file { worktree_backed = file.worktree_id != 0 }
	}
	if !worktree_backed { return }
	mut menu := e.gutter_context_menu(anchor, display_row, mut window, mut cx)
	menu.x = clicked_point.x
	menu.y = clicked_point.y
	e.state.mouse_context_menu = menu
	cx.request(EditorRequest{
		editor_id: e.id
		kind:      'pin_mouse_context_menu'
		ranges:    [AnchorRange{ start: source, end: source }]
		payload:   {
			'x': clicked_point.x.str()
			'y': clicked_point.y.str()
		}
	})
}

// editor.rs:6222. The block owns its prompt; callback closures are represented
// by owned V function values, and rendering supplies margins on every frame.
pub fn (mut e Editor) add_edit_block(anchor Anchor, base_text string, placeholder_text string, confirm ?PromptEditorCallback, cancel ?PromptEditorCallback, mut window EditorWindow, mut cx EditorContext) u64 {
	mut prompt_editor := PromptEditor.new_prompt(e.id, placeholder_text.clone(), base_text.clone(), mut window, mut cx)
	if callback := confirm { prompt_editor.on_confirm(callback) }
	if callback := cancel { prompt_editor.on_cancel(callback) }
	id := prompt_editor.prompt_id
	height := if child := cx.editors[id] {
		child.buffer.max_point().row + 3
	} else {
		base_text.count('\n') + 3
	}
	ids := e.insert_blocks([EventBlock{ position: anchor, height: height, style: 'sticky', placement: 'above', priority: 0, renderer: 'editing_prompt:${id}' }], none, mut cx)
	block_id := if ids.len > 0 { ids[0] } else { u64(0) }
	prompt_editor.add_block_ids(ids.clone())
	window.focused_handle = prompt_editor.focus_handle(&cx)
	e.editing.prompts[id] = EditingPrompt{ id: id, block_id: block_id, position: anchor, placeholder: placeholder_text, text: base_text, height: height, editor: prompt_editor }

	return id
}

// editor.rs:6272.
pub fn (mut e Editor) add_edit_breakpoint_block(anchor Anchor, breakpoint EditingBreakpoint, kind EditingBreakpointEditKind, mut window EditorWindow, mut cx EditorContext) u64 {
	base_text := match kind {
		.log_message { breakpoint.log_message or { '' } }
		.condition { breakpoint.condition or { '' } }
		.hit_condition { breakpoint.hit_condition or { '' } }
		else { '' }
	}
	placeholder := match kind {
		.log_message {
			'Message to log when a breakpoint is hit. Expressions within {} are interpolated.'
		}
		.condition { 'Condition when a breakpoint is hit. Expressions within {} are interpolated.' }
		.hit_condition { 'How many breakpoint hits to ignore' }
		else { '' }
	}
	callback := fn [anchor, breakpoint, kind] (message string, mut editor Editor, mut context EditorContext) {
		editor.edit_breakpoint_at_anchor(anchor, breakpoint.clone(), EditingBreakpointEdit{ kind: kind, value: message }, mut context)
	}
	id := e.add_edit_block(anchor, base_text, placeholder, callback, none, mut window, mut cx)

	return id
}

pub fn (mut e Editor) complete_edit_prompt(id u64, text string, cancelled bool, mut window EditorWindow, mut cx EditorContext) {
	prompt := e.editing.prompts[id] or { return }
	e.editing.prompts.delete(id)
	if cancelled {
		if callback := prompt.editor.cancel_callback { callback(text.clone(), mut e, mut cx) }
	} else {
		if callback := prompt.editor.confirm_callback { callback(text.clone(), mut e, mut cx) }
	}
	window.focused_handle = e.focus_handle

	e.remove_blocks([prompt.block_id], none, mut cx)
}

fn (mut e Editor) editing_context_menu_select(direction string, mut window EditorWindow, mut cx EditorContext) {
	if menu := e.state.context_menu {
		cx.request(EditorRequest{
			editor_id: e.id
			kind:      'context_menu_select'
			payload:   {
				'menu_id':             menu.id.str()
				'direction':           direction
				'completion_provider': 'editor'
			}
		})
	}
}

pub fn (mut e Editor) context_menu_first(mut window EditorWindow, mut cx EditorContext) {
	e.editing_context_menu_select('first', mut window, mut cx)
}

pub fn (mut e Editor) context_menu_prev(mut window EditorWindow, mut cx EditorContext) {
	e.editing_context_menu_select('previous', mut window, mut cx)
}

pub fn (mut e Editor) context_menu_next(mut window EditorWindow, mut cx EditorContext) {
	e.editing_context_menu_select('next', mut window, mut cx)
}

pub fn (mut e Editor) context_menu_last(mut window EditorWindow, mut cx EditorContext) {
	e.editing_context_menu_select('last', mut window, mut cx)
}

// editor.rs:8124 and 8140. A present signature popover has at least one item.
pub fn (mut e Editor) signature_help_prev(mut window EditorWindow, mut cx EditorContext) {
	if cx.editing_host.signature_help_count <= 0 { return }
	cx.editing_host.signature_help_active = if cx.editing_host.signature_help_active == 0 {
		cx.editing_host.signature_help_count - 1
	} else {
		cx.editing_host.signature_help_active - 1
	}
	cx.notify(e.id)
}

pub fn (mut e Editor) signature_help_next(mut window EditorWindow, mut cx EditorContext) {
	if cx.editing_host.signature_help_count <= 0 { return }
	cx.editing_host.signature_help_active = if cx.editing_host.signature_help_active + 1 == cx.editing_host.signature_help_count {
		0
	} else {
		cx.editing_host.signature_help_active + 1
	}
	cx.notify(e.id)
}

pub fn (mut e Editor) show_character_palette(mut window EditorWindow, mut cx EditorContext) {
	e.editing_effect('window_show_character_palette', map[string]string{}, mut cx)
}

pub fn (e &Editor) supports_minimap(cx &EditorContext) bool {
	return !e.events.minimap_visibility.disabled() && e.buffer.singleton
}

pub fn (mut e Editor) toggle_minimap(mut window EditorWindow, mut cx EditorContext) {
	if e.supports_minimap(&cx) {
		e.events.minimap_visibility = e.events.minimap_visibility.toggle_visibility()
		e.editing_effect('set_minimap_visibility', {
			'visible': e.events.minimap_visibility.visible().str()
		}, mut cx)
	}
}

pub fn (mut e Editor) render_edit_prompt(id u64, margins EditorMargins, window &EditorWindow, cx &EditorContext) ?PromptRenderResult {
	stored := e.editing.prompts[id] or { return none }
	mut prompt := stored.clone()
	prompt.editor.editor_margins = margins
	result := prompt.editor.render(window, cx)
	e.editing.prompts[id] = prompt
	return result
}
