// SPDX-License-Identifier: GPL-3.0-or-later
module editorui

import modules.application.editorapp
import modules.platform.native.editorplatform
import encoding.utf8
import modules.text.textbuffer as tb

// Zed's multiple selections on macOS. Cmd+D adds the next occurrence of
// the newest selection, Cmd+Shift+L selects every occurrence, Alt+Cmd+Up
// and Down add a caret on the row above or below, and Alt+click adds one.
// Typing, Backspace, Delete, Enter, the arrows, Home and End, copying,
// cutting and pasting act on every selection; Escape keeps the oldest, as
// Zed's Cancel does. Other commands act on the newest selection alone.

// multi_cursor_key handles the keys that create or act on several
// selections. It returns false for keys that act on the newest one alone,
// after dropping the others.
fn (mut editor Editor) multi_cursor_key(event &editorplatform.Event, key u64, modifiers u32) !bool {
	$if !macos { return false }
	active := editor.active_tab
	cmd := editorplatform.mod_super
	shift := modifiers & editorplatform.mod_shift != 0
	if key == `d` && modifiers == cmd {
		editor.select_next_occurrence(false)!
		return true
	}
	if key == `l` && modifiers == cmd | editorplatform.mod_shift {
		editor.select_all_occurrences()!
		return true
	}
	// Cancel snapshots the current occurrence search before clearing it.
	if key == editorplatform.key_escape && modifiers == 0 && editor.tabs[active].document.has_other_selections() {
		editor.tabs[active].document.keep_oldest_selection()
		editor.vertical_goal = none
		editor.changed()
		return true
	}
	vertical := key in [editorplatform.key_up, editorplatform.key_down]
	if vertical && modifiers == cmd | editorplatform.mod_alt {
		editor.add_selection_vertically(key == editorplatform.key_down)!
		return true
	}
	editor.vertical_goal = none
	multiple := editor.tabs[active].document.has_other_selections()
	// Alt+Up and Down move lines, which act on the newest selection.
	if !(vertical && modifiers & editorplatform.mod_alt != 0)
		&& key in [editorplatform.key_left, editorplatform.key_right, editorplatform.key_up, editorplatform.key_down,
			editorplatform.key_home, editorplatform.key_end, editorplatform.key_page_up, editorplatform.key_page_down] {
		// Single-caret movement records the occurrence mode in update_selection.
		if !multiple { return false }
		moved := editor.each_selection_key(event)!
		editor.tabs[active].document.select_ranges(&moved)
		editor.tabs[active].preferred_x = -1
		editor.follow_cursor = true
		editor.changed()
		return true
	}
	// Copy, save, and tab or view changes preserve selections and the occurrence search.
	// Selection commands capture both in history before changing the ranges.
	control := modifiers & (cmd | editorplatform.mod_control) != 0
	alt := modifiers & editorplatform.mod_alt != 0
	if control && alt && !shift && key in [`s`, `z`] { return false } // Save All and Toggle Soft Wrap
	shortcut := if control {
		shortcut_command(key, shift)
	} else {
		?EditorCommand(none)
	}
	if command := shortcut {
		if command in [.save, .save_as, .new_tab, .close_tab, .reopen_tab] { return false }
		if !alt && command in [.copy, .increase_font, .decrease_font, .reset_font, .select_all, .select_line,
			.find_text, .replace, .find_next, .find_previous] {
			return false
		}
	}
	if !multiple { return false }
	match key {
		editorplatform.key_backspace, editorplatform.key_delete {
			if modifiers == 0 {
				editor.delete_at_each_selection(if key == editorplatform.key_backspace { -1 } else { 1 })!
				editor.changed()
				return true
			}
			// Alt deletes a word and Cmd to the line's edge, at each selection.
			if modifiers in [editorplatform.mod_alt, cmd] {
				editor.delete_movement_at_each_selection(key, modifiers)!
				editor.changed()
				return true
			}
		}
		editorplatform.key_tab {
			// Tab inserts a soft tab at each caret, or indents the lines of
			// selections; Shift+Tab outdents.
			if modifiers == 0 && editor.tabs[active].document.selections().all(it.anchor == it.cursor) {
				document := &editor.tabs[active].document
				all := document.selections()
				ranges := all.map(it.range())
				texts := all.map(document.tab_text_at(it.cursor))
				editor.tabs[active].document.replace_selections_each(&ranges, &texts) or { editor.report(err.msg()) }
				editor.changed()
				return true
			}
			if modifiers in [u32(0), editorplatform.mod_shift] {
				editor.run_command_at_each_selection(if modifiers == 0 { EditorCommand.indent_lines } else { EditorCommand.outdent_lines })!
				editor.changed()
				return true
			}
		}
		editorplatform.key_enter {
			if modifiers == 0 {
				editor.newline_at_each_selection()
				editor.changed()
				return true
			}
		}
		else {}
	}
	// Paste Above Line must keep the selections until the clipboard reply.
	if key == `v` && !shift && control && alt { return false }
	// Undo and redo restore every selection. Cut and paste use them all.
	if modifiers & cmd != 0 && modifiers & (editorplatform.mod_alt | editorplatform.mod_control) == 0
		&& key in [`z`, `x`, `v`] {
		return false
	}
	if modifiers & (cmd | editorplatform.mod_control | editorplatform.mod_alt) == 0 && event.text.len > 0
		&& !event.text.bytes().any(it < 32 && it != 9) && key != editorplatform.key_tab {
		ranges := editor.selection_ranges()
		editor.tabs[active].document.replace_selections(&ranges, event.text.clone()) or {
			editor.report(err.msg())
		}
		editor.tabs[active].preferred_x = -1
		editor.changed()
		return true
	}
	// Commands that run at every selection keep them; any other command acts
	// on the newest selection.
	if command := shortcut {
		if command in commands_at_each_selection || command in [.reload, .line_ending] { return false }
	}
	if key in [editorplatform.key_up, editorplatform.key_down] && modifiers & editorplatform.mod_alt != 0
		&& modifiers & (cmd | editorplatform.mod_control) == 0 {
		return false
	}
	editor.tabs[active].document.set_select_next_state(editorapp.SelectNextState{})
	editor.tabs[active].document.clear_other_selections()
	return false
}

fn (editor &Editor) selection_ranges() []editorapp.SelectionRange {
	all := editor.tabs[editor.active_tab].document.selections()
	return all.map(it.range())
}

// each_selection_key runs a movement key at each selection in turn, as a
// single selection, and returns the moved selections.
fn (mut editor Editor) each_selection_key(event &editorplatform.Event) ![]editorapp.SelectionState {
	active := editor.active_tab
	all := editor.tabs[active].document.selections()
	state := editor.tabs[active].document.select_next_state()
	editor.tabs[active].document.begin_movement_preview()
	defer { editor.tabs[active].document.end_movement_preview(&all, state) }
	// Modified keys and page movement use the regular shortcut dispatcher.
	modifiers := event.modifiers & shortcut_modifier_mask
	extend := modifiers & editorplatform.mod_shift != 0
	key := if modifiers & ~editorplatform.mod_shift == 0 { event.key } else { u64(0) }
	mut moved := []editorapp.SelectionState{cap: all.len}
	for selection in all {
		editor.tabs[active].document.update_selection(selection.anchor, selection.cursor, false)
		editor.tabs[active].preferred_x = -1
		match key {
			editorplatform.key_left { editor.move_cluster(-1, extend)! }
			editorplatform.key_right { editor.move_cluster(1, extend)! }
			editorplatform.key_up { editor.move_vertical(-1, extend)! }
			editorplatform.key_down { editor.move_vertical(1, extend)! }
			editorplatform.key_home, editorplatform.key_end {
				line := editor.caret_display_line()!
				column := if key == editorplatform.key_home { editor.display_home_column(line) } else { line.end }
				editor.set_display_caret(line, column, extend)
			}
			else { editor.key_down(event)! }
		}
		document := &editor.tabs[active].document
		moved << editorapp.SelectionState{ anchor: document.anchor, cursor: document.cursor, id: selection.id }
	}
	return moved
}

// delete_movement_at_each_selection deletes each selection, or from each
// caret as far as the key's movement goes: a word with Alt, the line's
// edge with Cmd.
fn (mut editor Editor) delete_movement_at_each_selection(key u64, modifiers u32) ! {
	active := editor.active_tab
	all := editor.tabs[active].document.selections()
	movement := editorplatform.Event{
		kind: .key_down
		key: if key == editorplatform.key_backspace { editorplatform.key_left } else { editorplatform.key_right }
		modifiers: modifiers | editorplatform.mod_shift
	}
	mut ranges := []editorapp.SelectionRange{cap: all.len}
	if modifiers == editorplatform.mod_super {
		// As Delete to Beginning and End of Line do, from the line's edge to
		// the selection's far end.
		document := &editor.tabs[active].document
		for selection in all {
			range := selection.range()
			ranges << if key == editorplatform.key_backspace {
				editorapp.SelectionRange{ start: document.line_start(document.position(range.start).row), end: range.end }
			} else {
				editorapp.SelectionRange{ start: range.start, end: document.line_end(document.position(range.end).row) }
			}
		}
	} else {
		extended := editor.each_selection_key(&movement)!
		for index, selection in all {
			range := selection.range()
			ranges << if range.start == range.end { extended[index].range() } else { range }
		}
	}
	trim_overlapping_deletions(mut ranges)
	editor.tabs[active].document.replace_selections(&ranges, ''.to_owned()) or { editor.report(err.msg()) }
	editor.tabs[active].preferred_x = -1
}

// delete_at_each_selection deletes each selection, or the grapheme before
// or after each caret, with Backspace's indentation stops.
fn (mut editor Editor) delete_at_each_selection(direction int) ! {
	active := editor.active_tab
	all := editor.tabs[active].document.selections()
	mut ranges := []editorapp.SelectionRange{cap: all.len}
	// The targets come from moving the newest caret to each in turn, without
	// ending the undo group, so deleting groups with typing.
	newest_cursor := editor.tabs[active].document.cursor
	newest_anchor := editor.tabs[active].document.anchor
	for selection in all {
		range := selection.range()
		if range.start != range.end {
			ranges << range
			continue
		}
		editor.tabs[active].document.cursor = selection.cursor
		editor.tabs[active].document.anchor = selection.anchor
		target := if direction < 0 {
			editor.tabs[active].document.previous_indentation_stop() or { editor.cluster_target(-1)! }
		} else {
			editor.cluster_target(1)!
		}
		ranges << editorapp.SelectionRange{ start: imin(target, range.start), end: imax(target, range.end) }
	}
	editor.tabs[active].document.cursor = newest_cursor
	editor.tabs[active].document.anchor = newest_anchor
	// Ranges from neighboring carets may meet but not overlap.
	for index in 1 .. ranges.len {
		if ranges[index].start < ranges[index - 1].end {
			ranges[index] = editorapp.SelectionRange{ start: ranges[index - 1].end, end: imax(ranges[index - 1].end, ranges[index].end) }
		}
	}
	editor.tabs[active].document.replace_selections(&ranges, ''.to_owned()) or { editor.report(err.msg()) }
	editor.tabs[active].preferred_x = -1
}

// newline_at_each_selection breaks each line, keeping its indentation.
fn (mut editor Editor) newline_at_each_selection() {
	active := editor.active_tab
	document := &editor.tabs[active].document
	all := document.selections()
	mut ranges := []editorapp.SelectionRange{cap: all.len}
	mut texts := []string{cap: all.len}
	for selection in all {
		range := selection.range()
		row := document.position(range.start).row
		start := document.line_start(row)
		line := document.text_range(start, range.start)
		mut indent := 0
		for indent < line.len && line[indent] in [` `, `\t`] { indent++ }
		texts << '\n' + line[..indent]
		drop_owned(line)
		ranges << range
	}
	editor.tabs[active].document.replace_selections_each(&ranges, &texts) or { editor.report(err.msg()) }
	drop_owned(texts)
	editor.tabs[active].preferred_x = -1
}

fn (editor &Editor) occurrence_words(all &[]editorapp.SelectionState) []editorapp.SelectionState {
	mut words := []editorapp.SelectionState{cap: all.len}
	for selection in *all {
		word := editor.surrounding_word(selection.cursor)
		words << editorapp.SelectionState{ anchor: word.start, cursor: word.end, id: selection.id }
	}
	return words
}

// select_next_occurrence is Zed's Select Next (Cmd+D). From carets it
// selects the word at each; from selections of one text it adds the next
// match after the newest selection, wrapping before the oldest, as a whole
// word when it began at a caret. Like Zed's default search settings, it
// ignores ASCII case. With replace_newest, as Cmd+K Cmd+D, the match
// replaces the newest selection instead, skipping that occurrence.
fn (mut editor Editor) select_next_occurrence(replace_newest bool) ! {
	active := editor.active_tab
	all := editor.tabs[active].document.selections()
	if all.all(it.anchor == it.cursor) {
		words := editor.occurrence_words(&all)
		empty := words.all(it.anchor == it.cursor)
		if empty { return }
		editor.tabs[active].document.select_ranges(&words)
		editor.tabs[active].document.set_select_next_state(editorapp.SelectNextState{ wordwise: true })
		editor.changed()
		return
	}
	mut state := editor.tabs[active].document.select_next_state()
	if state.done { return }
	query := editor.common_selected_text(&all) or {
		editor.tabs[active].document.set_select_next_state(editorapp.SelectNextState{})
		return
	}
	defer { drop_owned(query) }
	mut newest := all[0]
	mut oldest := all[0]
	for selection in all {
		if selection.id > newest.id { newest = selection }
		if selection.id < oldest.id { oldest = selection }
	}
	text := editor.tabs[active].document.text()
	defer { drop_owned(text) }
	mut found := ?editorapp.SelectionRange(none)
	for pass in 0 .. 2 {
		mut from := if pass == 0 { newest.range().end } else { 0 }
		limit := if pass == 0 { text.len } else { oldest.range().start }
		for {
			start := index_ignoring_ascii_case(&text, &query, from) or { break }
			end := start + query.len
			if end > limit { break }
			from = start + 1
			if state.wordwise && (inside_word(&text, start) || inside_word(&text, end)) { continue }
			if all.any(it.range().start < end && it.range().end > start) { continue }
			found = editorapp.SelectionRange{ start: start, end: end }
			break
		}
		if found != none { break }
	}
	if range := found {
		backward := newest.cursor < newest.anchor
		anchor := if backward { range.end } else { range.start }
		cursor := if backward { range.start } else { range.end }
		if replace_newest {
			editor.tabs[active].document.replace_newest_selection(anchor, cursor)
		} else {
			editor.tabs[active].document.add_selection(anchor, cursor)
		}
		editor.changed()
	} else {
		state.done = true
	}
	editor.tabs[active].document.set_select_next_state(state)
}

// select_all_occurrences is Zed's Select All Matches (Cmd+Shift+L).
fn (mut editor Editor) select_all_occurrences() ! {
	active := editor.active_tab
	// Expand carets locally so undo returns directly to the original carets.
	mut all := editor.tabs[active].document.selections()
	from_carets := all.all(it.anchor == it.cursor)
	if from_carets {
		all = editor.occurrence_words(&all)
	}
	wordwise := from_carets || editor.tabs[active].document.select_next_state().wordwise
	query := editor.common_selected_text(&all) or {
		if from_carets && all.any(it.anchor != it.cursor) {
			editor.tabs[active].document.select_ranges(&all)
			editor.changed()
		}
		return
	}
	defer { drop_owned(query) }
	mut newest := 0
	for index, selection in all {
		if selection.id > all[newest].id { newest = index }
	}
	initial := all.len
	mut existing := 0
	mut id := all[newest].id
	text := editor.tabs[active].document.text()
	defer { drop_owned(text) }
	mut from := 0
	for {
		start := index_ignoring_ascii_case(&text, &query, from) or { break }
		end := start + query.len
		from = end
		if wordwise && (inside_word(&text, start) || inside_word(&text, end)) { continue }
		// Both the original ranges and the matches are in document order.
		for existing < initial && all[existing].range().end <= start { existing++ }
		if existing < initial && all[existing].range().start < end { continue }
		id++
		all << editorapp.SelectionState{ anchor: start, cursor: end, id: id }
	}
	state := editorapp.SelectNextState{ wordwise: wordwise, done: true }
	if all.len > initial {
		// Keep the original primary selection newest, including its direction.
		primary := all[newest]
		all[newest] = editorapp.SelectionState{ anchor: primary.anchor, cursor: primary.cursor, id: id + 1 }
	} else if !from_carets {
		editor.tabs[active].document.set_select_next_state(state)
		return
	}
	editor.tabs[active].document.select_ranges(&all)
	editor.tabs[active].document.set_select_next_state(state)
	editor.changed()
}

// common_selected_text is the text every selection holds, if they hold one.
fn (editor &Editor) common_selected_text(all &[]editorapp.SelectionState) ?string {
	document := &editor.tabs[editor.active_tab].document
	first := (*all)[0].range()
	if first.start == first.end { return none }
	text := document.text_range(first.start, first.end)
	for index in 1 .. all.len {
		range := (*all)[index].range()
		other := document.text_range(range.start, range.end)
		same := other.len == text.len && (index_ignoring_ascii_case(&other, &text, 0) or { -1 }) == 0
		drop_owned(other)
		if !same {
			drop_owned(text)
			return none
		}
	}
	return text
}

fn index_ignoring_ascii_case(text &string, query &string, from int) ?int {
	if query.len == 0 { return none }
	for start in from .. text.len - query.len + 1 {
		mut matched := true
		for index in 0 .. query.len {
			a := (*text)[start + index]
			b := (*query)[index]
			if a != b && ascii_lower(a) != ascii_lower(b) {
				matched = false
				break
			}
		}
		if matched { return start }
	}
	return none
}

fn ascii_lower(ch u8) u8 {
	return if ch >= `A` && ch <= `Z` { ch + 32 } else { ch }
}

// inside_word reports whether an offset falls between two word characters.
fn inside_word(text &string, offset int) bool {
	if offset <= 0 || offset >= text.len { return false }
	mut before := offset - 1
	for before > 0 && (*text)[before] & 0xc0 == 0x80 { before-- }
	left, _ := utf8.decode_rune_at(*text, before)
	right, _ := utf8.decode_rune_at(*text, offset)
	return editorapp.is_word_character(left) && editorapp.is_word_character(right)
}

// add_selection_vertically is Zed's Add Selection Above and Below: a caret,
// or the same columns, on the row past the topmost or bottommost selection.
// Rows too short for a selection's columns are skipped.
fn (mut editor Editor) add_selection_vertically(below bool) ! {
	active := editor.active_tab
	document := &editor.tabs[active].document
	all := document.selections()
	edge := if below { all.last() } else { all[0] }
	range := edge.range()
	start := document.position(range.start)
	end := document.position(range.end)
	if start.row != end.row { return }
	// Like Zed's stacked selections, the columns of the first selection stay
	// the goal across short rows.
	goal := editor.vertical_goal or { editorapp.SelectionRange{ start: start.column, end: end.column } }
	editor.vertical_goal = goal
	mut row := if below { end.row + 1 } else { start.row - 1 }
	for row >= 0 && row < document.line_count() {
		line_length := document.position(document.line_end(row)).column
		if goal.start == goal.end || line_length >= goal.end {
			anchor_column := if edge.anchor <= edge.cursor { goal.start } else { goal.end }
			cursor_column := if edge.anchor <= edge.cursor { goal.end } else { goal.start }
			anchor := document.offset_at(row, imin(anchor_column, line_length))
			cursor := document.offset_at(row, imin(cursor_column, line_length))
			editor.tabs[active].document.add_selection(anchor, cursor)
			editor.tabs[active].preferred_x = -1
			editor.tabs[active].caret_at_wrap_end = false
			editor.changed()
			return
		}
		row += if below { 1 } else { -1 }
	}
}

// Keep one range per original selection for replace_selections. Carets
// that land together after deletion merge in the document.
fn trim_overlapping_deletions(mut ranges []editorapp.SelectionRange) {
	for index in 1 .. ranges.len {
		if ranges[index].start < ranges[index - 1].end {
			ranges[index] = editorapp.SelectionRange{ start: ranges[index - 1].end, end: imax(ranges[index - 1].end, ranges[index].end) }
		}
	}
}

// Cut copies the whole line at each empty selection. A contiguous block
// through EOF takes the preceding newline, as Delete Line does.
fn (editor &Editor) cut_selection_ranges() []editorapp.SelectionRange {
	document := &editor.tabs[editor.active_tab].document
	mut ranges := editor.selection_ranges()
	mut trailing := document.line_count()
	for i := ranges.len - 1; i >= 0; i-- {
		if ranges[i].start != ranges[i].end { continue }
		row := document.position(ranges[i].start).row
		if row >= trailing - 1 {
			trailing = row
			ranges[i] = editorapp.SelectionRange{ start: imax(0, document.line_start(row) - 1), end: document.line_end(row) }
		} else {
			ranges[i] = editorapp.SelectionRange{ start: document.line_start(row), end: document.line_start(row + 1) }
		}
	}
	// Expanding a caret can move its start before another selection.
	ranges.sort(a.start < b.start)
	trim_overlapping_deletions(mut ranges)
	return ranges
}

// copy_selections is the text Copy puts on the clipboard with several
// selections: each selection, or each caret's line, one per line.
fn (editor &Editor) copy_selections() string {
	document := &editor.tabs[editor.active_tab].document
	all := document.selections()
	mut parts := []string{cap: all.len}
	for selection in all {
		range := selection.range()
		if range.start == range.end {
			row := document.position(range.start).row
			parts << document.text_range(document.line_start(row), document.line_end(row))
		} else {
			parts << document.text_range(range.start, range.end)
		}
	}
	return parts.join('\n')
}

// paste_at_selections pastes a line at each selection when the clipboard
// has one per selection, as Zed does, and the whole text at each otherwise.
fn (mut editor Editor) paste_at_selections(text &string) ! {
	active := editor.active_tab
	ranges := editor.selection_ranges()
	// Split after normalization so CRLF is one separator and a final
	// empty line still supplies a value for the last selection.
	lines := if text.contains('\r') {
		normalized := tb.normalize_text(text)
		defer { drop_owned(normalized) }
		normalized.split('\n')
	} else {
		text.split('\n')
	}
	defer { drop_owned(lines) }
	editor.tabs[active].document.break_undo_group()
	if lines.len == ranges.len {
		editor.tabs[active].document.replace_selections_each(&ranges, &lines)!
	} else {
		editor.tabs[active].document.replace_selections(&ranges, text.clone())!
	}
	editor.tabs[active].document.break_undo_group()
}

// add_caret_at_click adds a caret where Alt+click lands, as Zed's
// multi-cursor modifier does.
fn (mut editor Editor) add_caret_at_click(offset int) {
	active := editor.active_tab
	editor.tabs[active].document.add_selection(offset, offset)
	editor.tabs[active].preferred_x = -1
	editor.changed()
}

// draw_other_selections draws the selections and carets besides the newest.
fn (mut editor Editor) draw_other_selections(lines &[]DisplayLine, viewport editorplatform.Rect, scroll_x f64, selections bool, carets bool) ! {
	active := editor.active_tab
	others := editor.tabs[active].document.other_selections()
	defer { drop_owned(others) }
	for selection in others {
		range := selection.range()
		$if macos {
			if selections && range.end > range.start { editor.draw_zed_selection(lines, viewport, scroll_x, range)! }
		}
		if !carets { continue }
		offset := selection.cursor
		document := &editor.tabs[active].document
		row := document.position(offset).row
		column := offset - document.line_start(row)
		for index, line in *lines {
			if line.row != row || column < line.start || column > line.end { continue }
			if column == line.end && line.end < line.line_end { continue }
			text := editor.display_text(line)
			x := editor.display_caret_x(&text, column - line.start, scroll_x)!
			drop_owned(text)
			y := viewport.y + f64(index) * editor.line_height
			editor.window.fill_rect(editorplatform.Rect{ x: x, y: y, width: 2, height: editor.line_height }, editor.theme.accent)!
			break
		}
	}
}

// active_line_rows are the rows with the active line background: as in
// Zed, each caret's row, unless a selection covers part of it.
fn (editor &Editor) active_line_rows() []int {
	document := &editor.tabs[editor.active_tab].document
	all := document.selections()
	mut carets := []int{}
	mut selected := []int{}
	for selection in all {
		range := selection.range()
		first := document.position(range.start).row
		if range.start == range.end {
			carets << first
			continue
		}
		mut last := document.position(range.end).row
		// A selection ending at a line start doesn't select that row.
		if last > first && document.line_start(last) == range.end { last-- }
		for row in first .. last + 1 { selected << row }
	}
	return carets.filter(it !in selected)
}

// selection_occurrence_query is the text Zed's selection highlights look
// for (prepare_highlight_query_from_selection): one selection, on one row,
// not only whitespace, lowercased as the search ignores case. The buffer
// search suppresses it for the matches it selects. Empty means none.
fn (editor &Editor) selection_occurrence_query() string {
	$if !macos { return ''.to_owned() }
	document := &editor.tabs[editor.active_tab].document
	if document.has_other_selections() || !document.has_selection() || editor.search_bar_shown() {
		return ''.to_owned()
	}
	range := document.selection_range()
	if document.position(range.start).row != document.position(range.end).row { return ''.to_owned() }
	text := document.text_range(range.start, range.end)
	defer { drop_owned(text) }
	if text.trim_space().len == 0 { return ''.to_owned() }
	lower := text.to_lower()
	if lower.len != text.len {
		drop_owned(lower)
		return ''.to_owned()
	}
	return lower
}

// occurrences_in finds a lowercased query in a display segment that
// starts at `offset`, ignoring case, except at the selection itself.
fn occurrences_in(text &string, offset int, query &string, selected editorapp.SelectionRange) []editorapp.SelectionRange {
	mut found := []editorapp.SelectionRange{}
	if query.len == 0 || text.len < query.len { return found }
	lower := text.to_lower()
	defer { drop_owned(lower) }
	if lower.len != text.len { return found }
	mut from := 0
	for from <= lower.len - query.len {
		at := lower.index_after(*query, from) or { break }
		start := offset + at
		if start != selected.start || start + query.len != selected.end {
			found << editorapp.SelectionRange{ start: start, end: start + query.len }
		}
		from = at + query.len
	}
	return found
}

struct SelectionOccurrences implements Owned {
mut:
	tab      u64
	revision u32
	query    string
	selected editorapp.SelectionRange
	ranges   []editorapp.SelectionRange
}

// refresh_selection_occurrences finds the selection's other occurrences in
// the whole buffer when the selection or the text changes.
fn (mut editor Editor) refresh_selection_occurrences() {
	query := editor.selection_occurrence_query()
	active := editor.active_tab
	document := &editor.tabs[active].document
	selected := document.selection_range()
	tab := editor.tabs[active].navigation_id
	revision := document.revision()
	if editor.occurrences.tab == tab && editor.occurrences.revision == revision && editor.occurrences.query == query
		&& editor.occurrences.selected == selected {
		drop_owned(query)
		return
	}
	mut ranges := []editorapp.SelectionRange{}
	if query.len > 0 {
		text := document.text()
		lower := text.to_lower()
		if lower.len == text.len {
			mut from := 0
			for from <= lower.len - query.len {
				at := lower.index_after(query, from) or { break }
				if at != selected.start || at + query.len != selected.end {
					ranges << editorapp.SelectionRange{ start: at, end: at + query.len }
				}
				from = at + query.len
			}
		}
		drop_owned(lower)
		drop_owned(text)
	}
	editor.occurrences = SelectionOccurrences{
		tab: tab
		revision: revision
		query: query
		selected: selected
		ranges: ranges
	}
}

// carets_in_view reports whether every selection's caret is on a visible
// row; Zed shows the scrollbar while one is out of sight.
fn (editor &Editor) carets_in_view(first int, last int) bool {
	document := &editor.tabs[editor.active_tab].document
	for selection in document.selections() {
		row := document.position(selection.cursor).row
		if row < first || row > last { return false }
	}
	return true
}

// selection_occurrence_count is how many other occurrences of the selected
// text the last frame marked, for tests.
pub fn (editor &Editor) selection_occurrence_count() int { return editor.occurrences.ranges.len }

// The commands that run at every selection, one selection or row block at a
// time, from the bottom up, as one undo step. Line commands run once for
// selections that share rows; moving and duplicating lines run once for
// selections on touching rows, which move together.
const commands_at_each_selection = [EditorCommand.toggle_comment, .indent_lines, .outdent_lines,
	.delete_to_beginning_of_line, .delete_to_end_of_line, .transpose_characters, .delete_lines,
	.join_lines, .join_lines_without_spaces, .move_lines_up, .move_lines_down, .duplicate_lines_up,
	.duplicate_lines_down]

const line_commands_at_each_selection = [EditorCommand.toggle_comment, .indent_lines, .outdent_lines]

// Deleting and joining lines leave the selection the command leaves.
const result_commands_at_each_selection = [EditorCommand.delete_lines, .join_lines, .join_lines_without_spaces]

const block_commands_at_each_selection = [EditorCommand.move_lines_up, .move_lines_down, .duplicate_lines_up,
	.duplicate_lines_down]

struct SelectionGroup {
mut:
	first   int
	last    int
	start   int
	end     int
	members []int
}

fn (mut editor Editor) run_command_at_each_selection(command EditorCommand) ! {
	active := editor.active_tab
	all := editor.tabs[active].document.selections()
	before := editorapp.SelectionState{ cursor: editor.tabs[active].document.cursor, anchor: editor.tabs[active].document.anchor,
		id: all.filter(it.cursor == editor.tabs[active].document.cursor && it.anchor == editor.tabs[active].document.anchor)[0].id }
	before_others := editor.tabs[active].document.other_selections()
	defer { drop_owned(before_others) }
	// Group the selections whose rows overlap, or touch for blocks.
	lines := command in line_commands_at_each_selection
	results := command in result_commands_at_each_selection
	blocks := command in block_commands_at_each_selection || results
	mut groups := []SelectionGroup{}
	for index, selection in all {
		range := selection.range()
		document := &editor.tabs[active].document
		first := document.position(range.start).row
		mut last := document.position(range.end).row
		if last > first && document.line_start(last) == range.end { last-- }
		if groups.len > 0 {
			// Moved lines keep touching rows together; duplicated ones don't.
			moves := command in [EditorCommand.move_lines_up, .move_lines_down, .delete_lines]
			reach := if moves { 1 } else if lines || blocks { 0 } else { -1 }
			if first <= groups.last().last + reach {
				groups[groups.len - 1].last = imax(groups.last().last, last)
				groups[groups.len - 1].end = imax(groups.last().end, range.end)
				groups[groups.len - 1].members << index
				continue
			}
		}
		groups << SelectionGroup{ first: first, last: last, start: range.start, end: range.end, members: [index] }
	}
	anchored := editor.tabs[active].document.anchor_selections(&all)
	depth := editor.tabs[active].document.undo_depth()
	mut moved := all.clone()
	for group_index := groups.len - 1; group_index >= 0; group_index-- {
		members := groups[group_index].members.clone()
		group_start := groups[group_index].start
		// A group of several selections covers its rows to the last's end.
		group_end := imax(groups[group_index].end, editor.tabs[active].document.line_end(groups[group_index].last))
		length := editor.tabs[active].document.len()
		single := members.len == 1
		selection := all[members[0]]
		if single {
			editor.tabs[active].document.update_selection(selection.anchor, selection.cursor, false)
		} else {
			editor.tabs[active].document.update_selection(group_start, group_end, false)
		}
		editor.run_command(command)!
		if blocks {
			// The block's selections move with it; the ones below follow the
			// change in length.
			shift := editor.tabs[active].document.selection_range().start - (if single { selection.range().start } else { group_start })
			delta := editor.tabs[active].document.len() - length
			for member in members {
				moved[member] = if results {
					editorapp.SelectionState{ anchor: editor.tabs[active].document.anchor, cursor: editor.tabs[active].document.cursor,
						id: all[member].id }
				} else {
					editorapp.SelectionState{ anchor: all[member].anchor + shift, cursor: all[member].cursor + shift, id: all[member].id }
				}
			}
			for later in group_index + 1 .. groups.len {
				for member in groups[later].members {
					moved[member] = editorapp.SelectionState{ anchor: moved[member].anchor + delta, cursor: moved[member].cursor + delta, id: moved[member].id }
				}
			}
		}
	}
	if blocks {
		editor.tabs[active].document.set_selections(&moved)
	} else {
		resolved := editor.tabs[active].document.resolve_selections(&anchored)
		editor.tabs[active].document.set_selections(&resolved)
	}
	editor.tabs[active].document.group_edits_since(depth, before, &before_others)
}

// surrounding_word follows Zed's surrounding_word: the run of characters of
// the stronger kind beside the offset, where words beat punctuation and
// punctuation beats whitespace, within the line.
fn (editor &Editor) surrounding_word(offset int) editorapp.SelectionRange {
	document := &editor.tabs[editor.active_tab].document
	row := document.position(offset).row
	start := document.line_start(row)
	line := document.line(row)
	defer { drop_owned(line) }
	column := offset - start
	runes_before := line[..column].runes()
	runes_after := line[column..].runes()
	defer {
		drop_owned(runes_before)
		drop_owned(runes_after)
	}
	before := if runes_before.len > 0 { char_rank(runes_before.last()) } else { -1 }
	after := if runes_after.len > 0 { char_rank(runes_after[0]) } else { -1 }
	kind := imax(before, after)
	if kind < 0 { return editorapp.SelectionRange{ start: offset, end: offset } }
	mut first := column
	for index := runes_before.len - 1; index >= 0 && char_rank(runes_before[index]) == kind; index-- {
		first -= runes_before[index].length_in_bytes()
	}
	mut last := column
	for ch in runes_after {
		if char_rank(ch) != kind { break }
		last += ch.length_in_bytes()
	}
	return editorapp.SelectionRange{ start: start + first, end: start + last }
}

// char_rank orders Zed's character kinds: whitespace, punctuation, word.
fn char_rank(ch rune) int {
	if editorapp.is_word_character(ch) { return 2 }
	if ch == ` ` || ch == `\t` || ch == `\r` { return 0 }
	return 1
}
