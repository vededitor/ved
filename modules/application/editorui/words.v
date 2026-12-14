// SPDX-License-Identifier: GPL-3.0-or-later
module editorui

import modules.application.editorapp
import modules.platform.native.editorplatform
import encoding.utf8
import modules.vim.vimmotion as unicode

enum WordKind {
	whitespace
	word
	punctuation
	number
}

enum WordMotion {
	word
	subword
	address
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
	return editor.word_at_offset(editor.tabs[editor.active_tab].document.cursor)!
}

fn (mut editor Editor) word_at_offset(cursor int) !editorapp.SelectionRange {
	document := &editor.tabs[editor.active_tab].document
	row := document.position(cursor).row
	start := document.line_start(row)
	line := document.line(row)
	defer { drop_owned(line) }
	word := editor.word_range(&line, cursor - start, true)!
	return editorapp.SelectionRange{ start: start + word.start, end: start + word.end }
}

fn (mut editor Editor) select_words() ! {
	active := editor.active_tab
	if !editor.tabs[active].document.has_other_selections() {
		editor.select_word_at_caret()!
		return
	}
	mut words := []editorapp.SelectionState{}
	mut found := false
	for selection in editor.tabs[active].document.selections() {
		word := editor.word_at_offset(selection.cursor)!
		if word.start == word.end {
			words << selection
			continue
		}
		found = true
		backward := selection.cursor < selection.anchor
		words << editorapp.SelectionState{
			anchor: if backward { word.end } else { word.start }
			cursor: if backward { word.start } else { word.end }
			id: selection.id
		}
	}
	if found {
		editor.tabs[active].document.select_ranges(&words)
	} else {
		editor.report('No word at the caret.')
	}
}

fn (mut editor Editor) select_word_at_caret() ! {
	word := editor.word_at_caret()!
	if word.start < word.end {
		editor.tabs[editor.active_tab].document.select_range(word.start, word.end)
	} else {
		editor.report('No word at the caret.')
	}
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
	motion := if subword { WordMotion.subword } else { WordMotion.word }
	return start + editor.line_word_target(&line, offset - start, direction, motion)!
}

fn (mut editor Editor) line_word_target(line &string, local int, direction int, motion WordMotion) !int {
	if (direction < 0 && local == 0) || (direction > 0 && local == line.len) { return local }
	stops := editor.window.grapheme_boundaries(line)!
	defer { drop_owned(stops) }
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
		at := int(stops[imin(index, next)])
		// Go to Line keeps the L and C markers separate from their numbers.
		kind := if motion == .address && (*line)[at].is_digit() { WordKind.number } else { word_kind(line, at) }
		if run != .whitespace {
			if kind != run || (motion == .subword && is_subword_boundary(line, int(stops[index - 1]), int(stops[index]))) {
				break
			}
		}
		run = kind
		index = next
	}
	return int(stops[index])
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
