// SPDX-License-Identifier: GPL-3.0-or-later
module main

import modules.application.editorapp
import modules.platform.native.editorplatform as platform
import modules.application.editorui

fn check_duplicate_selection_command(toolbar bool) ! {
	shortcut := $if macos { platform.mod_super } $else { platform.mod_control }
	original := 'ab α\nlast'
	mut document := editorapp.new_document(original.clone())!
	before := [
		editorapp.SelectionState{ anchor: 0, cursor: 0, id: 1 },
		editorapp.SelectionState{ anchor: 2, cursor: 2, id: 2 },
		editorapp.SelectionState{ anchor: 5, cursor: 3, id: 4 },
		editorapp.SelectionState{ anchor: 7, cursor: 9, id: 3 },
	]
	document.set_selections(&before)
	mut editor := editorui.new_editor(document, platform.headless(760, 359)!, 760, 359)!
	if toolbar {
		editor.frame()!
		editor.handle_event(&platform.Event{ kind: .mouse_down, button: 1, x: 718, y: 89 })!
		assert editor.prompt == .selections_menu
		send(mut editor, platform.key_end, 0, '')
	} else {
		open_command_palette(mut editor, 'Duplicate Selection')
	}
	send(mut editor, platform.key_enter, 0, '')
	assert editor.document().text() == 'ab αα\nab α\nlasast'
	assert editor.document().selected_text() == 'α' && editor.document().cursor == 5
	after := editor.document().selections()
	assert after.map(it.cursor) == [5, 8, 10, 19]
	send(mut editor, `z`, shortcut, '')
	assert editor.document().text() == original && editor.document().selections() == before
	send(mut editor, `z`, shortcut | platform.mod_shift, '')
	assert editor.document().text() == 'ab αα\nab α\nlasast' && editor.document().selections() == after
}

fn check_duplicate_selections() ! {
	check_duplicate_selection_command(false)!
	$if macos { check_duplicate_selection_command(true)! }
	mut multiline := editorapp.new_document('a\r\nb\r\nlast')!
	ranges := [editorapp.SelectionState{ anchor: 0, cursor: 3, id: 1 },
		editorapp.SelectionState{ anchor: 6, cursor: 6, id: 2 }]
	multiline.set_selections(&ranges)
	multiline.duplicate_selection()!
	assert multiline.text() == 'a\nba\nb\nlast\nlast'
	assert multiline.selections().map(it.cursor) == [6, 14]
	assert multiline.line_ending_label() == 'CRLF'
	assert multiline.undo() && multiline.selections() == ranges
	assert multiline.toggle_read_only()
	revision := multiline.revision()
	mut rejected := false
	multiline.duplicate_selection() or { rejected = true }
	assert rejected && multiline.revision() == revision && multiline.selections() == ranges
	println('editor integration: Duplicate Selection copies ranges and shared caret lines in one edit')
}

fn check_line_edit_keys() ! {
	mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(480, 359)!, 480, 359)!
	send(mut editor, 0, 0, 'first\ncafé\nlast'.to_owned())
	send(mut editor, platform.key_up, 0, ''.to_owned())
	send(mut editor, platform.key_up, platform.mod_alt, ''.to_owned())
	assert editor.document().text() == 'café\nfirst\nlast'
	assert editor.document().position(editor.document().cursor) == editorapp.Position{ row: 0, column: 4 }
	send(mut editor, platform.key_down, platform.mod_alt | platform.mod_shift, ''.to_owned())
	assert editor.document().text() == 'café\ncafé\nfirst\nlast'
	assert editor.document().position(editor.document().cursor) == editorapp.Position{ row: 1, column: 4 }
	send(mut editor, `z`, platform.mod_control, ''.to_owned())
	assert editor.document().text() == 'café\nfirst\nlast'
	send(mut editor, `z`, platform.mod_control, ''.to_owned())
	assert editor.document().text() == 'first\ncafé\nlast'
	send(mut editor, platform.key_home, platform.mod_control, ''.to_owned())
	send(mut editor, `j`, platform.mod_control, ''.to_owned())
	assert editor.document().text() == 'first café\nlast' && editor.document().cursor == 'first'.len
	send(mut editor, `k`, platform.mod_control | platform.mod_shift, ''.to_owned())
	assert editor.document().text() == 'last' && editor.document().cursor == 'last'.len
	send(mut editor, `z`, platform.mod_control, ''.to_owned())
	assert editor.document().text() == 'first café\nlast' && editor.document().cursor == 'first'.len
	send(mut editor, `z`, platform.mod_control, ''.to_owned())
	assert editor.document().text() == 'first\ncafé\nlast'

	send(mut editor, platform.key_home, platform.mod_control, '')
	open_command_palette(mut editor, 'sort lines')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.prompt == .none && editor.document().text() == 'café\nfirst\nlast'
	send(mut editor, `z`, platform.mod_control, '')
	assert editor.document().text() == 'first\ncafé\nlast'
	send(mut editor, platform.key_end, platform.mod_control, '')
	send(mut editor, 0, 0, '\nfirst')
	open_command_palette(mut editor, 'remove duplicate lines')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.prompt == .none && editor.document().text() == 'first\ncafé\nlast'
	assert editor.document().position(editor.document().cursor) == editorapp.Position{ row: 0, column: 5 }
	send(mut editor, `z`, platform.mod_control, '')
	assert editor.document().text() == 'first\ncafé\nlast\nfirst'
	println('editor integration: line editing commands, duplicate removal, caret tracking, and undo passed')
}

fn check_ensure_final_newline() ! {
	original := 'keep \t\ncafé \t\n\n'
	document := editorapp.new_document(original.replace('\n', '\r\n'))!
	mut editor := editorui.new_editor(document, platform.headless(480, 359)!, 480, 359)!
	control := platform.mod_control
	editor.go_to_location(editorapp.FileLocation{ line: 1, column: 5 })
	send(mut editor, platform.key_home, platform.mod_shift, '')
	assert editor.document().selected_text() == 'keep'
	anchor := editor.document().anchor
	open_command_palette(mut editor, 'Ensure Final Newline')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.prompt == .none && editor.document().line_ending_label() == 'CRLF'
	assert editor.document().text() == 'keep \t\ncafé\n' && editor.document().selected_text() == 'keep'
	send(mut editor, `z`, control, '')
	assert editor.document().text() == original && editor.document().anchor == anchor
	assert editor.document().cursor == 0 && editor.document().selected_text() == 'keep'
	println('editor integration: Ensure Final Newline edits the file ending and preserves the active selection')
}

fn check_remove_blank_lines() ! {
	original := 'before\n\nfirst\n\u2003\nlast\n\noutside\n'
	mut editor := editorui.new_editor(editorapp.new_document(original.clone())!, platform.headless(480, 359)!, 480, 359)!
	editor.go_to_location(editorapp.FileLocation{ line: 6, column: 1 })
	for _ in 0 .. 3 { send(mut editor, platform.key_up, platform.mod_shift, '') }
	assert editor.document().selected_text() == 'first\n\u2003\nlast\n'
	anchor := editor.document().anchor
	cursor := editor.document().cursor
	open_command_palette(mut editor, 'Remove Blank Lines')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.prompt == .none && editor.document().text() == 'before\n\nfirst\nlast\n\noutside\n'
	assert editor.document().selected_text() == 'first\nlast\n' && editor.document().cursor == cursor
	send(mut editor, `z`, platform.mod_control, '')
	assert editor.document().text() == original
	assert editor.document().anchor == anchor && editor.document().cursor == cursor
	println('editor integration: Remove Blank Lines respects selection boundaries and restores selection on undo')
}

fn check_join_line_comments() ! {
	original := 'value := 42 // café\n  // tastes good\n'
	mut document := editorapp.new_document(original.clone())!
	document.path = 'join-comments.v'
	mut editor := editorui.new_editor(document, platform.headless(480, 359)!, 480, 359)!
	send(mut editor, `j`, platform.mod_control, '')
	assert editor.document().text() == 'value := 42 // café tastes good\n'
	assert editor.document().cursor == 'value := 42 // café'.len
	send(mut editor, `z`, platform.mod_control, '')
	assert editor.document().text() == original && editor.document().cursor == 0
	open_command_palette(mut editor, 'Join Lines')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.prompt == .none && editor.document().text() == 'value := 42 // café tastes good\n'
	send(mut editor, `z`, platform.mod_control, '')
	send(mut editor, `j`, platform.mod_control | platform.mod_shift, '')
	assert editor.document().text() == 'value := 42 // cafétastes good\n'
	assert editor.document().cursor == 'value := 42 // café'.len
	send(mut editor, `z`, platform.mod_control, '')
	assert editor.document().text() == original && editor.document().cursor == 0
	open_command_palette(mut editor, 'Join Lines Without Spaces')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.prompt == .none && editor.document().text() == 'value := 42 // cafétastes good\n'
	println('editor integration: both join commands merge line comments from the keyboard and Command Palette')
}

fn check_delete_to_line_edges() ! {
	prefix := 'prefix '.repeat(12)
	original := 'first\n${prefix}a\u0301🙂 tail\nlast\n'
	mut editor := editorui.new_editor(editorapp.new_document(original.replace('\n', '\r\n'))!,
		platform.headless(260, 319)!, 260, 319)!
	control := platform.mod_control
	send(mut editor, `z`, control | platform.mod_alt, '')
	assert editor.status == 'Soft wrap on'
	editor.go_to_location(editorapp.FileLocation{ line: 2, column: u32(prefix.len + 2) })
	cursor_inside_grapheme := editor.document().cursor
	assert cursor_inside_grapheme == 'first\n'.len + prefix.len + 1
	open_command_palette(mut editor, 'delete to beginning of line')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.prompt == .none && editor.document().text() == 'first\n🙂 tail\nlast\n'
	assert editor.document().cursor == 'first\n'.len
	assert editor.document().line_ending_label() == 'CRLF'
	revision := editor.document().revision()
	open_command_palette(mut editor, 'delete to beginning of line')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.document().revision() == revision
	send(mut editor, `z`, control, '')
	assert editor.document().text() == original && editor.document().cursor == cursor_inside_grapheme

	editor.go_to_location(editorapp.FileLocation{ line: 2, column: u32(prefix.len + 4) })
	send(mut editor, platform.key_left, platform.mod_shift, '')
	assert editor.document().selected_text() == '🙂'
	anchor := editor.document().anchor
	cursor := editor.document().cursor
	open_command_palette(mut editor, 'delete to end of line')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.prompt == .none && editor.document().text() == 'first\n${prefix}a\u0301\nlast\n'
	assert editor.document().cursor == cursor && !editor.document().has_selection()
	send(mut editor, `z`, control, '')
	assert editor.document().text() == original
	assert editor.document().anchor == anchor && editor.document().cursor == cursor
	println('editor integration: deletion to logical line boundaries, grapheme rounding, and selection undo passed')
}

fn check_transpose_characters() ! {
	original := 'ae\u0301👩‍💻!\nZ\n'
	mut editor := editorui.new_editor(editorapp.new_document(original.replace('\n', '\r\n'))!,
		platform.headless(480, 359)!, 480, 359)!
	control := platform.mod_control
	editor.go_to_location(editorapp.FileLocation{ line: 1, column: 3 })
	assert editor.document().cursor == 'ae'.len
	open_command_palette(mut editor, 'transpose characters')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.prompt == .none && editor.document().text() == 'a👩‍💻e\u0301!\nZ\n'
	assert editor.document().cursor == 'a👩‍💻e\u0301'.len
	assert editor.document().line_ending_label() == 'CRLF'
	send(mut editor, `z`, control, '')
	assert editor.document().text() == original && editor.document().cursor == 'ae'.len
	send(mut editor, `z`, control | platform.mod_shift, '')
	assert editor.document().text() == 'a👩‍💻e\u0301!\nZ\n'
	send(mut editor, `z`, control, '')

	send(mut editor, platform.key_end, 0, '')
	open_command_palette(mut editor, 'transpose characters')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.document().text() == 'ae\u0301!👩‍💻\nZ\n'
	assert editor.document().cursor == editor.document().line_end(0)
	revision := editor.document().revision()
	send(mut editor, platform.key_left, platform.mod_shift, '')
	open_command_palette(mut editor, 'transpose characters')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.document().selected_text() == '👩‍💻' && editor.document().revision() == revision
	editor.go_to_location(editorapp.FileLocation{ line: 2, column: 2 })
	open_command_palette(mut editor, 'transpose characters')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.document().cursor == editor.document().line_end(1)
	assert editor.document().revision() == revision
	println('editor integration: transposition preserves graphemes, line boundaries, selection, and undo')
}

fn check_multi_select_word_and_line() ! {
	text := 'café one\n\nmiddle\nlast!'
	mut document := editorapp.new_document(text.clone())!
	selections := [
		editorapp.SelectionState{ anchor: 1, cursor: 1, id: 1 },
		editorapp.SelectionState{ anchor: 3, cursor: 3, id: 2 },
		editorapp.SelectionState{ anchor: 7, cursor: 7, id: 3 },
		editorapp.SelectionState{ anchor: 22, cursor: 20, id: 4 },
	]
	document.set_selections(&selections)
	mut editor := editorui.new_editor(document, platform.headless(480, 359)!, 480, 359)!
	revision := editor.document().revision()
	open_command_palette(mut editor, 'Select Word')
	send(mut editor, platform.key_enter, 0, '')
	words := editor.document().selections()
	assert words.map(it.anchor) == [0, 6, 22] && words.map(it.cursor) == [5, 9, 18]
	assert words.map(it.id) == [2, 3, 4]

	send(mut editor, `i`, platform.mod_control, '')
	lines := editor.document().selections()
	assert lines.map(it.anchor) == [0, 23] && lines.map(it.cursor) == [10, 18]
	assert lines.map(it.id) == [3, 4]
	open_command_palette(mut editor, 'Select Line')
	send(mut editor, platform.key_enter, 0, '')
	expanded := editor.document().selections()
	assert expanded.map(it.anchor) == [0, 23] && expanded.map(it.cursor) == [11, 11]
	assert editor.document().selected_text() == 'middle\nlast!'
	assert editor.document().revision() == revision && editor.document().text() == text

	for expected in [lines.clone(), words.clone(), selections.clone()] {
		open_command_palette(mut editor, 'Undo Selection')
		send(mut editor, platform.key_enter, 0, '')
		assert editor.document().selections() == expected
	}
	for expected in [words.clone(), lines.clone(), expanded.clone()] {
		open_command_palette(mut editor, 'Redo Selection')
		send(mut editor, platform.key_enter, 0, '')
		assert editor.document().selections() == expected
	}
	assert editor.document().revision() == revision

	// Selection history follows edits without reverting the inserted text.
	mut shifted := editorapp.new_document(text.clone())!
	shifted.set_selections(&selections)
	shifted.select_lines()
	shifted.replace_range(0, 0, 'λ ')!
	assert shifted.undo_selection()
	restored := shifted.selections()
	assert restored.map(it.anchor) == [4, 6, 10, 25] && restored.map(it.cursor) == [4, 6, 10, 23]
	assert restored.map(it.id) == [1, 2, 3, 4]
	assert shifted.text() == 'λ ' + text
	assert shifted.redo_selection() && shifted.cursor == 3 && shifted.selection_count() == 1

	// A caret on a blank line survives when another caret finds a word.
	mut mixed := editorapp.new_document(text.clone())!
	mixed.add_selection(10, 10)
	mut blank := editorui.new_editor(mixed, platform.headless(480, 359)!, 480, 359)!
	open_command_palette(mut blank, 'Select Word')
	send(mut blank, platform.key_enter, 0, '')
	partial := blank.document().selections()
	assert partial.map(it.anchor) == [0, 10] && partial.map(it.cursor) == [5, 10]
	assert blank.document().cursor == 10
	// The newest caret did not move, but the other selection changed.
	open_command_palette(mut blank, 'Undo Selection')
	send(mut blank, platform.key_enter, 0, '')
	assert blank.document().selections().map(it.cursor) == [0, 10]
	open_command_palette(mut blank, 'Select Line')
	send(mut blank, platform.key_enter, 0, '')
	open_command_palette(mut blank, 'Redo Selection')
	send(mut blank, platform.key_enter, 0, '')
	assert blank.status == 'No later selection.'
	println('editor integration: Select Word and Select Line expand multiple selections and merge overlaps')
}

fn check_select_line() ! {
	check_multi_select_word_and_line()!
	mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(260, 319)!, 260, 319)!
	control := platform.mod_control
	line := 'café '.repeat(18)
	text := line + '\n\nlast'
	send(mut editor, 0, 0, text.clone())
	revision := editor.document().revision()
	send(mut editor, `z`, control | platform.mod_alt, '')
	send(mut editor, platform.key_home, control, '')
	send(mut editor, platform.key_down, 0, '')
	assert editor.document().cursor > 0 && editor.document().position(editor.document().cursor).row == 0

	send(mut editor, `i`, control, '')
	assert editor.document().selected_text() == line + '\n'
	send(mut editor, `i`, control, '')
	assert editor.document().selected_text() == line + '\n\n'
	send(mut editor, `i`, control, '')
	assert editor.document().selected_text() == text
	send(mut editor, `i`, control, '')
	assert editor.document().selected_text() == text

	editor.go_to_location(editorapp.FileLocation{ line: 3, column: 3 })
	send(mut editor, platform.key_left, platform.mod_shift, '')
	open_command_palette(mut editor, 'select line')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.prompt == .none && editor.document().selected_text() == 'last'
	assert editor.document().cursor < editor.document().anchor
	send(mut editor, `i`, control, '')
	assert editor.document().selected_text() == '\nlast'
	send(mut editor, `i`, control, '')
	assert editor.document().selected_text() == text && editor.document().cursor == 0
	assert editor.document().text() == text && editor.document().revision() == revision
	send(mut editor, `z`, control, '')
	assert editor.document().text() == ''
	println('editor integration: Select Line expands across wrapped and blank lines in both directions and preserves undo')
}

fn check_cut_at_carets() ! {
	check_caret_cut([0, 0, 9, 9], 'two')!
	check_caret_cut([3, 1, 9, 9], 'o\ntwo')!
	check_caret_cut([0, 0, 2, 2], 'two\nthree')!
	check_caret_cut([5, 5, 9, 9], 'one')!
	check_caret_cut([0, 0, 1, 3], 'two\nthree')!
	check_caret_cut([0, 2, 3, 3], 'two\nthree')!
	// The clipboard below rejects this pair of lines.
	check_caret_cut([0, 0, 5, 5], 'one\ntwo\nthree')!
}

fn check_caret_cut(offsets []int, expected string) ! {
	shortcut := $if macos { platform.mod_super } $else { platform.mod_control }
	services := platform.HostServices{
		set_title: fn (_ string) {}
		set_clipboard: fn (text string) bool {
			return text in ['one\nthree', 'ne\nthree', 'one\none', 'two\nthree', 'one\nne', 'on\none']
		}
		clipboard_text: fn () ?string { return none }
	}
	text := 'one\ntwo\nthree'
	mut document := editorapp.new_document(text.clone())!
	selections := [editorapp.SelectionState{ anchor: offsets[0], cursor: offsets[1], id: 1 },
		editorapp.SelectionState{ anchor: offsets[2], cursor: offsets[3], id: 2 }]
	document.set_selections(&selections)
	mut editor := editorui.new_editor(document, platform.hosted(480, 359, services)!, 480, 359)!
	send(mut editor, `x`, shortcut, '')
	assert editor.document().text() == expected
	if expected == text {
		assert editor.status.len > 0 && editor.document().selections() == selections
		return
	}
	assert editor.status == ''
	send(mut editor, `z`, shortcut, '')
	assert editor.document().text() == text && editor.document().selections() == selections
	send(mut editor, `z`, shortcut | platform.mod_shift, '')
	assert editor.document().text() == expected
}

fn check_copy_preserves_viewport() ! {
	check_cut_at_carets()!
	width := 480
	height := 359
	shortcut := $if macos { platform.mod_super } $else { platform.mod_control }
	services := platform.HostServices{
		set_title: fn (_ string) {}
		set_clipboard: fn (text string) bool {
			return text in ['  alpha beta\n', 'alpha beta\n', 'alpha', 'alpha\nbeta']
		}
		clipboard_text: fn () ?string { return none }
	}
	for count in 0 .. 3 {
		mut document := editorapp.new_document('  alpha beta\n' + 'other line\n'.repeat(60))!
		if count == 1 { document.select_range(7, 2) }
		if count == 2 {
			selections := [editorapp.SelectionState{ anchor: 2, cursor: 7, id: 1 },
				editorapp.SelectionState{ anchor: 8, cursor: 12, id: 2 }]
			document.set_selections(&selections)
		}
		mut editor := editorui.new_editor(document, platform.hosted(width, height, services)!, width, height)!
		editor.frame()!
		editor.handle_event(&platform.Event{ kind: .scroll, x: 200, y: 224, wheel_y: 8 })!
		scrolled := navigation_view_checksum(mut editor, width, height)!
		before := editor.document().selections()
		revision := editor.document().revision()
		send(mut editor, `c`, shortcut, '')
		assert editor.status == ''
		assert navigation_view_checksum(mut editor, width, height)! == scrolled
		if count == 0 {
			open_command_palette(mut editor, 'Copy and Trim')
			send(mut editor, platform.key_enter, 0, '')
			assert editor.prompt == .none && editor.status == ''
			assert navigation_view_checksum(mut editor, width, height)! == scrolled
		}
		assert editor.document().selections() == before && editor.document().revision() == revision
		send(mut editor, `x`, shortcut, '')
		assert editor.document().revision() != revision
		assert navigation_view_checksum(mut editor, width, height)! != scrolled
	}
	println('editor integration: copying preserves manual scrolling and selections while cutting reveals the edit')
}

fn check_multi_special_paste() ! {
	shortcut := $if macos { platform.mod_super } $else { platform.mod_control }
	services := platform.HostServices{
		set_title: fn (_ string) {}
		set_clipboard: fn (_ string) bool { return true }
		clipboard_text: fn () ?string { return '  α\r\n    β' }
	}
	text := '  one!\n    two'
	for command in ['Paste Above Line', 'Paste with Matching Indentation', 'shortcut'] {
		mut document := editorapp.new_document(text.clone())!
		mut selections := [editorapp.SelectionState{ anchor: 5, cursor: 2, id: 1 },
			editorapp.SelectionState{ anchor: 11, cursor: 14, id: 2 }]
		indent := command == 'Paste with Matching Indentation'
		// The shortcut case selects the newline up to the next insertion.
		newline := command == 'shortcut'
		if !indent {
			selections.insert(1, editorapp.SelectionState{ anchor: 6, cursor: if newline { 7 } else { 6 }, id: 3 })
		}
		document.set_selections(&selections)
		mut editor := editorui.new_editor(document, platform.hosted(640, 359, services)!, 640, 359)!
		if command == 'shortcut' {
			send(mut editor, `v`, shortcut | platform.mod_alt, '')
		} else {
			open_command_palette(mut editor, command.clone())
			send(mut editor, platform.key_enter, 0, '')
		}
		assert editor.document().selections() == selections
		editor.run_step()!
		expected := if indent { '  α\n    β!\n    α\n      β' } else { '  α\n    β\n  one!\n  α\n    β\n    two' }
		assert editor.document().text() == expected
		after := editor.document().selections()
		assert after.len == selections.len
		if indent {
			assert after[0].cursor == '  α\n    β'.len && after[1].cursor == expected.len
		} else {
			assert after[0].cursor < after[0].anchor && editor.document().anchor == '  α\n    β\n  one!'.len
			assert editor.document().selected_text() == if newline { '\n' } else { '' }
		}
		send(mut editor, `z`, shortcut, '')
		assert editor.document().text() == text && editor.document().selections() == selections
		send(mut editor, `z`, shortcut | platform.mod_shift, '')
		assert editor.document().text() == expected && editor.document().selections() == after
	}
	println('editor integration: special paste commands handle multiple selections in one undo step')
}

fn check_multi_cursor_paste() ! {
	shortcut := $if macos { platform.mod_super } $else { platform.mod_control }
	services := platform.HostServices{
		set_title: fn (_ string) {}
		set_clipboard: fn (_ string) bool { return true }
		clipboard_text: fn () ?string { return none }
	}
	for clipboard in ['α\r\nβ', 'α\rβ', 'α\nβ', 'α\r\n', 'α\r\nβ\rγ'] {
		mut document := editorapp.new_document('one two')!
		selections := [editorapp.SelectionState{ anchor: 3, cursor: 0, id: 1 },
			editorapp.SelectionState{ anchor: 7, cursor: 7, id: 2 }]
		document.set_selections(&selections)
		mut editor := editorui.new_editor(document, platform.hosted(480, 359, services)!, 480, 359)!
		send(mut editor, `v`, shortcut, '')
		assert editor.window.poll(0)!.kind == .clipboard
		editor.handle_event(&platform.Event{ kind: .clipboard, clipboard_reply: true, text: clipboard.clone() })!
		expected := match clipboard {
			'α\r\n' { 'α two' }
			'α\r\nβ\rγ' { 'α\nβ\nγ twoα\nβ\nγ' }
			else { 'α twoβ' }
		}
		assert editor.document().text() == expected
		assert editor.document().selection_count() == 2 && editor.document().cursor == expected.len
		send(mut editor, `z`, shortcut, '')
		assert editor.document().text() == 'one two' && editor.document().selections() == selections
		send(mut editor, `z`, shortcut | platform.mod_shift, '')
		assert editor.document().text() == expected
	}
	println('editor integration: multi-cursor paste distributes clipboard lines across line endings')
}

fn check_paste_preserves_viewport() ! {
	width := 480
	height := 359
	shortcut := $if macos { platform.mod_super } $else { platform.mod_control }
	services := platform.HostServices{
		set_title: fn (_ string) {}
		set_clipboard: fn (_ string) bool { return true }
		clipboard_text: fn () ?string { return none }
	}
	mut document := editorapp.new_document('first line\n' + 'other line\n'.repeat(60))!
	document.select_range(5, 0)
	mut editor := editorui.new_editor(document, platform.hosted(width, height, services)!, width, height)!
	editor.frame()!
	editor.handle_event(&platform.Event{ kind: .scroll, x: 200, y: 224, wheel_y: 8 })!
	scrolled := navigation_view_checksum(mut editor, width, height)!
	revision := editor.document().revision()
	for command in ['Paste', 'Paste Above Line', 'Paste with Matching Indentation'] {
		open_command_palette(mut editor, command.clone())
		send(mut editor, platform.key_enter, 0, '')
		assert editor.prompt == .none && editor.window.pending_events() == 1
		assert navigation_view_checksum(mut editor, width, height)! == scrolled
		editor.run_step()!
		assert editor.document().revision() == revision && editor.document().selected_text() == 'first'
		assert navigation_view_checksum(mut editor, width, height)! == scrolled
	}

	open_command_palette(mut editor, 'Toggle Line Numbers')
	send(mut editor, `a`, shortcut, '')
	send(mut editor, `v`, shortcut, '')
	editor.run_step()!
	send(mut editor, platform.key_enter, 0, '')
	assert editor.status == 'Line numbers hidden'
	hidden := navigation_view_checksum(mut editor, width, height)!

	// Replace queued replies to simulate an error, a canceled paste, then success.
	send(mut editor, `v`, shortcut, '')
	assert editor.window.poll(0)!.kind == .clipboard
	editor.handle_event(&platform.Event{ kind: .input_error, clipboard_reply: true, text: 'Unavailable' })!
	assert editor.status == 'Unavailable'
	assert navigation_view_checksum(mut editor, width, height)! == hidden
	reply := platform.Event{ kind: .clipboard, clipboard_reply: true, text: 'new' }
	send(mut editor, `v`, shortcut, '')
	assert editor.window.poll(0)!.kind == .clipboard
	send(mut editor, `c`, shortcut, '')
	editor.handle_event(&reply)!
	assert editor.document().revision() == revision
	assert navigation_view_checksum(mut editor, width, height)! == hidden
	send(mut editor, `v`, shortcut, '')
	assert editor.window.poll(0)!.kind == .clipboard
	editor.handle_event(&reply)!
	assert editor.document().text().starts_with('new line')
	assert navigation_view_checksum(mut editor, width, height)! != hidden
	println('editor integration: pending and empty pastes preserve selections and scrolling')
}

fn check_paste_focus_loss() ! {
	shortcut := $if macos { platform.mod_super } $else { platform.mod_control }
	services := platform.HostServices{
		set_title: fn (_ string) {}
		set_clipboard: fn (_ string) bool { return true }
		clipboard_text: fn () ?string { return 'replacement' }
	}
	mut document := editorapp.new_document('original text')!
	document.select_range(8, 0)
	mut editor := editorui.new_editor(document, platform.hosted(480, 359, services)!, 480, 359)!
	blur := platform.Event{ kind: .focus, focused: false }
	focus := platform.Event{ kind: .focus, focused: true }
	send(mut editor, `v`, shortcut, '')
	editor.handle_event(&blur)!
	editor.handle_event(&focus)!
	editor.run_step()!
	assert editor.document().text() == 'original text'
	assert editor.document().selected_text() == 'original'

	// Retrying before the canceled request drains must not accept its error.
	send(mut editor, `v`, shortcut, '')
	assert editor.window.poll(0)!.kind == .clipboard
	editor.handle_event(&blur)!
	editor.handle_event(&focus)!
	send(mut editor, `v`, shortcut, '')
	assert editor.window.pending_events() == 0
	assert editor.status == 'A clipboard request is still pending.'
	editor.handle_event(&platform.Event{ kind: .input_error, clipboard_reply: true, text: 'Expired' })!
	assert editor.status == 'A clipboard request is still pending.'

	// Drain a canceled prompt paste while inactive, then accept a fresh paste.
	open_command_palette(mut editor, 'Toggle Line Numbers')
	send(mut editor, `a`, shortcut, '')
	send(mut editor, `v`, shortcut, '')
	editor.handle_event(&blur)!
	editor.run_step()!
	editor.handle_event(&focus)!
	send(mut editor, platform.key_enter, 0, '')
	assert editor.status == 'Line numbers hidden'
	send(mut editor, `v`, shortcut, '')
	editor.run_step()!
	assert editor.document().text() == 'replacement text'
	println('editor integration: focus loss cancels delayed document and prompt pastes and their errors')
}

fn check_cut_line_without_clipboard() ! {
	mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(480, 359)!, 480, 359)!
	control := platform.mod_control
	text := 'first\nsecond'
	send(mut editor, 0, 0, text.clone())
	send(mut editor, platform.key_home, control, '')
	revision := editor.document().revision()
	send(mut editor, `x`, control, '')
	assert editor.status.contains('OS clipboard')
	assert editor.document().text() == text && editor.document().revision() == revision
	assert editor.document().cursor == 0 && !editor.document().has_selection()

	editor.go_to_location(editorapp.FileLocation{ line: 1, column: 3 })
	send(mut editor, platform.key_left, platform.mod_shift, '')
	open_command_palette(mut editor, 'cut to end of line')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.prompt == .none && editor.status.contains('OS clipboard')
	assert editor.document().text() == text && editor.document().revision() == revision
	assert editor.document().cursor == 1 && editor.document().anchor == 2
	println('editor integration: failed clipboard writes preserve text, caret, and selection')
}
