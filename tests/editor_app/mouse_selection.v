// SPDX-License-Identifier: GPL-3.0-or-later
module main

import editorapp
import editorplatform as platform
import editorui
import os
import time

fn pointer_x(mut editor editorui.Editor, line &string, start int, end int) !f64 {
	left := editor.window.caret_x(line, editorui.default_editor_font_size, start)!
	right := editor.window.caret_x(line, editorui.default_editor_font_size, end)!
	return editor.text_left() + left + (right - left) * 0.8
}

fn check_mouse_selection() ! {
	mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(480, 359)!, 480, 359)!
	word := 'cafe\u0301'
	word_start := 'left '.len
	word_end := word_start + word.len
	emoji_start := word_end + ':: '.len
	emoji_end := emoji_start + '👩‍💻'.len
	line := 'left ${word}:: 👩‍💻 right'
	text := line + '\nsecond line\n\nlast'
	send(mut editor, 0, 0, text.clone())
	send(mut editor, platform.key_home, platform.mod_control, ''.to_owned())
	editor.frame()!

	line_height := editor.row_height()
	word_x := pointer_x(mut editor, &line, word_end - 'e\u0301'.len, word_end)!
	left_x := pointer_x(mut editor, &line, 1, 2)!
	right_x := pointer_x(mut editor, &line, line.len - 2, line.len - 1)!
	punctuation_x := pointer_x(mut editor, &line, word_end + 1, word_end + 2)!
	emoji_x := pointer_x(mut editor, &line, emoji_start, emoji_end)!
	editor.handle_event(&platform.Event{ kind: .mouse_down, button: 1, click_count: 2, x: word_x, y: 116 })!
	assert editor.document().selected_text() == word
	editor.handle_event(&platform.Event{ kind: .mouse_move, x: left_x, y: 116 })!
	assert editor.document().selected_text() == 'left ${word}' && editor.document().cursor == 0
	editor.handle_event(&platform.Event{ kind: .mouse_move, x: right_x, y: 116 })!
	assert editor.document().selected_text() == '${word}:: 👩‍💻 right'
	editor.handle_event(&platform.Event{ kind: .mouse_up, button: 1, x: right_x, y: 116 })!
	editor.handle_event(&platform.Event{ kind: .mouse_move, x: left_x, y: 116 })!
	assert editor.document().selected_text() == '${word}:: 👩‍💻 right'
	revision := editor.document().revision()
	open_command_palette(mut editor, 'Undo Selection')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.document().cursor == 0 && !editor.document().has_selection()
	open_command_palette(mut editor, 'Redo Selection')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.document().selected_text() == '${word}:: 👩‍💻 right'
	assert editor.document().revision() == revision
	editor.handle_event(&platform.Event{ kind: .mouse_down, button: 1, click_count: 2, x: punctuation_x, y: 116 })!
	assert editor.document().selected_text() == '::'
	editor.handle_event(&platform.Event{ kind: .mouse_down, button: 1, click_count: 2, x: emoji_x, y: 116 })!
	assert editor.document().selected_text() == '👩‍💻'
	editor.handle_event(&platform.Event{ kind: .mouse_down, button: 1, click_count: 2, x: editor.text_left() + editor.wrap_width(), y: 116 })!
	assert !editor.document().has_selection() && editor.document().cursor == line.len
	editor.handle_event(&platform.Event{ kind: .mouse_down, button: 1, click_count: 3, x: editor.text_left() + 13, y: 116 + line_height })!
	assert editor.document().selected_text() == 'second line\n'
	editor.handle_event(&platform.Event{ kind: .mouse_move, x: editor.text_left() + 13, y: 116 })!
	assert editor.document().selected_text() == line + '\nsecond line\n' && editor.document().cursor == 0
	editor.handle_event(&platform.Event{ kind: .mouse_move, x: editor.text_left() + 13, y: 116 + line_height * 3 })!
	assert editor.document().selected_text() == 'second line\n\nlast'
	editor.handle_event(&platform.Event{ kind: .mouse_down, button: 1, click_count: 3, x: editor.text_left() + 13, y: 116 + line_height * 2 })!
	assert editor.document().selected_text() == '\n'
	editor.handle_event(&platform.Event{ kind: .mouse_down, button: 1, click_count: 1, x: left_x, y: 116 })!
	anchor := editor.document().cursor
	editor.handle_event(&platform.Event{ kind: .mouse_down, button: 1, click_count: 1, modifiers: platform.mod_shift, x: word_x, y: 116 })!
	assert editor.document().anchor == anchor && editor.document().selected_text().ends_with(word)

	editor.handle_event(&platform.Event{ kind: .mouse_down, button: 1, click_count: 1, x: 40, y: 116 + line_height })!
	assert editor.document().selected_text() == 'second line\n'
	editor.handle_event(&platform.Event{ kind: .mouse_move, x: 100, y: 116 })!
	assert editor.document().selected_text() == line + '\nsecond line\n' && editor.document().cursor == 0
	editor.handle_event(&platform.Event{ kind: .mouse_move, x: 100, y: 116 + line_height * 3 })!
	assert editor.document().selected_text() == 'second line\n\nlast'
	editor.handle_event(&platform.Event{ kind: .mouse_up, button: 1 })!
	editor.handle_event(&platform.Event{ kind: .mouse_move, x: 100, y: 116 })!
	assert editor.document().selected_text() == 'second line\n\nlast'
	editor.handle_event(&platform.Event{ kind: .mouse_down, button: 1, click_count: 1, x: 40, y: 116 + line_height * 2 })!
	assert editor.document().selected_text() == '\n'
	assert editor.document().text() == text
	println('editor integration: mouse word and line selection, gutter dragging, Unicode graphemes, and single-step selection undo/redo passed')
}

fn check_document_context_menu() ! {
	first := 'café text'
	text := '${first}\nSecond line\n'
	document := editorapp.new_document(text.clone())!
	mut editor := editorui.new_editor(document, platform.headless(480, 359)!, 480, 359)!
	send(mut editor, platform.key_end, platform.mod_shift, '')
	selected_x := pointer_x(mut editor, &first, 2, 3)!
	anchor := editor.document().anchor
	cursor := editor.document().cursor
	$if macos {
		editor.handle_event(&platform.Event{ kind: .mouse_down, button: 1, modifiers: platform.mod_control, x: selected_x, y: 116 })!
	} $else {
		editor.handle_event(&platform.Event{ kind: .mouse_down, button: 3, x: selected_x, y: 116 })!
	}
	assert editor.prompt == .document_menu
	assert editor.document().anchor == anchor && editor.document().cursor == cursor
	editor.frame()!
	$if macos {
		// Zed's menu, three quarters of the 359-point window tall, ends 8
		// points above the bottom, at 80. Its first row is Go to Definition.
		editor.handle_event(&platform.Event{ kind: .mouse_down, button: 1, x: selected_x + 12, y: 95 })!
		assert editor.prompt == .none && editor.status == 'Go to Definition is not available yet.'
		editor.handle_event(&platform.Event{ kind: .mouse_down, button: 3, x: selected_x, y: 116 })!
		// Up selects the last enabled entry, Paste; Copy is two above it.
		send(mut editor, platform.key_up, 0, '')
		send(mut editor, platform.key_up, 0, '')
		send(mut editor, platform.key_up, 0, '')
		send(mut editor, platform.key_enter, 0, '')
	} $else {
		// The second row is Copy.
		editor.handle_event(&platform.Event{ kind: .mouse_down, button: 1, x: selected_x + 12, y: 162 })!
	}
	// A headless clipboard failure keeps the selection.
	assert editor.prompt == .none && editor.status.contains('OS clipboard')
	assert editor.document().selected_text() == first

	second_y := 116 + editor.row_height()
	editor.handle_event(&platform.Event{ kind: .mouse_down, button: 3, x: editor.text_left() - 1, y: second_y })!
	assert editor.prompt == .document_menu && !editor.document().has_selection()
	assert editor.document().cursor == editor.document().line_start(1)
	editor.handle_event(&platform.Event{ kind: .mouse_down, button: 1, x: 10, y: 48 })!
	assert editor.prompt == .none && editor.document().cursor == editor.document().line_start(1)

	open_command_palette(mut editor, 'Toggle Read-Only Mode')
	send(mut editor, platform.key_enter, 0, '')
	editor.handle_event(&platform.Event{ kind: .mouse_down, button: 3, x: selected_x, y: 116 })!
	$if macos {
		// Without a selection, Add to Agent Thread is gone. Scroll two rows
		// to click the disabled Cut row, then skip disabled Paste with Up,
		// selecting Copy and Trim.
		editor.frame()!
		editor.handle_event(&platform.Event{ kind: .scroll, x: selected_x + 12, y: 200, wheel_y: 2 })!
		editor.frame()!
		editor.handle_event(&platform.Event{ kind: .mouse_down, button: 1, x: selected_x + 12, y: 300 })!
		assert editor.prompt == .document_menu && editor.document().text() == text
		send(mut editor, platform.key_up, 0, '')
		send(mut editor, platform.key_enter, 0, '')
		assert editor.prompt == .none && editor.status.contains('OS clipboard')
		assert editor.document().text() == text
		send(mut editor, `a`, platform.mod_super, '')
	} $else {
		// Click the disabled Cut row, then move from Copy past disabled Paste.
		editor.handle_event(&platform.Event{ kind: .mouse_down, button: 1, x: selected_x + 12, y: 134 })!
		assert editor.prompt == .document_menu && editor.document().text() == text
		send(mut editor, platform.key_down, 0, '')
		send(mut editor, platform.key_enter, 0, '')
	}
	assert editor.prompt == .none && editor.document().selected_text() == text

	editor.go_to_location(editorapp.FileLocation{ line: 1 })
	send(mut editor, platform.key_end, platform.mod_shift, '')
	open_command_palette(mut editor, $if macos { 'editor: open context menu' } $else { 'Open Editor Context Menu' })
	send(mut editor, platform.key_enter, 0, '')
	assert editor.prompt == .document_menu && editor.document().selected_text() == first
	editor.frame()!
	$if macos {
		// The document is still read-only, so Up skips Paste: Copy is the
		// second enabled entry from the end.
		for _ in 0 .. 2 { send(mut editor, platform.key_up, 0, '') }
		send(mut editor, platform.key_enter, 0, '')
	} $else {
		// The menu opens below the caret at the end of the first display row.
		caret_x := editor.text_left() + editor.window.caret_x(&first, editorui.default_editor_font_size, first.len)!
		editor.handle_event(&platform.Event{ kind: .mouse_down, button: 1, x: caret_x + 12, y: second_y + 42 })!
	}
	assert editor.prompt == .none && editor.status.contains('OS clipboard')
	assert editor.document().anchor == anchor && editor.document().cursor == cursor
	println('editor integration: text context menu preserves selection and routes mouse, palette, and read-only actions')
	check_copy_and_trim()!
	$if macos {
		check_select_next_occurrence()!
		check_multiple_cursors()!
	}
}

fn check_exhausted_occurrences_viewport() ! {
	cmd := platform.mod_super
	text := '\nword\nword\n' + 'other text\n'.repeat(60)
	mut editor := editorui.new_editor(editorapp.new_document(text.clone())!, platform.headless(480, 359)!, 480, 359)!
	scroll := platform.Event{ kind: .scroll, x: 240, y: 224, wheel_y: 8 }
	editor.frame()!
	editor.handle_event(&scroll)!
	empty := navigation_view_checksum(mut editor, 480, 359)!
	send(mut editor, `d`, cmd, '')
	assert editor.document().cursor == 0 && !editor.document().has_selection()
	assert navigation_view_checksum(mut editor, 480, 359)! == empty

	editor.go_to_location(editorapp.FileLocation{ line: 2, column: 1 })
	send(mut editor, `d`, cmd, '')
	send(mut editor, `d`, cmd, '')
	assert editor.document().selection_count() == 2
	selections := editor.document().selections()
	origin := navigation_view_checksum(mut editor, 480, 359)!
	editor.handle_event(&scroll)!
	scrolled := navigation_view_checksum(mut editor, 480, 359)!
	assert scrolled != origin

	send(mut editor, `d`, cmd, '')
	assert navigation_view_checksum(mut editor, 480, 359)! == scrolled
	send(mut editor, `k`, cmd, '')
	send(mut editor, `d`, cmd, '')
	assert navigation_view_checksum(mut editor, 480, 359)! == scrolled
	send(mut editor, `l`, cmd | platform.mod_shift, '')
	assert navigation_view_checksum(mut editor, 480, 359)! == scrolled
	assert editor.document().selections() == selections
}

fn check_occurrence_history() ! {
	cmd := platform.mod_super
	mut editor := editorui.new_editor(editorapp.new_document('one one one one')!, platform.headless(480, 359)!, 480, 359)!
	caret := editor.document().selections()
	revision := editor.document().revision()
	send(mut editor, `d`, cmd, '')
	word := editor.document().selections()
	send(mut editor, `d`, cmd, '')
	pair := editor.document().selections()
	send(mut editor, `k`, cmd, '')
	send(mut editor, `d`, cmd, '')
	skipped := editor.document().selections()
	assert skipped.map(it.cursor) == [3, 11]
	send(mut editor, `l`, cmd | platform.mod_shift, '')
	matches := editor.document().selections()
	assert matches.len == 4 && editor.document().cursor == 11
	for expected in [skipped.clone(), pair.clone(), word.clone(), caret.clone()] {
		open_command_palette(mut editor, 'Undo Selection')
		send(mut editor, platform.key_enter, 0, '')
		assert editor.document().selections() == expected
	}
	for expected in [word.clone(), pair.clone(), skipped.clone(), matches.clone()] {
		open_command_palette(mut editor, 'Redo Selection')
		send(mut editor, platform.key_enter, 0, '')
		assert editor.document().selections() == expected
	}
	open_command_palette(mut editor, 'Undo Selection')
	send(mut editor, platform.key_enter, 0, '')
	send(mut editor, `d`, cmd, '')
	assert editor.document().selections().map(it.cursor) == [3, 11, 15]
	open_command_palette(mut editor, 'Redo Selection')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.status == 'No later selection.' && editor.document().revision() == revision

	mut direct := editorui.new_editor(editorapp.new_document('one alone one')!, platform.headless(480, 359)!, 480, 359)!
	send(mut direct, `l`, cmd | platform.mod_shift, '')
	assert direct.document().selections().map(it.cursor) == [3, 13]
	open_command_palette(mut direct, 'Undo Selection')
	send(mut direct, platform.key_enter, 0, '')
	assert direct.document().selections() == caret

	// A restored whole-word search must still skip the suffix in "alone".
	mut words := editorui.new_editor(editorapp.new_document('one alone ONE one')!, platform.headless(480, 359)!, 480, 359)!
	send(mut words, `d`, cmd, '')
	send(mut words, `d`, cmd, '')
	assert words.document().selections().map(it.cursor) == [3, 13]
	for action in ['Undo Selection', 'Undo Selection', 'Redo Selection'] {
		open_command_palette(mut words, action)
		send(mut words, platform.key_enter, 0, '')
	}
	send(mut words, `d`, cmd, '')
	assert words.document().selections().map(it.cursor) == [3, 13]
	send(mut words, `d`, cmd, '')
	assert words.document().selections().map(it.cursor) == [3, 13, 17]
	open_command_palette(mut words, 'Undo Selection')
	send(mut words, platform.key_enter, 0, '')
	send(mut words, `l`, cmd | platform.mod_shift, '')
	assert words.document().selections().map(it.cursor) == [3, 13, 17]

	// An explicit range with the same text still permits substring matches.
	mut doc := editorapp.new_document('one alone one')!
	doc.select_range(0, 3)
	mut explicit := editorui.new_editor(doc, platform.headless(480, 359)!, 480, 359)!
	send(mut explicit, `d`, cmd, '')
	open_command_palette(mut explicit, 'Undo Selection')
	send(mut explicit, platform.key_enter, 0, '')
	send(mut explicit, `d`, cmd, '')
	assert explicit.document().selections().map(it.cursor) == [3, 9]
}

fn check_cancel_selection_history() ! {
	cmd := platform.mod_super
	mut editor := editorui.new_editor(editorapp.new_document('one alone one one')!, platform.headless(480, 359)!, 480, 359)!
	// Start at the last word so the oldest selection follows the newest in the buffer.
	editor.go_to_location(editorapp.FileLocation{ line: 1, column: 15 })
	send(mut editor, `d`, cmd, '')
	oldest := editor.document().selections()
	send(mut editor, `d`, cmd, '')
	pair := editor.document().selections()
	assert pair.map(it.cursor) == [3, 17] && editor.document().cursor == 3
	send(mut editor, platform.key_escape, 0, '')
	assert editor.document().selections() == oldest
	open_command_palette(mut editor, 'Undo Selection')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.document().selections() == pair
	open_command_palette(mut editor, 'Redo Selection')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.document().selections() == oldest
	open_command_palette(mut editor, 'Undo Selection')
	send(mut editor, platform.key_enter, 0, '')
	send(mut editor, `d`, cmd, '')
	assert editor.document().selections().map(it.cursor) == [3, 13, 17]
}

fn check_multi_movement_history() ! {
	cmd := platform.mod_super
	mut editor := editorui.new_editor(editorapp.new_document('one one alone one')!, platform.headless(480, 359)!, 480, 359)!
	send(mut editor, `d`, cmd, '')
	send(mut editor, `d`, cmd, '')
	pair := editor.document().selections()
	send(mut editor, platform.key_right, 0, '')
	carets := editor.document().selections()
	assert carets.map(it.anchor) == [3, 7]
	send(mut editor, platform.key_left, platform.mod_shift, '')
	extended := editor.document().selections()
	assert extended.map(it.cursor) == [2, 6]
	send(mut editor, platform.key_left, cmd, '')
	merged := editor.document().selections()
	assert merged.len == 1 && merged[0].cursor == 0
	for expected in [extended.clone(), carets.clone(), pair.clone()] {
		open_command_palette(mut editor, 'Undo Selection')
		send(mut editor, platform.key_enter, 0, '')
		assert editor.document().selections() == expected
	}
	for expected in [carets.clone(), extended.clone(), merged.clone()] {
		open_command_palette(mut editor, 'Redo Selection')
		send(mut editor, platform.key_enter, 0, '')
		assert editor.document().selections() == expected
	}
	for _ in 0 .. 3 {
		open_command_palette(mut editor, 'Undo Selection')
		send(mut editor, platform.key_enter, 0, '')
	}
	send(mut editor, `d`, cmd, '')
	assert editor.document().selections().map(it.cursor) == [3, 7, 17]

	// A movement that leaves every caret in place must preserve redo.
	mut lines := editorui.new_editor(editorapp.new_document('one\ntwo')!, platform.headless(480, 359)!, 480, 359)!
	send(mut lines, platform.key_down, cmd | platform.mod_alt, '')
	send(mut lines, platform.key_end, 0, '')
	ends := lines.document().selections()
	assert ends.map(it.cursor) == [3, 7]
	open_command_palette(mut lines, 'Undo Selection')
	send(mut lines, platform.key_enter, 0, '')
	assert lines.document().selections().map(it.cursor) == [0, 4]
	send(mut lines, platform.key_home, 0, '')
	open_command_palette(mut lines, 'Redo Selection')
	send(mut lines, platform.key_enter, 0, '')
	assert lines.document().selections() == ends
}

fn check_mouse_occurrence_history() ! {
	line := 'one one alone one'
	for modifiers in [u32(0), platform.mod_alt] {
		mut editor := editorui.new_editor(editorapp.new_document(line.clone())!, platform.headless(480, 359)!, 480, 359)!
		send(mut editor, `d`, platform.mod_super, '')
		send(mut editor, `d`, platform.mod_super, '')
		pair := editor.document().selections()
		editor.frame()!
		start := pointer_x(mut editor, &line, 7, 8)!
		end := if modifiers == 0 { pointer_x(mut editor, &line, 9, 10)! } else { start }
		editor.handle_event(&platform.Event{ kind: .mouse_down, button: 1, modifiers: modifiers, x: start, y: 116 })!
		if modifiers == 0 {
			editor.handle_event(&platform.Event{ kind: .mouse_move, x: end, y: 116 })!
		}
		editor.handle_event(&platform.Event{ kind: .mouse_up, button: 1, modifiers: modifiers, x: end, y: 116 })!
		if modifiers == 0 {
			assert editor.document().selected_text() == 'al'
		} else {
			assert editor.document().selections().map(it.cursor) == [3, 7, 8]
		}
		open_command_palette(mut editor, 'Undo Selection')
		send(mut editor, platform.key_enter, 0, '')
		assert editor.document().selections() == pair
		// Continue whole-word matching past the suffix in "alone".
		send(mut editor, `d`, platform.mod_super, '')
		assert editor.document().selections().map(it.cursor) == [3, 7, 17]
	}
}

fn check_keyboard_occurrence_history() ! {
	cmd := platform.mod_super
	for key in [platform.key_right, u64(`a`), u64(`i`)] {
		mut editor := editorui.new_editor(editorapp.new_document('one alone one alone one\nnext')!, platform.headless(480, 359)!, 480, 359)!
		send(mut editor, `d`, cmd, '')
		if key != platform.key_right { send(mut editor, `d`, cmd, '') }
		before := editor.document().selections()
		send(mut editor, key, if key == platform.key_right { u32(0) } else { cmd }, '')
		after := editor.document().selections()
		assert after.len == 1
		match key {
			platform.key_right { assert after[0].anchor == 3 && after[0].cursor == 3 }
			`a` { assert editor.document().selected_text() == editor.document().text() }
			else { assert editor.document().selected_text() == 'one alone one alone one\n' }
		}
		for step, action in ['Undo Selection', 'Redo Selection', 'Undo Selection'] {
			open_command_palette(mut editor, action)
			send(mut editor, platform.key_enter, 0, '')
			if step == 1 {
				assert editor.document().selections() == after
			} else {
				assert editor.document().selections() == before
			}
		}
		send(mut editor, `d`, cmd, '')
		assert editor.document().selection_count() == before.len + 1
		assert editor.document().cursor == if before.len == 1 { 13 } else { 23 }
	}
}

fn check_occurrences_after_copy_and_zoom() ! {
	cmd := platform.mod_super
	services := platform.HostServices{
		set_title: fn (_ string) {}
		set_clipboard: fn (text string) bool { return text == 'one\nONE' }
		clipboard_text: fn () ?string { return none }
	}
	mut editor := editorui.new_editor(editorapp.new_document('one ONE alone one')!, platform.hosted(480, 359, services)!, 480, 359)!
	send(mut editor, `d`, cmd, '')
	send(mut editor, `d`, cmd, '')
	pair := editor.document().selections()
	assert pair.map(it.cursor) == [3, 7]
	send(mut editor, `c`, cmd, '')
	assert editor.status == '' && editor.document().selections() == pair
	send(mut editor, `d`, cmd, '')
	assert editor.document().selections().map(it.cursor) == [3, 7, 17]
	open_command_palette(mut editor, 'Undo Selection')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.document().selections() == pair

	height := editor.row_height()
	for key in [u64(`=`), `-`, `0`] {
		send(mut editor, key, cmd, '')
		assert editor.document().selections() == pair
		if key == `=` { assert editor.row_height() > height }
	}
	assert editor.row_height() == height
	send(mut editor, `z`, cmd | platform.mod_alt, '')
	assert editor.status == 'Soft wrap on' && editor.document().selections() == pair
	open_command_palette(mut editor, 'Redo Selection')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.document().selections().map(it.cursor) == [3, 7, 17]
	open_command_palette(mut editor, 'Undo Selection')
	send(mut editor, platform.key_enter, 0, '')
	send(mut editor, `l`, cmd | platform.mod_shift, '')
	assert editor.document().selections().map(it.cursor) == [3, 7, 17]
}

fn check_occurrences_across_save_and_tabs() ! {
	cmd := platform.mod_super
	path := os.join_path(os.temp_dir(), 'zed-v-occurrences-${os.getpid()}.txt')
	os.write_file(path, 'one alone one alone one')!
	defer { os.rm(path) or {} }
	mut editor := editorui.new_editor(editorapp.open_document(path.clone())!, platform.headless(480, 359)!, 480, 359)!
	send(mut editor, 0, 0, 'one ')
	send(mut editor, `d`, cmd, '')
	send(mut editor, `d`, cmd, '')
	pair := editor.document().selections()
	assert pair.map(it.cursor) == [7, 17]
	send(mut editor, `s`, cmd, '')
	assert os.read_file(path)! == 'one one alone one alone one'
	assert editor.document().selections() == pair
	send(mut editor, `d`, cmd, '')
	assert editor.document().selections().map(it.cursor) == [7, 17, 27]
	open_command_palette(mut editor, 'Undo Selection')
	send(mut editor, platform.key_enter, 0, '')
	send(mut editor, `s`, cmd | platform.mod_shift, '')
	assert editor.prompt == .save_as
	send(mut editor, platform.key_escape, 0, '')
	send(mut editor, `s`, cmd | platform.mod_alt, '')
	assert editor.status == 'No unsaved files.'
	send(mut editor, `n`, cmd, '')
	assert editor.document().len() == 0
	send(mut editor, `1`, cmd, '')
	assert editor.document().selections() == pair
	send(mut editor, `2`, cmd, '')
	assert editor.document().len() == 0
	send(mut editor, `1`, cmd, '')
	assert editor.document().selections() == pair
	send(mut editor, platform.key_tab, cmd, '')
	assert editor.document().len() == 0
	send(mut editor, `w`, cmd, '')
	assert editor.document().selections() == pair
	send(mut editor, `d`, cmd, '')
	assert editor.document().selections().map(it.cursor) == [7, 17, 27]
}

fn check_occurrence_edit_history() ! {
	cmd := platform.mod_super
	text := 'one alone one alone one\n'
	for count in [1, 2] {
		mut editor := editorui.new_editor(editorapp.new_document(text.clone())!, platform.headless(480, 359)!, 480, 359)!
		for _ in 0 .. count { send(mut editor, `d`, cmd, '') }
		before := editor.document().selections()
		send(mut editor, 0, 0, 'x')
		send(mut editor, 0, 0, 'y')
		edited := editor.document().text()
		after := editor.document().selections()
		assert edited != text && after.len == count
		send(mut editor, `z`, cmd, '')
		assert editor.document().text() == text && editor.document().selections() == before
		// An intervening selection changes the primary id without invalidating text redo.
		send(mut editor, `d`, cmd, '')
		assert editor.document().selection_count() == count + 1
		send(mut editor, `z`, cmd | platform.mod_shift, '')
		assert editor.document().text() == edited && editor.document().selections() == after
		assert !editor.document().select_next_state().wordwise
		send(mut editor, `z`, cmd, '')
		assert editor.document().selections() == before
		send(mut editor, `d`, cmd, '')
		expected := if count == 1 { 13 } else { 23 }
		assert editor.document().cursor == expected
	}

	// A format-only transaction keeps the original matches on both sides.
	mut editor := editorui.new_editor(editorapp.new_document(text.clone())!, platform.headless(480, 359)!, 480, 359)!
	send(mut editor, `d`, cmd, '')
	send(mut editor, `d`, cmd, '')
	send(mut editor, `l`, platform.mod_control | platform.mod_shift, '')
	send(mut editor, `c`, 0, '')
	assert editor.document().line_ending_label() == 'CRLF'
	send(mut editor, `z`, cmd, '')
	send(mut editor, `z`, cmd | platform.mod_shift, '')
	send(mut editor, `l`, cmd | platform.mod_shift, '')
	assert editor.document().selections().map(it.cursor) == [3, 13, 23]
}

fn check_select_next_occurrence() ! {
	check_occurrence_edit_history()!
	check_occurrences_across_save_and_tabs()!
	check_occurrences_after_copy_and_zoom()!
	check_keyboard_occurrence_history()!
	check_mouse_occurrence_history()!
	check_multi_movement_history()!
	check_cancel_selection_history()!
	check_occurrence_history()!
	check_exhausted_occurrences_viewport()!
	text := 'fn main() {}\nmain\nalone\n'
	mut editor := editorui.new_editor(editorapp.new_document(text.clone())!, platform.headless(480, 359)!, 480, 359)!
	editor.go_to_location(editorapp.FileLocation{ line: 3, column: 2 })
	send(mut editor, `d`, platform.mod_super, '')
	send(mut editor, `d`, platform.mod_super, '')
	assert editor.document().selected_text() == 'alone' && editor.document().selection_count() == 1
	editor.go_to_location(editorapp.FileLocation{ line: 1, column: 5 })
	send(mut editor, `d`, platform.mod_super, '')
	assert editor.document().selected_text() == 'main' && editor.document().selection_count() == 1
	// The next whole word joins as the newest selection.
	send(mut editor, `d`, platform.mod_super, '')
	assert editor.document().selection_count() == 2 && editor.document().selected_text() == 'main'
	assert editor.cursor_position_label() == '2:5 (2 selections, 2 lines, 8 characters)'
	send(mut editor, `d`, platform.mod_super, '')
	assert editor.document().selection_count() == 2
	// Typing replaces every selection, and Undo restores them all.
	send(mut editor, 0, 0, 'x')
	assert editor.document().text() == 'fn x() {}\nx\nalone\n' && editor.document().selection_count() == 2
	send(mut editor, platform.key_backspace, 0, '')
	send(mut editor, 0, 0, 'run')
	assert editor.document().text() == 'fn run() {}\nrun\nalone\n'
	send(mut editor, `z`, platform.mod_super, '')
	assert editor.document().text() == text
	assert editor.document().selection_count() == 2
	send(mut editor, `z`, platform.mod_super | platform.mod_shift, '')
	assert editor.document().text() == 'fn run() {}\nrun\nalone\n'
	assert editor.document().selections().map(it.cursor) == [6, 15]
	send(mut editor, `z`, platform.mod_super, '')
	// Escape keeps the oldest selection.
	send(mut editor, platform.key_escape, 0, '')
	assert editor.document().selection_count() == 1
	assert editor.document().position(editor.document().cursor) == editorapp.Position{ row: 0, column: 7 }
	// Cmd+K Cmd+D moves the newest selection to the next match instead.
	other := 'main\nmain\nmain\n'
	mut skipping := editorui.new_editor(editorapp.new_document(other.clone())!, platform.headless(480, 359)!, 480, 359)!
	send(mut skipping, `d`, platform.mod_super, '')
	send(mut skipping, `d`, platform.mod_super, '')
	assert skipping.document().selection_count() == 2
	send(mut skipping, `k`, platform.mod_super, '')
	send(mut skipping, `d`, platform.mod_super, '')
	assert skipping.document().selection_count() == 2
	ranges := skipping.document().selections().map(it.range())
	assert ranges == [editorapp.SelectionRange{ start: 0, end: 4 }, editorapp.SelectionRange{ start: 10, end: 14 }]
	println('editor integration: Cmd+D adds the next whole word, edits every selection, and Escape keeps the oldest')
}

fn check_vertical_cursor_viewport() ! {
	width := 760
	height := 359
	for below in [false, true] {
		mut editor := navigation_view_editor(width, height)!
		if below { send(mut editor, platform.key_end, platform.mod_control, '') }
		selections := editor.document().selections()
		origin := navigation_view_checksum(mut editor, width, height)!
		editor.handle_event(&platform.Event{ kind: .scroll, x: 240, y: 224, wheel_y: if below { -8 } else { 8 } })!
		scrolled := navigation_view_checksum(mut editor, width, height)!
		assert scrolled != origin
		key := if below { platform.key_down } else { platform.key_up }
		send(mut editor, key, platform.mod_super | platform.mod_alt, '')
		assert navigation_view_checksum(mut editor, width, height)! == scrolled

		// Try the same direction from Selection Controls, then add a cursor
		// in the opposite direction and verify that it comes into view.
		for direction in [below, !below] {
			editor.handle_event(&platform.Event{ kind: .mouse_down, button: 1, x: f64(width) - 42, y: 89 })!
			assert editor.prompt == .selections_menu
			steps := if direction { 6 } else { 5 }
			for _ in 0 .. steps { send(mut editor, platform.key_down, 0, '') }
			send(mut editor, platform.key_enter, 0, '')
			assert editor.prompt == .none
			if direction == below {
				assert editor.document().selections() == selections
				assert navigation_view_checksum(mut editor, width, height)! == scrolled
			} else {
				assert editor.document().selection_count() == 2
				assert navigation_view_checksum(mut editor, width, height)! != scrolled
			}
		}
	}
}

// check_multiple_cursors adds carets above and below, moves and deletes
// at each, selects every occurrence, and drops the others for commands
// that act on one selection.
fn check_multiple_cursors() ! {
	text := 'alpha one\nbeta\ngamma three\n'
	mut editor := editorui.new_editor(editorapp.new_document(text.clone())!, platform.headless(480, 359)!, 480, 359)!
	editor.go_to_location(editorapp.FileLocation{ line: 1, column: 6 })
	$if macos {
		check_vertical_cursor_viewport()!
		add_below := platform.mod_super | platform.mod_alt
		send(mut editor, platform.key_down, add_below, '')
		// "beta" is shorter than the caret's column; the caret clamps to its end.
		assert editor.document().selection_count() == 2
		send(mut editor, platform.key_down, add_below, '')
		assert editor.document().selection_count() == 3
		send(mut editor, platform.key_home, 0, '')
		send(mut editor, 0, 0, '> ')
		assert editor.document().text() == '> alpha one\n> beta\n> gamma three\n'
		send(mut editor, platform.key_end, platform.mod_shift, '')
		assert editor.cursor_position_label() == '3:14 (3 selections, 3 lines, 24 characters)'
		send(mut editor, platform.key_left, 0, '')
		send(mut editor, platform.key_right, 0, '')
		send(mut editor, platform.key_backspace, 0, '')
		assert editor.document().text() == '> lpha one\n> eta\n> amma three\n'
		send(mut editor, platform.key_end, 0, '')
		send(mut editor, platform.key_enter, 0, '')
		assert editor.document().text() == '> lpha one\n\n> eta\n\n> amma three\n\n'
		send(mut editor, `z`, platform.mod_super, '')
		send(mut editor, `z`, platform.mod_super, '')
		assert editor.document().text() == '> alpha one\n> beta\n> gamma three\n'
		// A command for one selection keeps the newest.
		send(mut editor, platform.key_escape, 0, '')
		editor.go_to_location(editorapp.FileLocation{ line: 1, column: 1 })
		send(mut editor, platform.key_right, platform.mod_shift, '')
		send(mut editor, `l`, platform.mod_super | platform.mod_shift, '')
		assert editor.document().selection_count() == 3 && editor.document().selected_text() == '>'
		assert editor.cursor_position_label() == '1:2 (3 selections, 3 lines, 3 characters)'
		send(mut editor, `a`, platform.mod_super, '')
		assert editor.document().selection_count() == 1
		// One selection marks the other occurrences of its text, ignoring case;
		// several don't.
		editor.go_to_location(editorapp.FileLocation{ line: 2, column: 3 })
		send(mut editor, `d`, platform.mod_super, '')
		editor.frame()!
		assert editor.document().selected_text() == 'beta' && editor.selection_occurrence_count() == 0
		send(mut editor, 0, 0, 'Alpha')
		send(mut editor, platform.key_left, platform.mod_shift | platform.mod_alt, '')
		editor.frame()!
		assert editor.document().selected_text() == 'Alpha' && editor.selection_occurrence_count() == 1
		send(mut editor, `d`, platform.mod_super, '')
		editor.frame()!
		assert editor.document().selection_count() == 2 && editor.selection_occurrence_count() == 0
		check_line_and_word_keys()!
		check_line_commands_at_each_selection()!
	}
	println('editor integration: carets above and below, editing at each, and Select All Matches follow Zed')
}

// check_line_and_word_keys follows Zed's macOS line and word keys, at one
// caret and at several: Cmd+Left goes to the indentation and then the
// line's start, Cmd+Right to its end, Cmd+Up and Down to the buffer's
// edges, and Alt and Cmd with Backspace delete a word or to the line start.
fn check_line_and_word_keys() ! {
	$if macos {
		text := '    alpha beta\n    gamma delta\n'
		mut editor := editorui.new_editor(editorapp.new_document(text.clone())!, platform.headless(480, 359)!, 480, 359)!
		editor.go_to_location(editorapp.FileLocation{ line: 1, column: 10 })
		cmd := platform.mod_super
		send(mut editor, platform.key_left, cmd, '')
		assert editor.document().cursor == 4
		send(mut editor, platform.key_left, cmd, '')
		assert editor.document().cursor == 0
		send(mut editor, platform.key_right, cmd | platform.mod_shift, '')
		assert editor.document().selected_text() == '    alpha beta'
		send(mut editor, platform.key_down, cmd, '')
		assert editor.document().cursor == text.len
		send(mut editor, platform.key_up, cmd | platform.mod_shift, '')
		assert editor.document().selected_text() == text
		// At two carets after "alpha" and "gamma".
		editor.go_to_location(editorapp.FileLocation{ line: 1, column: 10 })
		send(mut editor, platform.key_down, cmd | platform.mod_alt, '')
		send(mut editor, platform.key_backspace, platform.mod_alt, '')
		assert editor.document().text() == '     beta\n     delta\n'
		send(mut editor, platform.key_right, platform.mod_alt, '')
		send(mut editor, platform.key_backspace, cmd, '')
		assert editor.document().text() == '\n\n'
		assert editor.document().selection_count() == 2
		send(mut editor, `z`, cmd, '')
		assert editor.document().text() == '     beta\n     delta\n'
	}
	println('editor integration: Cmd and Alt with the arrows and Backspace follow Zed at one caret and at several')
}

// check_line_commands_at_each_selection runs line commands at every caret
// as one undo step: comments and Tab per line, duplicates per caret, and
// Delete Line once for carets on touching rows.
fn check_line_commands_at_each_selection() ! {
	$if macos {
		path := os.join_path(os.temp_dir(), 'zed-v-lines-${os.getpid()}.rs')
		text := 'fn a() {\n    one();\n    two();\n}\n'
		os.write_file(path, text)!
		defer { os.rm(path) or {} }
		mut editor := editorui.new_editor(editorapp.open_document(path.clone())!, platform.headless(480, 359)!, 480, 359)!
		editor.go_to_location(editorapp.FileLocation{ line: 2, column: 5 })
		send(mut editor, platform.key_down, platform.mod_super | platform.mod_alt, '')
		send(mut editor, `/`, platform.mod_super, '')
		assert editor.document().text() == 'fn a() {\n    // one();\n    // two();\n}\n'
		assert editor.document().selection_count() == 2
		send(mut editor, `z`, platform.mod_super, '')
		assert editor.document().text() == text && editor.document().selection_count() == 2
		send(mut editor, platform.key_tab, 0, '')
		assert editor.document().text() == 'fn a() {\n        one();\n        two();\n}\n'
		send(mut editor, `z`, platform.mod_super, '')
		send(mut editor, platform.key_down, platform.mod_alt | platform.mod_shift, '')
		assert editor.document().text() == 'fn a() {\n    one();\n    one();\n    two();\n    two();\n}\n'
		assert editor.document().selection_count() == 2
		send(mut editor, `z`, platform.mod_super, '')
		send(mut editor, `k`, platform.mod_super | platform.mod_shift, '')
		assert editor.document().text() == 'fn a() {\n}\n' && editor.document().selection_count() == 1
	}
	println('editor integration: line commands run at every caret as one undo step')
}

// check_copy_and_trim follows Zed's Copy and Trim: the first line's
// indentation comes off every line unless one is indented less.
fn check_copy_and_trim() ! {
	mut document := editorapp.new_document('fn main() {\n    if a {\n        b()\n\n    }\n  c\n}\n')!
	document.select_range(document.line_start(1), document.line_end(4))
	assert document.copy_and_trim_text() == 'if a {\n    b()\n\n}'
	// A line indented less keeps the selection as it is.
	document.select_range(document.line_start(1), document.line_end(5))
	assert document.copy_and_trim_text() == '    if a {\n        b()\n\n    }\n  c'
	// Starting after the indentation, or on one line, copies plainly.
	document.select_range(document.line_start(1) + 7, document.line_end(2))
	assert document.copy_and_trim_text() == 'a {\n        b()'
	document.select_range(document.line_start(2) + 2, document.line_end(2))
	assert document.copy_and_trim_text() == '      b()'
	// Without a selection, the cursor's line loses its indentation.
	document.select_range(document.line_start(2) + 3, document.line_start(2) + 3)
	assert document.copy_and_trim_text() == 'b()\n'
	check_multi_copy_and_trim()!
	println('editor integration: Copy and Trim removes the first line\'s indentation as Zed does')
}

fn check_multi_copy_and_trim() ! {
	mut document := editorapp.new_document('  first\n    nested\n  middle\n    keep\n  less\n\tlast')!
	selections := [
		editorapp.SelectionState{ anchor: document.line_end(1), cursor: 0, id: 4 },
		editorapp.SelectionState{ anchor: document.line_start(2), cursor: document.line_start(2), id: 1 },
		editorapp.SelectionState{ anchor: document.line_start(3), cursor: document.line_end(4), id: 2 },
		editorapp.SelectionState{ anchor: document.len(), cursor: document.len(), id: 3 },
	]
	document.set_selections(&selections)
	assert document.copy_and_trim_text() == 'first\n  nested\nmiddle\n    keep\n  less\nlast'
	services := platform.HostServices{
		set_title: fn (_ string) {}
		set_clipboard: fn (text string) bool { return text == 'first\n  nested\nmiddle\n    keep\n  less\nlast' }
		clipboard_text: fn () ?string { return none }
	}
	mut editor := editorui.new_editor(document, platform.hosted(480, 359, services)!, 480, 359)!
	revision := editor.document().revision()
	open_command_palette(mut editor, 'Copy and Trim')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.prompt == .none && editor.status == ''
	assert editor.document().selections() == selections && editor.document().revision() == revision
	send(mut editor, platform.key_end, platform.mod_control, '')
	assert editor.document().copy_and_trim_text() == 'last'
}

fn check_keyboard_context_menu_at_wrap_boundary() ! {
	text := 'soft wrap '.repeat(16)
	mut editor := editorui.new_editor(editorapp.new_document(text.clone())!, platform.headless(260, 279)!, 260, 279)!
	send(mut editor, `z`, platform.mod_control | platform.mod_alt, '')
	send(mut editor, platform.key_end, platform.mod_shift, '')
	anchor := editor.document().anchor
	cursor := editor.document().cursor
	assert anchor == 0 && cursor > 0 && cursor < text.len
	send(mut editor, platform.key_f10, platform.mod_control | platform.mod_shift, '')
	editor.frame()!
	assert editor.prompt == .document_menu
	assert editor.document().anchor == anchor && editor.document().cursor == cursor
	send(mut editor, platform.key_escape, 0, '')
	send(mut editor, platform.key_home, 0, '')
	assert editor.prompt == .none && editor.document().cursor == 0
	println('editor integration: keyboard context menu preserves the caret at a soft wrap boundary')
}

fn check_text_drag() ! {
	first := 'café'
	text := '${first}\nmiddle\nlast\n'
	mut editor := editorui.new_editor(editorapp.new_document(text.clone())!, platform.headless(480, 359)!, 480, 359)!
	send(mut editor, platform.key_end, platform.mod_shift, '')
	source_x := pointer_x(mut editor, &first, 3, first.len)!
	line_height := editor.row_height()
	down := platform.Event{ kind: .mouse_down, button: 1, click_count: 1, x: source_x, y: 116 }
	motion := platform.Event{ kind: .mouse_move, x: editor.text_left(), y: 116 + 2 * line_height }
	release := platform.Event{ kind: .mouse_up, button: 1, x: motion.x, y: motion.y }
	editor.frame()!
	before := editor.window.pixel_checksum()!
	editor.handle_event(&down)!
	assert editor.document().selected_text() == first
	editor.handle_event(&motion)!
	editor.frame()!
	assert editor.window.pixel_checksum()! != before
	assert editor.document().text() == text && editor.document().selected_text() == first
	editor.handle_event(&release)!
	assert editor.document().text() == '\nmiddle\n${first}last\n'
	assert editor.document().selected_text() == first
	send(mut editor, `z`, platform.mod_control, '')
	assert editor.document().text() == text && editor.document().selected_text() == first
	send(mut editor, `z`, platform.mod_control | platform.mod_shift, '')
	assert editor.document().text() == '\nmiddle\n${first}last\n'
	send(mut editor, `z`, platform.mod_control, '')

	editor.handle_event(&down)!
	editor.handle_event(&platform.Event{ kind: .mouse_move, x: editor.text_left(), y: 116 })!
	editor.handle_event(&platform.Event{ kind: .mouse_up, button: 1, x: editor.text_left(), y: 116 })!
	assert editor.document().text() == text && editor.document().selected_text() == first
	editor.handle_event(&down)!
	editor.handle_event(&motion)!
	editor.handle_event(&platform.Event{ kind: .mouse_up, button: 1, x: editor.text_left(), y: 48 })!
	assert editor.document().text() == text && editor.document().selected_text() == first
	editor.handle_event(&down)!
	editor.handle_event(&motion)!
	send(mut editor, platform.key_escape, 0, '')
	editor.handle_event(&release)!
	assert editor.document().text() == text && editor.document().selected_text() == first

	editor.handle_event(&down)!
	editor.handle_event(&platform.Event{ kind: .mouse_move, x: down.x + 1, y: down.y })!
	editor.handle_event(&platform.Event{ kind: .mouse_up, button: 1, x: down.x + 1, y: down.y })!
	assert editor.document().text() == text && !editor.document().has_selection()
	send(mut editor, platform.key_end, 0, '')
	send(mut editor, platform.key_right, platform.mod_shift, '')
	assert editor.document().selected_text() == '\n'
	break_x := editor.text_left() + 2 + editor.window.caret_x(&first, editorui.default_editor_font_size, first.len)!
	editor.handle_event(&platform.Event{ kind: .mouse_down, button: 1, click_count: 1, x: break_x, y: 116 })!
	editor.handle_event(&motion)!
	editor.handle_event(&release)!
	assert editor.document().text() == '${first}middle\n\nlast\n' && editor.document().selected_text() == '\n'
	send(mut editor, `z`, platform.mod_control, '')
	editor.go_to_location(editorapp.FileLocation{ line: 1 })
	send(mut editor, platform.key_end, platform.mod_shift, '')
	open_command_palette(mut editor, 'Toggle Read-Only Mode')
	send(mut editor, platform.key_enter, 0, '')
	editor.handle_event(&down)!
	editor.handle_event(&motion)!
	editor.handle_event(&release)!
	assert editor.document().text() == text && editor.document().read_only
	println('editor integration: dragging text previews the drop and handles undo, cancellation, simple clicks, and read-only mode')
}

fn check_text_drag_copy() ! {
	first := 'café'
	text := '${first}\nlast\n'
	mut editor := editorui.new_editor(editorapp.new_document(text.clone())!, platform.headless(480, 359)!, 480, 359)!
	send(mut editor, platform.key_end, platform.mod_shift, '')
	copy_modifier := $if macos { platform.mod_alt } $else { platform.mod_control }
	source_x := pointer_x(mut editor, &first, 1, 2)!
	end_x := editor.text_left() + 3 + editor.window.caret_x(&first, editorui.default_editor_font_size, first.len)!
	second_y := 116 + editor.row_height()
	copy_press := platform.Event{ kind: .mouse_down, button: 1, click_count: 1, x: source_x, y: 116, modifiers: copy_modifier }
	editor.handle_event(&copy_press)!
	editor.handle_event(&platform.Event{ kind: .mouse_move, x: end_x, y: 116, modifiers: copy_modifier })!
	assert editor.document().text() == text && editor.document().selected_text() == first
	editor.handle_event(&platform.Event{ kind: .mouse_up, button: 1, x: end_x, y: 116, modifiers: copy_modifier })!
	assert editor.document().text() == '${first}${first}\nlast\n'
	assert editor.document().anchor == first.len && editor.document().selected_text() == first
	send(mut editor, `z`, platform.mod_control, '')
	assert editor.document().text() == text && editor.document().anchor == 0 && editor.document().selected_text() == first

	editor.handle_event(&platform.Event{ kind: .mouse_down, button: 1, click_count: 1, x: source_x, y: 116 })!
	editor.handle_event(&platform.Event{ kind: .mouse_move, x: editor.text_left(), y: second_y })!
	$if !macos {
		send(mut editor, platform.key_control_right, 0, '')
	}
	editor.handle_event(&platform.Event{ kind: .mouse_up, button: 1, x: editor.text_left(), y: second_y, modifiers: copy_modifier })!
	assert editor.document().text() == '${first}\n${first}last\n' && editor.document().selected_text() == first
	send(mut editor, `z`, platform.mod_control, '')

	editor.handle_event(&copy_press)!
	editor.handle_event(&platform.Event{ kind: .mouse_move, x: editor.text_left(), y: second_y, modifiers: copy_modifier })!
	editor.handle_event(&platform.Event{ kind: .mouse_up, button: 1, x: editor.text_left(), y: second_y })!
	assert editor.document().text() == '\n${first}last\n' && editor.document().selected_text() == first
	println('editor integration: copy-drag supports adjacent drops and reads the modifier at release')
}

fn hold_document_drag(mut editor editorui.Editor, ticks int) ! {
	for _ in 0 .. ticks {
		time.sleep(125 * time.millisecond)
		editor.handle_event(&platform.Event{})!
		editor.frame()!
	}
}

fn check_selection_drag_scroll() ! {
	height := 269
	text := 'scroll row\n'.repeat(40)
	mut editor := editorui.new_editor(editorapp.new_document(text.clone())!, platform.headless(480, height)!, 480, height)!
	editor.frame()!
	editor.handle_event(&platform.Event{ kind: .mouse_down, button: 1, x: editor.text_left(), y: 116 })!
	editor.handle_event(&platform.Event{ kind: .mouse_move, x: editor.text_left(), y: height - 40 })!
	initial_row := editor.document().position(editor.document().cursor).row
	hold_document_drag(mut editor, 3)!
	assert editor.document().position(editor.document().cursor).row == initial_row + 3
	assert editor.document().anchor == 0

	editor.handle_event(&platform.Event{ kind: .mouse_move, x: editor.text_left(), y: 164 })!
	center := editor.document().cursor
	hold_document_drag(mut editor, 1)!
	assert editor.document().cursor == center

	editor.handle_event(&platform.Event{ kind: .mouse_move, x: editor.text_left(), y: 113 })!
	upper_row := editor.document().position(editor.document().cursor).row
	hold_document_drag(mut editor, 2)!
	assert editor.document().position(editor.document().cursor).row == upper_row - 2
	editor.handle_event(&platform.Event{ kind: .mouse_up, button: 1, x: editor.text_left(), y: 113 })!
	editor.frame()!
	last_frame := editor.window.pixel_checksum()!
	hold_document_drag(mut editor, 1)!
	assert editor.window.pixel_checksum()! == last_frame
	assert editor.document().text() == text && editor.document().anchor == 0
	println('editor integration: selection drags scroll both edges while held and stop after leaving the edge or releasing')
}

fn check_wrapped_text_drag_scroll() ! {
	width := 260
	height := 259
	source := 'copy me'
	wrapped := 'part '.repeat(90)
	text := '${source}\n${wrapped}\n'
	mut editor := editorui.new_editor(editorapp.new_document(text.clone())!, platform.headless(width, height)!, width, height)!
	send(mut editor, `z`, platform.mod_control | platform.mod_alt, '')
	send(mut editor, platform.key_end, platform.mod_shift, '')
	editor.frame()!
	starts := editor.window.wrap_starts(&wrapped, editorui.default_editor_font_size, editor.wrap_width())!
	line_height := editor.row_height()
	bottom := height - 40
	edge_row := int((f64(bottom) - 112) / line_height)
	modifier := $if macos { platform.mod_alt } $else { platform.mod_control }
	x := pointer_x(mut editor, &source, 1, 2)!
	editor.handle_event(&platform.Event{ kind: .mouse_down, button: 1, x: x, y: 116, modifiers: modifier })!
	editor.handle_event(&platform.Event{ kind: .mouse_move, x: editor.text_left(), y: bottom, modifiers: modifier })!
	hold_document_drag(mut editor, 3)!
	assert editor.document().text() == text && editor.document().selected_text() == source
	editor.handle_event(&platform.Event{ kind: .mouse_up, button: 1, x: editor.text_left(), y: bottom, modifiers: modifier })!
	insert_at := source.len + 1 + starts[edge_row + 2]
	assert editor.document().anchor == insert_at && editor.document().selected_text() == source
	assert editor.document().text() == text[..insert_at] + source + text[insert_at..]
	send(mut editor, `z`, platform.mod_control, '')
	assert editor.document().text() == text && editor.document().selected_text() == source
	println('editor integration: text dragged past the viewport copies to the scrolled soft-wrap row')
}

fn check_horizontal_selection_drag_scroll() ! {
	width := 260
	line := '0123456789'.repeat(4)
	text := line + '\n'
	mut editor := editorui.new_editor(editorapp.new_document(text.clone())!, platform.headless(width, 259)!, width, 259)!
	editor.frame()!
	y := 112 + editor.row_height() * 0.75
	editor.handle_event(&platform.Event{ kind: .mouse_down, button: 1, x: editor.text_left(), y: y })!
	editor.handle_event(&platform.Event{ kind: .mouse_move, x: editor.text_left() + editor.wrap_width(), y: y })!
	before := editor.document().cursor
	hold_document_drag(mut editor, 2)!
	assert editor.document().cursor > before && editor.document().anchor == 0
	hold_document_drag(mut editor, 6)!
	assert editor.document().cursor == line.len
	end_frame := editor.window.pixel_checksum()!
	hold_document_drag(mut editor, 1)!
	assert editor.window.pixel_checksum()! == end_frame
	editor.handle_event(&platform.Event{ kind: .mouse_move, x: editor.text_left(), y: y })!
	left := editor.document().cursor
	hold_document_drag(mut editor, 2)!
	assert editor.document().cursor < left && editor.document().anchor == 0
	editor.handle_event(&platform.Event{ kind: .mouse_up, button: 1, x: editor.text_left(), y: y })!
	assert editor.document().text() == text

	send(mut editor, platform.key_home, platform.mod_control, '')
	send(mut editor, `z`, platform.mod_control | platform.mod_alt, '')
	editor.frame()!
	editor.handle_event(&platform.Event{ kind: .mouse_down, button: 1, x: editor.text_left(), y: y })!
	editor.handle_event(&platform.Event{ kind: .mouse_move, x: editor.text_left() + editor.wrap_width(), y: y })!
	wrapped_end := editor.document().cursor
	hold_document_drag(mut editor, 2)!
	assert editor.document().cursor == wrapped_end
	editor.handle_event(&platform.Event{ kind: .mouse_up, button: 1, x: editor.text_left() + editor.wrap_width(), y: y })!
	println('editor integration: horizontal drag scrolling selects both ways, stops at the line edge, and respects soft wrap')
}

fn check_horizontal_text_drag_scroll() ! {
	width := 260
	source := 'copy'
	line := source + 'abcdefghijklmnop'.repeat(12)
	mut editor := editorui.new_editor(editorapp.new_document(line.clone())!, platform.headless(width, 259)!, width, 259)!
	for _ in source { send(mut editor, platform.key_right, platform.mod_shift, '') }
	editor.frame()!
	modifier := $if macos { platform.mod_alt } $else { platform.mod_control }
	x := pointer_x(mut editor, &line, 1, 2)!
	y := 112 + editor.row_height() * 0.75
	right := editor.text_left() + editor.wrap_width()
	initial_hit := editor.window.hit_test(&line, editorui.default_editor_font_size, right - editor.text_left())!
	editor.handle_event(&platform.Event{ kind: .mouse_down, button: 1, x: x, y: y, modifiers: modifier })!
	editor.handle_event(&platform.Event{ kind: .mouse_move, x: right, y: y, modifiers: modifier })!
	hold_document_drag(mut editor, 3)!
	assert editor.document().text() == line && editor.document().selected_text() == source
	editor.handle_event(&platform.Event{ kind: .mouse_up, button: 1, x: right, y: y, modifiers: modifier })!
	insert_at := editor.document().anchor
	assert insert_at > initial_hit && editor.document().selected_text() == source
	assert editor.document().text() == line[..insert_at] + source + line[insert_at..]
	send(mut editor, `z`, platform.mod_control, '')
	assert editor.document().text() == line && editor.document().selected_text() == source
	println('editor integration: horizontal drag scrolling copies beyond the original viewport and undoes in one step')
}
