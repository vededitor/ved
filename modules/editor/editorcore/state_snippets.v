// SPDX-License-Identifier: GPL-3.0-or-later
module editorcore

// editor.rs:4902-4977
pub fn (editor &Editor) context_menu_visible() bool {
	if editor.state.edit_prediction_preview_active { return false }
	if menu := editor.state.context_menu { return menu.visible }
	return false
}

pub fn (editor &Editor) context_menu_origin() ?Anchor {
	if menu := editor.state.context_menu { return menu.origin }
	return none
}

pub fn (mut editor Editor) set_context_menu_options(options map[string]string) {
	editor.state.context_menu_options = options.clone()
}

pub fn (editor &Editor) current_user_player_color(cx &EditorContext) PlayerColor {
	if editor.is_read_only() { return cx.state_host.readonly_player }
	style := editor.style or { panic('Editor.style must be set before current_user_player_color') }
	return style.local_player
}

pub fn (mut editor Editor) render_context_menu(max_height_in_lines int, mut window EditorWindow, mut cx EditorContext) ?StateRenderedMenu {
	menu := editor.state.context_menu or { return none }
	if !menu.visible { return none }
	style := editor.style or { return none }
	editor.state_request('context_menu.render', {
		'menu_id':             menu.id.str()
		'max_height_in_lines': max_height_in_lines.str()
	}, mut cx)
	return StateRenderedMenu{ menu: menu, style: style, max_lines: max_height_in_lines }
}

pub fn (mut editor Editor) render_context_menu_aside(max_size StateSize, mut window EditorWindow, mut cx EditorContext) ?StateRenderedMenu {
	menu := editor.state.context_menu or { return none }
	if !menu.visible || !menu.has_aside { return none }
	editor.state_request('context_menu.render_aside', {
		'menu_id': menu.id.str()
		'width':   max_size.width.str()
		'height':  max_size.height.str()
	}, mut cx)
	return StateRenderedMenu{ menu: menu, style: editor.style or { EditorStyle{} }, max_size: max_size, aside: true }
}

pub fn (mut editor Editor) hide_context_menu(mut window EditorWindow, mut cx EditorContext) ?StateContextMenu {
	cx.notify(editor.id)
	for task in editor.state.completion_tasks { cx.cancelled_tasks << task }
	editor.state.completion_tasks.clear()
	menu := editor.state.context_menu
	editor.state.context_menu = none
	editor.state.stale_edit_prediction_in_menu = false
	editor.state_request('edit_prediction.update_visible', {}, mut cx)
	if previous := menu {
		if previous.kind == .completions {
			if provider := editor.state.completion_provider_id {
				editor.state_request('completion_provider.selection_changed', {
					'provider_id': provider.str()
					'selection':   'none'
				}, mut cx)
			}
		}
		return previous
	}
	return none
}

// editor.rs:4979-5011
pub fn (mut editor Editor) show_snippet_choices(choices []string, selection AnchorRange, mut cx EditorContext) {
	start := editor.buffer.state_underlying_anchor(selection.start) or { return }
	end := editor.buffer.state_underlying_anchor(selection.end) or { return }
	if start.buffer_id != end.buffer_id { return }
	if !editor.buffer.singleton && start.buffer_id !in editor.buffer.buffers { return }
	id := editor.state.next_completion_id
	editor.state.next_completion_id++
	mut scroll_handle := u64(0)
	if previous := editor.state.context_menu { scroll_handle = previous.primary_scroll_handle }
	editor.state.context_menu = StateContextMenu{
		id:                    id
		kind:                  .completions
		visible:               true
		origin:                selection.start
		choices:               choices.clone()
		buffer_id:             start.buffer_id
		buffer_range:          AnchorRange{ start: start, end: end }
		primary_scroll_handle: scroll_handle
		sort_order:            cx.state_host.settings.snippet_sort_order
	}
}

// editor.rs:5013-5181
pub fn (mut editor Editor) insert_snippet(insertion_ranges []OffsetRange, snippet Snippet, mut window EditorWindow, mut cx EditorContext) ! {
	editor.insert_snippet_with_autoindent(insertion_ranges, snippet, StateAutoindent{ kind: .block }, mut window, mut cx)!
}

pub fn (mut editor Editor) insert_snippet_with_autoindent(insertion_ranges []OffsetRange, snippet Snippet, autoindent_mode StateAutoindent, mut window EditorWindow, mut cx EditorContext) ! {
	mut edits := []TextEdit{}
	for range in insertion_ranges { edits << TextEdit{ range: range, text: snippet.text } }
	editor.state_apply_edits(edits, autoindent_mode, false, mut cx)!
	mut tabstop_ranges := [][]AnchorRange{}
	mut tabstop_choices := []?[]string{}
	mut end_tabstops := []bool{}
	for tabstop in snippet.tabstops {
		mut end_tabstop := false
		if tabstop.ranges.len > 0 {
			first := tabstop.ranges[0]
			end_tabstop = first.start == first.end && first.start == snippet.text.len
		}
		mut ranges := []AnchorRange{}
		for range in tabstop.ranges {
			mut delta := 0
			for insertion_range in insertion_ranges {
				insertion_start := insertion_range.start + delta
				delta += snippet.text.len - (insertion_range.end - insertion_range.start)
				start := int_min(insertion_start + range.start, editor.buffer.text.len)
				end := int_min(insertion_start + range.end, editor.buffer.text.len)
				ranges << AnchorRange{ start: editor.buffer.anchor_before(start), end: editor.buffer.anchor_after(end) }
			}
		}
		ranges.sort(a.start.offset < b.start.offset)
		tabstop_ranges << ranges
		tabstop_choices << tabstop.choices
		end_tabstops << end_tabstop
	}
	if tabstop_ranges.len == 0 { return }
	first := tabstop_ranges[0].clone()
	// Reverse order so that the first range is the newest created selection.
	// Completions will use it and autoscroll will prioritize it.
	editor.state_select_ranges(first.reverse(), mut cx)
	if choices := tabstop_choices[0] {
		if first.len > 0 { editor.show_snippet_choices(choices, first[0], mut cx) }
	}
	// If we're already at the last tabstop and it's at the end of the snippet,
	// we're done, we don't need to keep the state around.
	if !end_tabstops[0] {
		editor.state.snippet_stack << StateSnippetState{ active_index: 0, ranges: tabstop_ranges, choices: tabstop_choices }
	}
	// Check whether the just-entered snippet ends with an auto-closable bracket.
	if editor.state.autoclose_regions.len == 0 {
		for selection in editor.selections {
			head := editor.buffer.resolve_anchor(selection.head())
			if editor.language_at(head, cx) == none { continue }
			mut max_lookup_length := 0
			for pair in cx.state_host.settings.brackets {
				max_lookup_length = int_max(max_lookup_length, int_max(pair.start.runes().len, pair.end.runes().len))
			}
			if max_lookup_length == 0 { continue }
			next_runes := editor.buffer.text[head..].runes()
			previous_runes := editor.buffer.text[..head].runes().reverse()
			next_text := next_runes[..int_min(max_lookup_length, next_runes.len)].string()
			prev_text := previous_runes[..int_min(max_lookup_length, previous_runes.len)].string()
			for pair in cx.state_host.settings.brackets {
				if pair.enabled && pair.close && prev_text.starts_with(pair.start) && next_text.starts_with(pair.end) {
					if editor.state.use_autoclose && cx.state_host.settings.use_autoclose {
						anchor := editor.buffer.anchor_after(head)
						editor.state.autoclose_regions << StateAutocloseRegion{ selection_id: selection.id, range: AnchorRange{ start: anchor, end: anchor }, pair: pair }
					}
					break
				}
			}
		}
	}
}

fn (mut editor Editor) state_select_ranges(ranges []AnchorRange, mut cx EditorContext) {
	for selection in editor.selections {
		if cx.state_host.next_selection_id <= selection.id {
			cx.state_host.next_selection_id = selection.id + 1
		}
	}
	mut selections := []Selection{}
	for range in ranges {
		id := cx.state_host.next_selection_id
		cx.state_host.next_selection_id++
		selections << Selection{ id: id, start: range.start, end: range.end }
	}
	selections.sort(a.start.offset < b.start.offset)
	editor.selections = selections
	editor.state.pending_selection = none
	cx.emit(EditorEvent{ editor_id: editor.id, kind: 'selections_changed', local: true })
}

// editor.rs:5183-5246
pub fn (mut editor Editor) move_to_next_snippet_tabstop(mut window EditorWindow, mut cx EditorContext) bool {
	return editor.move_to_snippet_tabstop(.right, mut window, mut cx)
}

pub fn (mut editor Editor) move_to_prev_snippet_tabstop(mut window EditorWindow, mut cx EditorContext) bool {
	return editor.move_to_snippet_tabstop(.left, mut window, mut cx)
}

pub fn (mut editor Editor) move_to_snippet_tabstop(bias Bias, mut window EditorWindow, mut cx EditorContext) bool {
	if editor.state.snippet_stack.len == 0 { return false }
	mut snippet := editor.state.snippet_stack.pop()
	if bias == .left {
		if snippet.active_index > 0 {
			snippet.active_index--
		} else {
			editor.state.snippet_stack << snippet
			return false
		}
	} else {
		if snippet.active_index + 1 < snippet.ranges.len {
			snippet.active_index++
		} else {
			editor.state.snippet_stack << snippet
			return false
		}
	}
	if snippet.active_index >= 0 && snippet.active_index < snippet.ranges.len {
		current_ranges := snippet.ranges[snippet.active_index]
		// Reverse order so that the first range is the newest created selection.
		// Completions will use it and autoscroll will prioritize it.
		editor.state_select_ranges(current_ranges.reverse(), mut cx)
		if snippet.active_index < snippet.choices.len {
			if choices := snippet.choices[snippet.active_index] {
				if current_ranges.len > 0 {
					editor.show_snippet_choices(choices, current_ranges[0], mut cx)
				}
			}
		}
		// If snippet state is not at the last tabstop, push it back on the stack
		if snippet.active_index + 1 < snippet.ranges.len { editor.state.snippet_stack << snippet }
		return true
	}
	return false
}
