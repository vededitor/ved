// SPDX-License-Identifier: GPL-3.0-or-later
module editorui

import editorapp
import editorplatform
import encoding.utf8
import vimmotion as unicode

enum WordKind {
	whitespace
	word
	punctuation
}

fn word_modifier(modifiers u32) bool {
	masked := modifiers & (editorplatform.mod_control | editorplatform.mod_alt | editorplatform.mod_super)
	$if macos {
		return masked == editorplatform.mod_alt
	} $else {
		return masked == editorplatform.mod_control
	}
}

fn word_kind(text &string, at int) WordKind {
	ch, _ := utf8.decode_rune_at(*text, at)
	if editorapp.is_word_character(ch) { return .word }
	if unicode.unicode_whitespace(ch) { return .whitespace }
	return .punctuation
}

// Use the default translated Zed word classes on native grapheme stops.
// Skip whitespace, then traverse one run of word or punctuation graphemes.
fn (mut editor Editor) word_target(direction int) !int {
	active := editor.active_tab
	offset := editor.tabs[active].document.cursor
	row := editor.tabs[active].document.position(offset).row
	start := editor.tabs[active].document.line_start(row)
	end := editor.tabs[active].document.line_end(row)
	if direction < 0 && offset == start { return imax(0, offset - 1) }
	if direction > 0 && offset == end { return imin(editor.tabs[active].document.len(), offset + 1) }
	line := editor.tabs[active].document.line(row)
	defer { drop_owned(line) }
	stops := editor.window.grapheme_boundaries(&line)!
	defer { drop_owned(stops) }
	local := offset - start
	mut index := 0
	limit := if direction < 0 { 0 } else { stops.len - 1 }
	if direction < 0 {
		index = stops.len - 1
		for stops[index - 1] >= local { index-- }
	} else {
		for stops[index + 1] <= local { index++ }
	}
	mut run := WordKind.whitespace
	for index != limit {
		next := index + direction
		kind := word_kind(&line, int(stops[imin(index, next)]))
		if run != .whitespace && kind != run { break }
		run = kind
		index = next
	}
	return start + int(stops[index])
}

fn (mut editor Editor) move_word(direction int, extend bool) ! {
	active := editor.active_tab
	target := if editor.tabs[active].document.has_selection() && !extend {
		range := editor.tabs[active].document.selection_range()
		if direction < 0 { range.start } else { range.end }
	} else {
		editor.word_target(direction)!
	}
	editor.tabs[active].document.set_cursor(target, extend)
	editor.tabs[active].preferred_x = -1
}

// A positioned open or Go to Line can place a cursor inside a grapheme.
// Round the edited range outward without changing the selection saved for undo.
fn (mut editor Editor) word_delete_edge(offset int, direction int) !int {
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

fn (mut editor Editor) delete_word(direction int) ! {
	active := editor.active_tab
	range := editor.tabs[active].document.selection_range()
	mut start := range.start
	mut end := range.end
	if start == end {
		target := editor.word_target(direction)!
		start = imin(target, start)
		end = imax(target, end)
	}
	if start == end { return }
	start = editor.word_delete_edge(start, -1)!
	end = editor.word_delete_edge(end, 1)!
	editor.tabs[active].document.break_undo_group()
	editor.tabs[active].document.replace_range(start, end, ''.to_owned()) or { editor.report(err.msg()) }
	editor.tabs[active].document.break_undo_group()
	editor.tabs[active].preferred_x = -1
}
