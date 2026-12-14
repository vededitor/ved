// SPDX-License-Identifier: GPL-3.0-or-later
// Key routing joins translated buffer operations to actual platform events.
// Optional project services are not reported as successful no-op backends.
module editorui

import modules.application.editorapp
import modules.platform.native.editorplatform

// X11 key events also carry lock and pointer-button state.
const shortcut_modifier_mask = editorplatform.mod_shift | editorplatform.mod_control | editorplatform.mod_alt | editorplatform.mod_super

fn lower_key(key u64) u64 { return if key >= 65 && key <= 90 { key + 32 } else { key } }

fn (mut editor Editor) key_down(event &editorplatform.Event) ! {
	// X11 emits separate key presses from Shift_L through Hyper_R. Preserve
	// the caret and pending interactions until a shortcut or pointer event.
	if event.key >= 0xffe1 && event.key <= 0xffee { return }
	if editor.project_resize != none {
		editor.end_project_resize()
		if event.key == editorplatform.key_escape { return }
	}
	editor.cancel_document_scrollbar_drag()
	editor.cancel_tab_drag()
	editor.cancel_text_drag()
	editor.mouse_selection = MouseSelection{}
	$if macos {
		if editor.prompt == .none && !editor.project.focused && editor.search_view_active()
			&& !editor.project_search.forwarding {
			editor.sync_search_view_focus()
		}
	}
	modifiers := event.modifiers & shortcut_modifier_mask
	shift := modifiers & editorplatform.mod_shift != 0
	control := modifiers & (editorplatform.mod_control | editorplatform.mod_super) != 0
	alt := modifiers & editorplatform.mod_alt != 0
	key := lower_key(event.key)
	$if macos {
		if editor.chord_key(key, modifiers)! { return }
	}
	// Saving an existing document does not change a pending paste's target.
	// Save As invalidates it when it opens its prompt, like other context moves.
	paste_key := key == `v` && (!alt || (!shift && editor.prompt == .none))
	if !(control && (paste_key || (!alt && key == `s`))) { editor.cancel_paste() }
	$if macos {
		if key == `g` && modifiers == editorplatform.mod_control {
			match editor.prompt {
				.none {
					editor.run_command(.go_to_line)!
					return
				}
				.go_to_line {
					editor.cancel_prompt()
					return
				}
				else {}
			}
		}
	}
	$if macos {
		if editor.prompt == .tab_switcher {
			editor.tab_switcher_key(key, modifiers)
			return
		}
		// Zed's Ctrl+Tab opens the tab switcher, and Cmd+} and Cmd+{ or
		// Alt+Cmd+Right and Left activate the next and previous tabs.
		if editor.prompt == .none && key == editorplatform.key_tab
			&& modifiers & ~editorplatform.mod_shift == editorplatform.mod_control {
			editor.begin_tab_switcher(shift, modifiers)
			return
		}
		cmd_shift := editorplatform.mod_super | editorplatform.mod_shift
		cmd_alt := editorplatform.mod_super | editorplatform.mod_alt
		// Zed's Ctrl+- and Ctrl+_ go back and forward.
		// AppKit reports Ctrl+Shift+- as `_`.
		if editor.prompt == .none && key in [u64(`-`), `_`] && modifiers & ~editorplatform.mod_shift == editorplatform.mod_control {
			editor.run_command(if shift || key == `_` { .go_forward } else { .go_back })!
			return
		}
		// Zed's Alt+Cmd+[ and ] fold and unfold; Ctrl+Alt keeps zed.v's
		// Go Back and Go Forward.
		if editor.prompt == .none && !editor.project.focused && modifiers == cmd_alt && key in [`[`, `]`] {
			editor.run_command(if key == `[` { .fold } else { .unfold })!
			return
		}
		// AppKit reports Cmd+Shift+[ and ] as { and }.
		if (modifiers == cmd_shift && key in [u64(`[`), `]`, `{`, `}`])
			|| (modifiers == cmd_alt && key in [editorplatform.key_left, editorplatform.key_right]) {
			editor.run_command(if key in [u64(`[`), `{`, editorplatform.key_left] { .previous_tab } else { .next_tab })!
			return
		}
	}
	if control && !alt && shift && key == `p` {
		match editor.prompt {
			.none {
				editor.begin_command_palette()
				return
			}
			.command_palette {
				editor.cancel_prompt()
				return
			}
			else {}
		}
	}
	if control && alt && !shift && key in [`[`, `]`, `p`] {
		if editor.prompt == .none {
			command := match key {
				`[` { EditorCommand.go_back }
				`]` { EditorCommand.go_forward }
				else { EditorCommand.switch_last_active_tab }
			}
			editor.run_command(command)!
		}
		return
	}
	if editor.prompt != .none {
		editor.prompt_key(event, control && !alt, shift)!
		return
	}
	// Switching tabs must not collapse selections in the tab we leave.
	if control && !alt && key == editorplatform.key_tab {
		editor.run_command(if shift { .previous_tab } else { .next_tab })!
		return
	}
	if control && !alt && !shift && key >= `1` && key <= `9` {
		editor.activate_tab_number(int(key - `0`))
		return
	}
	shortcut := if control && !alt { shortcut_command(key, shift) } else { ?EditorCommand(none) }
	if command := shortcut {
		// Keep all selections and the visual caret position until navigation commits.
		if command in [.go_to_line, .open_path, .find_file, .go_to_file_symbol, .find_project, .jump_to_bracket] {
			editor.run_command(command)!
			return
		}
	}
	project_tree_modifier := $if macos { editorplatform.mod_super } $else { editorplatform.mod_control }
	if editor.project.focused && modifiers == project_tree_modifier && key in [`c`, `v`, `x`] {
		command := match key {
			`c` { EditorCommand.copy_project_entry }
			`x` { EditorCommand.cut_project_entry }
			else { EditorCommand.paste_project_entry }
		}
		editor.run_command(command)!
		return
	}
	$if macos {
		if editor.project.focused && ((modifiers == 0 && key in [editorplatform.key_backspace, editorplatform.key_delete])
			|| (modifiers == editorplatform.mod_super && key == editorplatform.key_backspace)) {
			editor.trash_project_entry(modifiers == 0) or { editor.report(err.msg()) }
			return
		}
		if editor.project.focused && key == `c`
			&& modifiers in [editorplatform.mod_super | editorplatform.mod_alt,
				editorplatform.mod_super | editorplatform.mod_alt | editorplatform.mod_shift] {
			editor.run_command(if shift { .copy_relative_path } else { .copy_path })!
			return
		}
		if editor.project.focused && key == `f` && modifiers == (editorplatform.mod_super | editorplatform.mod_alt | editorplatform.mod_shift) {
			editor.run_command(.find_in_folder)!
			return
		}
		if editor.project.focused && key == editorplatform.key_enter
			&& modifiers == (editorplatform.mod_control | editorplatform.mod_shift) {
			editor.run_command(.open_in_default_app)!
			return
		}
		if editor.project.focused && key == `r` && modifiers == (editorplatform.mod_super | editorplatform.mod_alt) {
			editor.run_command(.reveal_in_finder)!
			return
		}
		if editor.project.focused && key == `d` && modifiers == editorplatform.mod_super {
			editor.run_command(.duplicate_project_entry)!
			return
		}
		if !editor.project.focused && editor.prompt == .none && editor.multi_cursor_key(event, key, modifiers)! {
			return
		}
		// Zed's Cmd+Left and Right go to the line's start (its indentation
		// first) and end, Cmd+Up and Down to the buffer's start and end, and
		// Shift selects; Cmd+Backspace and Delete delete to the line's edges.
		if !editor.project.focused && editor.prompt == .none && modifiers & ~editorplatform.mod_shift == editorplatform.mod_super
			&& key in [editorplatform.key_left, editorplatform.key_right, editorplatform.key_up, editorplatform.key_down] {
			active := editor.active_tab
			editor.status = ''
			editor.tabs[active].caret_at_wrap_end = false
			match key {
				editorplatform.key_left, editorplatform.key_right {
					line := editor.caret_display_line()!
					column := if key == editorplatform.key_left { editor.display_home_column(line) } else { line.end }
					editor.set_display_caret(line, column, shift)
				}
				editorplatform.key_up { editor.tabs[active].document.set_cursor(0, shift) }
				else { editor.tabs[active].document.set_cursor(editor.tabs[active].document.len(), shift) }
			}
			editor.tabs[active].preferred_x = -1
			editor.changed()
			return
		}
		if !editor.project.focused && editor.prompt == .none && modifiers == editorplatform.mod_super
			&& key in [editorplatform.key_backspace, editorplatform.key_delete] {
			editor.run_command(if key == editorplatform.key_backspace { .delete_to_beginning_of_line } else { .delete_to_end_of_line })!
			return
		}
		if editor.project.focused && key == `n`
			&& modifiers in [editorplatform.mod_super, editorplatform.mod_super | editorplatform.mod_alt] {
			editor.begin_project_create(alt, true)
			return
		}
	}
	if control && alt && !shift && key in [`s`, `z`, `v`] {
		command := match key {
			`s` { EditorCommand.save_all }
			`z` { EditorCommand.toggle_wrap }
			else { EditorCommand.paste_above_line }
		}
		editor.run_command(command)!
		return
	}
	if control && !alt && shift && key == `e` {
		editor.run_command(.toggle_project)!
		return
	}
	if shift && !alt && key == editorplatform.key_f10 {
		if control {
			editor.run_command(.open_document_context_menu)!
		} else if editor.project.focused {
			editor.open_project_menu_from_keyboard()
		} else {
			editor.open_tab_menu_from_keyboard()
		}
		return
	}
	if !shift && !control && !alt && key == editorplatform.key_menu {
		if editor.project.focused {
			editor.open_project_menu_from_keyboard()
		} else {
			editor.run_command(.open_document_context_menu)!
		}
		return
	}
	if editor.project.focused && modifiers == project_tree_modifier && key in [editorplatform.key_left, editorplatform.key_right] {
		editor.change_project_branch(-1, key == editorplatform.key_right)
		return
	}
	if editor.project.focused && (!control || alt) {
		editor.project_key(key, modifiers)
		return
	}
	if control && alt && key == `g` {
		editor.run_command(if shift { .find_previous_selection_occurrence } else { .find_next_selection_occurrence })!
		return
	}
	if control && alt && key in [editorplatform.key_left, editorplatform.key_right] {
		editor.run_command(subword_move_command(key == editorplatform.key_right, shift))!
		return
	}
	active := editor.active_tab
	editor.status = ''
	if control || alt || key !in [editorplatform.key_up, editorplatform.key_down, editorplatform.key_page_up,
		editorplatform.key_page_down, editorplatform.key_home, editorplatform.key_end] {
		editor.tabs[active].caret_at_wrap_end = false
	}
	if !editor.project.focused && word_modifier(event.modifiers) && key in [editorplatform.key_left,
		editorplatform.key_right, editorplatform.key_backspace, editorplatform.key_delete] {
		direction := if key in [editorplatform.key_left, editorplatform.key_backspace] { -1 } else { 1 }
		if key in [editorplatform.key_backspace, editorplatform.key_delete] {
			editor.delete_word(direction, false)!
		} else {
			editor.move_word(direction, shift, false)!
		}
		editor.changed()
		return
	}
	if alt && !control && key in [editorplatform.key_up, editorplatform.key_down] {
		command := if key == editorplatform.key_down {
			if shift { EditorCommand.duplicate_lines_down } else { EditorCommand.move_lines_down }
		} else {
			if shift { EditorCommand.duplicate_lines_up } else { EditorCommand.move_lines_up }
		}
		editor.run_command(command)!
		return
	}
	if control && !alt {
		if command := shortcut {
			editor.run_command(command)!
			return
		}
		match key {
			editorplatform.key_home { editor.tabs[active].document.set_cursor(0, shift) }
			editorplatform.key_end { editor.tabs[active].document.set_cursor(editor.tabs[active].document.len(), shift) }
			else { return }
		}
		editor.focus_document()
		editor.tabs[active].preferred_x = -1
		editor.changed()
		return
	}
	match key {
		editorplatform.key_left { editor.move_cluster(-1, shift)! }
		editorplatform.key_right { editor.move_cluster(1, shift)! }
		editorplatform.key_up { editor.move_vertical(-1, shift)! }
		editorplatform.key_down { editor.move_vertical(1, shift)! }
		editorplatform.key_page_up { editor.move_vertical(-editor.visible_rows(), shift)! }
		editorplatform.key_page_down { editor.move_vertical(editor.visible_rows(), shift)! }
		editorplatform.key_home, editorplatform.key_end {
			line := editor.caret_display_line()!
			column := if key == editorplatform.key_home { editor.display_home_column(line) } else { line.end }
			editor.set_display_caret(line, column, shift)
			editor.tabs[active].preferred_x = -1
		}
		editorplatform.key_backspace { editor.delete_cluster(-1)! }
		editorplatform.key_delete { editor.delete_cluster(1)! }
		editorplatform.key_enter {
			editor.tabs[active].document.insert_newline_with_highlights(mut editor.tabs[active].highlights) or {
				editor.report(err.msg())
			}
			editor.tabs[active].preferred_x = -1
		}
		editorplatform.key_tab {
			if shift {
				editor.tabs[active].document.outdent() or { editor.report(err.msg()) }
			} else {
				editor.tabs[active].document.insert_tab() or { editor.report(err.msg()) }
			}
			editor.tabs[active].preferred_x = -1
		}
		editorplatform.key_escape {
			editor.status = ''
		}
		u64(0xffc0) {
			editor.search(shift)
			return
		}
		else {
			// Native text input supplies committed UTF-8, including AltGr input.
			if event.text.len > 0 && !event.text.bytes().any(it < 32 && it != 9 && it != 10 && it != 13) {
				if event.direct_text {
					editor.tabs[active].document.type_text(event.text.clone()) or { editor.report(err.msg()) }
				} else {
					editor.tabs[active].document.insert(event.text.clone()) or { editor.report(err.msg()) }
				}
				editor.tabs[active].preferred_x = -1
			}
		}
	}
	editor.changed()
}

// open_at_location moves to the location a file opened at, recording the
// move in the navigation history, as Zed's open does, so Go Back returns to
// the file's start.
pub fn (mut editor Editor) open_at_location(location editorapp.FileLocation) {
	origin := editor.navigation_location()
	editor.go_to_location(location)
	editor.record_navigation(origin)
}

pub fn (mut editor Editor) go_to_location(location editorapp.FileLocation) {
	// Zed autoscrolls to a location, which shows the scrollbars and, with
	// overlay scrollers, hides them a second later.
	editor.show_scrollbars()
	document := &editor.tabs[editor.active_tab].document
	row, end_row := location_rows(&location, document.line_count() - 1)
	if location.end_line != none {
		anchor := document.line_start(end_row + 1)
		cursor := document.line_start(row)
		editor.reveal_selection(anchor, cursor, end_row, false)
		return
	}
	editor.reveal_location(location_offset(document, row, location.column))
}

fn (mut editor Editor) reveal_location(offset int) {
	editor.reveal_selection(offset, offset, none, false)
}

fn (mut editor Editor) reveal_selection(anchor int, cursor int, range_end ?int, wrap_end bool) {
	editor.tabs[editor.active_tab].document.select_range(anchor, cursor)
	editor.reveal_current_selection(range_end, wrap_end)
}

fn (mut editor Editor) reveal_current_selection(range_end ?int, wrap_end bool) {
	editor.cancel_paste()
	editor.mouse_selection = MouseSelection{}
	editor.focus_document()
	active := editor.active_tab
	editor.tabs[active].preferred_x = -1
	editor.tabs[active].caret_at_wrap_end = wrap_end && editor.caret_is_at_wrap_boundary()
	editor.changed()
	target := editor.caret_display_line() or {
		editor.report(err.msg())
		return
	}
	mut top := editor.navigation_top(target, range_end) or {
		editor.report(err.msg())
		return
	}
	if editor.document().has_other_selections() {
		all := editor.document().selections()
		top = editor.fit_caret_rows(top, all[0].cursor, all.last().cursor) or {
			editor.report(err.msg())
			return
		}
	}
	editor.set_display_top(top)
}

fn clamped_location_index(one_based u32, last int) int {
	index := i64(one_based) - 1
	return if index > i64(last) { last } else { imax(0, int(index)) }
}

fn location_rows(location &editorapp.FileLocation, last int) (int, int) {
	first := clamped_location_index(location.line, last)
	if end_line := location.end_line {
		return first, imax(first, clamped_location_index(end_line, last))
	}
	return first, first
}

fn location_offset(document &editorapp.Document, row int, one_based_column u32) int {
	line_bytes := document.line_end(row) - document.line_start(row)
	column := clamped_location_index(one_based_column, line_bytes)
	return document.offset_at(row, column)
}

fn (mut editor Editor) cluster_target(direction int) !int {
	active := editor.active_tab
	offset := editor.tabs[active].document.cursor
	position := editor.tabs[active].document.position(offset)
	start := editor.tabs[active].document.line_start(position.row)
	end := editor.tabs[active].document.line_end(position.row)
	if direction < 0 && offset == start { return imax(0, offset - 1) }
	if direction > 0 && offset == end { return imin(editor.tabs[active].document.len(), offset + 1) }
	line := editor.tabs[active].document.line(position.row)
	local := editor.window.cluster_boundary(&line, offset - start, direction)!
	return start + local
}

fn (mut editor Editor) move_cluster(direction int, extend bool) ! {
	active := editor.active_tab
	if editor.tabs[active].document.has_selection() && !extend {
		range := editor.tabs[active].document.selection_range()
		editor.tabs[active].document.set_cursor(if direction < 0 { range.start } else { range.end }, false)
	} else {
		target := editor.cluster_target(direction)!
		editor.tabs[active].document.set_cursor(target, extend)
	}
	editor.tabs[active].preferred_x = -1
}

fn (mut editor Editor) transpose_characters() ! {
	active := editor.active_tab
	document := &editor.tabs[active].document
	if document.has_selection() { return }
	row := document.position(document.cursor).row
	line_start := document.line_start(row)
	offset := document.cursor - line_start
	if offset == 0 { return }
	line := document.line(row)
	defer { drop_owned(line) }
	boundaries := editor.window.grapheme_boundaries(&line)!
	defer { drop_owned(boundaries) }
	if boundaries.len < 3 { return }
	// Favor the next boundary for a caret inside a grapheme. The final pair
	// remains available when the caret is already at the end of the line.
	mut middle := 1
	for middle < boundaries.len - 2 && int(boundaries[middle]) < offset { middle++ }
	start := int(boundaries[middle - 1])
	split := int(boundaries[middle])
	end := int(boundaries[middle + 1])
	swapped := line[split..end] + line[start..split]
	editor.tabs[active].document.break_undo_group()
	editor.tabs[active].document.replace_range(line_start + start, line_start + end, swapped) or {
		editor.report(err.msg())
	}
	editor.tabs[active].document.break_undo_group()
}

fn (mut editor Editor) delete_cluster(direction int) ! {
	active := editor.active_tab
	if direction < 0 {
		deleted := editor.tabs[active].document.delete_empty_bracket_pair() or {
			editor.report(err.msg())
			return
		}
		if deleted {
			editor.tabs[active].preferred_x = -1
			return
		}
	}
	if editor.tabs[active].document.has_selection() {
		editor.tabs[active].document.insert(''.to_owned()) or { editor.report(err.msg()) }
	} else {
		target := if direction < 0 {
			editor.tabs[active].document.previous_indentation_stop() or {
				editor.cluster_target(direction)!
			}
		} else {
			editor.cluster_target(direction)!
		}
		start := imin(target, editor.tabs[active].document.cursor)
		end := imax(target, editor.tabs[active].document.cursor)
		editor.tabs[active].document.replace_range(start, end, ''.to_owned()) or { editor.report(err.msg()) }
	}
	editor.tabs[active].preferred_x = -1
}

fn (mut editor Editor) remove_to_line_edge(command EditorCommand) ! {
	document := &editor.tabs[editor.active_tab].document
	range := document.selection_range()
	toward_end := command != .delete_to_beginning_of_line
	to_clipboard := command == .cut_to_end_of_line
	edge := if toward_end { range.end } else { range.start }
	row := document.position(edge).row
	start := if toward_end { range.start } else { document.line_start(row) }
	mut end := if toward_end { document.line_end(row) } else { range.end }
	if to_clipboard && start == end { end = document.line_start(row + 1) }
	editor.remove_range_on_grapheme_boundaries(start, end, to_clipboard)!
}

// A positioned open or Go to Line can place a cursor inside a grapheme.
// Round the edited range outward without changing the selection saved for undo.
fn (mut editor Editor) grapheme_deletion_edge(offset int, direction int) !int {
	active := editor.active_tab
	row := editor.tabs[active].document.position(offset).row
	start := editor.tabs[active].document.line_start(row)
	end := editor.tabs[active].document.line_end(row)
	if offset == start || offset == end { return offset }
	line := editor.tabs[active].document.line(row)
	defer { drop_owned(line) }
	opposite := editor.window.cluster_boundary(&line, offset - start, -direction)!
	return start + editor.window.cluster_boundary(&line, opposite, direction)!
}

fn (mut editor Editor) remove_range_on_grapheme_boundaries(start int, end int, to_clipboard bool) ! {
	if start == end { return }
	active := editor.active_tab
	if to_clipboard && editor.tabs[active].document.read_only {
		editor.report('The document is read-only.')
		return
	}
	first := editor.grapheme_deletion_edge(start, -1)!
	last := editor.grapheme_deletion_edge(end, 1)!
	if to_clipboard {
		text := editor.tabs[active].document.text_range(first, last)
		defer { drop_owned(text) }
		editor.window.set_clipboard(&text) or {
			editor.report(err.msg())
			return
		}
	}
	editor.tabs[active].document.break_undo_group()
	editor.tabs[active].document.replace_range(first, last, ''.to_owned()) or { editor.report(err.msg()) }
	editor.tabs[active].document.break_undo_group()
	editor.tabs[active].preferred_x = -1
}

fn (mut editor Editor) move_vertical(rows int, extend bool) ! {
	active := editor.active_tab
	caret := editor.caret_display_line()!
	if editor.tabs[active].preferred_x < 0 {
		text := editor.display_text(caret)
		defer { drop_owned(text) }
		column := editor.tabs[active].document.cursor - editor.tabs[active].document.line_start(caret.row)
		editor.tabs[active].preferred_x = editor.window.caret_x(&text, editor.font_size, column - caret.start)!
	}
	line := editor.offset_display_line(caret, rows)!
	text := editor.display_text(line)
	defer { drop_owned(text) }
	column := editor.window.hit_test(&text, editor.font_size, editor.tabs[active].preferred_x)!
	editor.set_display_caret(line, line.start + column, extend)
}

fn (mut editor Editor) use_selection_for_find() ! {
	active := editor.active_tab
	range := if editor.tabs[active].document.has_selection() {
		editor.tabs[active].document.selection_range()
	} else {
		editor.word_at_caret()!
	}
	if range.start == range.end {
		editor.report('Select text or place the caret at a word.')
		return
	}
	document := &editor.tabs[active].document
	if document.position(range.start).row != document.position(range.end).row {
		editor.report('Select text on a single line for Find.')
		return
	}
	editor.tabs[active].search_query = document.text_range(range.start, range.end)
}

fn (mut editor Editor) search(backwards bool) {
	active := editor.active_tab
	if editor.tabs[active].search_query.len == 0 {
		$if macos {
			editor.open_search_bar(''.to_owned(), false)
		} $else {
			editor.begin_prompt(.find, ''.to_owned())
		}
		return
	}
	query := editor.tabs[active].search_query.clone()
	if !editor.tabs[active].document.find_next(&query, backwards, editor.tabs[active].search_options) {
		editor.report('No matches for "' + query + '".')
		return
	}
	editor.tabs[active].preferred_x = -1
	editor.tabs[active].caret_at_wrap_end = false
	editor.changed()
}

fn (mut editor Editor) find_selection_occurrence(backwards bool) !bool {
	active := editor.active_tab
	if !editor.tabs[active].document.has_selection() {
		editor.select_word_at_caret()!
		return editor.tabs[active].document.has_selection()
	}
	options := editor.tabs[active].search_options
	if !editor.tabs[active].document.find_selection_occurrence(backwards, options) {
		editor.report('No other occurrence of the selection.')
		return false
	}
	return true
}
