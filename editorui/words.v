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

fn (mut editor Editor) word_at_caret() !editorapp.SelectionRange {
	document := &editor.tabs[editor.active_tab].document
	cursor := document.cursor
	row := document.position(cursor).row
	start := document.line_start(row)
	line := document.line(row)
	defer { drop_owned(line) }
	word := editor.word_range(&line, cursor - start, true)!
	return editorapp.SelectionRange{ start: start + word.start, end: start + word.end }
}

fn (mut editor Editor) select_word_at_caret() ! {
	word := editor.word_at_caret()!
	if word.start < word.end {
		editor.tabs[editor.active_tab].document.select_range(word.start, word.end)
	} else {
		editor.report('No word at the caret.')
	}
}

// select_next_occurrence is Zed's Cmd+D: without a selection it selects
// the word at the caret. Adding the next occurrence needs multiple
// cursors, which zed.v doesn't have yet; like Zed, nothing happens when
// there is none.
fn (mut editor Editor) select_next_occurrence() ! {
	document := &editor.tabs[editor.active_tab].document
	if !document.has_selection() {
		word := editor.word_at_caret()!
		if word.start < word.end {
			editor.tabs[editor.active_tab].document.select_range(word.start, word.end)
			editor.changed()
		}
		return
	}
	selected := document.selected_text()
	defer { drop_owned(selected) }
	text := document.text()
	defer { drop_owned(text) }
	if text.count(selected) > 1 { editor.report('Multiple cursors are not available yet.') }
}

fn (mut editor Editor) word_range(line &string, offset int, at_caret bool) !editorapp.SelectionRange {
	stops := editor.window.grapheme_boundaries(line)!
	defer { drop_owned(stops) }
	last := stops.len - 1
	mut index := 0
	for index < last && int(stops[index + 1]) <= offset { index++ }
	// A caret directly after a word can still select it. Mouse selection uses
	// the grapheme the user clicked, including punctuation and whitespace.
	if at_caret && index > 0 && int(stops[index]) == offset
		&& (index == last || word_kind(line, int(stops[index])) != .word) {
		index--
	}
	if index == last { return editorapp.SelectionRange{ start: line.len, end: line.len } }
	kind := word_kind(line, int(stops[index]))
	if at_caret && kind != .word { return editorapp.SelectionRange{ start: offset, end: offset } }
	mut first := index
	mut end := index + 1
	for first > 0 && word_kind(line, int(stops[first - 1])) == kind { first-- }
	for end < last && word_kind(line, int(stops[end])) == kind { end++ }
	return editorapp.SelectionRange{ start: int(stops[first]), end: int(stops[end]) }
}

fn is_subword_boundary(text &string, left_at int, right_at int) bool {
	left, _ := utf8.decode_rune_at(*text, left_at)
	right, _ := utf8.decode_rune_at(*text, right_at)
	return (left == `_`) != (right == `_`)
		|| (unicode.unicode_lowercase(left) && unicode.unicode_uppercase(right))
}

// Use the default translated Zed word classes on native grapheme stops.
// Skip whitespace, then traverse one run of word or punctuation graphemes.
fn (mut editor Editor) word_target(direction int, subword bool) !int {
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
		if run != .whitespace {
			if kind != run || (subword && is_subword_boundary(&line, int(stops[index - 1]), int(stops[index]))) {
				break
			}
		}
		run = kind
		index = next
	}
	return start + int(stops[index])
}

fn (mut editor Editor) move_word(direction int, extend bool, subword bool) ! {
	active := editor.active_tab
	target := if editor.tabs[active].document.has_selection() && !extend {
		range := editor.tabs[active].document.selection_range()
		if direction < 0 { range.start } else { range.end }
	} else {
		editor.word_target(direction, subword)!
	}
	editor.tabs[active].document.set_cursor(target, extend)
	editor.tabs[active].preferred_x = -1
}

fn (mut editor Editor) delete_word(direction int, subword bool) ! {
	active := editor.active_tab
	range := editor.tabs[active].document.selection_range()
	mut start := range.start
	mut end := range.end
	if start == end {
		target := editor.word_target(direction, subword)!
		start = imin(target, start)
		end = imax(target, end)
	}
	editor.remove_range_on_grapheme_boundaries(start, end, false)!
}
