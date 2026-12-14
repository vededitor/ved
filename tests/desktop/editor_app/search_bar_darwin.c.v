// SPDX-License-Identifier: GPL-3.0-or-later
module main

import modules.application.editorapp
import modules.platform.native.editorplatform as platform
import modules.application.editorui

// Zed's buffer search bar on macOS selects the closest match as the query
// changes; Enter and Shift+Enter move between matches with the bar open,
// and the editor's shortcuts close it, keeping the query.
fn check_search_bar() ! {
	check_search_bar_selections()!
	check_search_field_clicks()!
	check_search_field_drag()!
	check_search_field_drag_scroll()!
	check_search_field_wheel()!
	check_search_field_multi_click()!
	check_search_field_keys()!
	check_search_field_column()!
	check_search_field_pages()!
	check_search_field_boundaries()!
	check_search_field_deletion()!
	mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(760, 359)!, 760, 359)!
	send(mut editor, 0, 0, 'cat dog cat dog cat'.to_owned())
	send(mut editor, platform.key_home, platform.mod_control, ''.to_owned())
	send(mut editor, `f`, platform.mod_control, ''.to_owned())
	send(mut editor, 0, 0, 'cat'.to_owned())
	assert editor.prompt == .find && editor.document().selected_text() == 'cat' && editor.document().anchor == 0
	send(mut editor, platform.key_enter, 0, ''.to_owned())
	assert editor.prompt == .find && editor.document().anchor == 8
	send(mut editor, platform.key_enter, 0, ''.to_owned())
	send(mut editor, platform.key_enter, 0, ''.to_owned())
	assert editor.document().anchor == 0
	send(mut editor, platform.key_enter, platform.mod_shift, ''.to_owned())
	assert editor.prompt == .find && editor.document().anchor == 16
	editor.frame()!
	send(mut editor, platform.key_escape, 0, ''.to_owned())
	assert editor.prompt == .none && editor.document().anchor == 16
	send(mut editor, `g`, find_step_modifier, ''.to_owned())
	assert editor.document().anchor == 0

	send(mut editor, `f`, platform.mod_control, ''.to_owned())
	send(mut editor, `a`, platform.mod_control, ''.to_owned())
	send(mut editor, 0, 0, 'dog'.to_owned())
	assert editor.document().selected_text() == 'dog' && editor.document().anchor == 4
	// Zed's Alt+Cmd+C toggles Match Case with the bar open.
	send(mut editor, `c`, platform.mod_super | platform.mod_alt, ''.to_owned())
	assert editor.prompt == .find
	send(mut editor, `c`, platform.mod_super | platform.mod_alt, ''.to_owned())
	send(mut editor, `g`, find_step_modifier, ''.to_owned())
	assert editor.prompt == .none && editor.document().anchor == 12

	// Replace opens the replace row; clicks and Tab move between the fields.
	send(mut editor, platform.key_home, platform.mod_control, ''.to_owned())
	send(mut editor, `f`, platform.mod_control, ''.to_owned())
	send(mut editor, `a`, platform.mod_control, ''.to_owned())
	send(mut editor, 0, 0, 'cat'.to_owned())
	send(mut editor, `h`, platform.mod_control, ''.to_owned())
	editor.frame()!
	x, y := editor.search_field_center(true)
	query_x, query_y := editor.search_field_center(false)
	editor.handle_event(&platform.Event{ kind: .mouse_down, button: 1, x: query_x, y: query_y })!
	send(mut editor, 0, 0, 's'.to_owned())
	assert editor.document().selected_text() == 'cat'
	editor.handle_event(&platform.Event{ kind: .mouse_down, button: 1, x: x, y: y })!
	send(mut editor, `a`, platform.mod_control, ''.to_owned())
	send(mut editor, 0, 0, 'cow'.to_owned())
	send(mut editor, platform.key_enter, 0, ''.to_owned())
	assert editor.document().text() == 'cat dog cat dog cat'
	send(mut editor, platform.key_tab, platform.mod_shift, ''.to_owned())
	send(mut editor, platform.key_backspace, 0, ''.to_owned())
	send(mut editor, platform.key_tab, 0, ''.to_owned())
	send(mut editor, platform.key_enter, 0, ''.to_owned())
	// Find seeded the query with the word at the caret and selected the
	// first `cat`, so Enter replaced it and selected the next.
	assert editor.document().text() == 'cow dog cat dog cat' && editor.document().anchor == 8
	send(mut editor, platform.key_enter, platform.mod_control, ''.to_owned())
	assert editor.document().text() == 'cow dog cow dog cow'
	send(mut editor, platform.key_escape, 0, ''.to_owned())
	assert editor.prompt == .none
	// Alt+Enter selects every match, the last newest, and leaves the bar.
	send(mut editor, `f`, platform.mod_control, ''.to_owned())
	send(mut editor, `a`, platform.mod_control, ''.to_owned())
	send(mut editor, 0, 0, 'cow'.to_owned())
	send(mut editor, platform.key_enter, platform.mod_alt, ''.to_owned())
	assert editor.prompt == .none && editor.document().selections().len == 3
	assert editor.document().selected_text() == 'cow' && editor.document().anchor == 16
	send(mut editor, 0, 0, 'ox'.to_owned())
	assert editor.document().text() == 'ox dog ox dog ox'
	println('editor integration: the macOS search bar selects and steps through matches, replaces, and shortcuts close it')
}

fn check_search_field_deletion() ! {
	mut editor := editorui.new_editor(editorapp.new_document('cat cat')!, platform.headless(760, 420)!, 760, 420)!
	send(mut editor, `f`, platform.mod_super, '')
	send(mut editor, 0, 0, 'cat café  ')
	send(mut editor, platform.key_backspace, platform.mod_alt, '')
	assert editor.search_text() == 'cat '
	send(mut editor, platform.key_backspace, 0, '')
	assert editor.search_text() == 'cat' && editor.search_match_count() == 2
	send(mut editor, platform.key_home, 0, '')
	send(mut editor, platform.key_right, platform.mod_shift, '')
	send(mut editor, platform.key_delete, platform.mod_super, '')
	assert editor.search_text() == 'at'
	send(mut editor, 0, 0, 'c')
	send(mut editor, `h`, platform.mod_control, '')
	send(mut editor, 0, 0, 'red fox\nblue dog')
	send(mut editor, platform.key_home, 0, '')
	send(mut editor, platform.key_delete, platform.mod_alt, '')
	send(mut editor, platform.key_delete, 0, '')
	send(mut editor, platform.key_backspace, platform.mod_super, '')
	send(mut editor, platform.key_up, 0, '')
	send(mut editor, platform.key_right, platform.mod_alt, '')
	send(mut editor, platform.key_delete, platform.mod_super, '')
	send(mut editor, platform.key_delete, platform.mod_super, '')
	assert editor.document().text() == 'cat cat'
	send(mut editor, platform.key_enter, platform.mod_super, '')
	assert editor.document().text() == 'red\ndog red\ndog'
}

fn check_search_field_boundaries() ! {
	mut editor := editorui.new_editor(editorapp.new_document('πcat')!, platform.headless(760, 520)!, 760, 520)!
	cmd := platform.mod_super
	send(mut editor, `f`, cmd, '')
	send(mut editor, 0, 0, 'πx\ntwo\nthree\nfour\nfive')
	editor.frame()!
	send(mut editor, platform.key_up, cmd, '')
	send(mut editor, platform.key_right, 0, '')
	send(mut editor, platform.key_down, cmd | platform.mod_shift, '')
	editor.frame()!
	send(mut editor, 0, 0, 'cat')
	assert editor.search_text() == 'πcat' && editor.search_match_count() == 1
	send(mut editor, `h`, platform.mod_control, '')
	send(mut editor, 0, 0, 'one\ntwo\nπ')
	send(mut editor, platform.key_home, 0, '')
	send(mut editor, platform.key_up, cmd | platform.mod_shift, '')
	// Reverse the selection around the original anchor.
	send(mut editor, platform.key_down, cmd | platform.mod_shift, '')
	send(mut editor, 0, 0, 'three')
	send(mut editor, platform.key_up, cmd, '')
	send(mut editor, platform.key_down, cmd, '')
	send(mut editor, 0, 0, '!')
	send(mut editor, platform.key_enter, cmd, '')
	assert editor.document().text() == 'one\ntwo\nthree!'
}

fn check_search_field_pages() ! {
	mut editor := editorui.new_editor(editorapp.new_document('hit')!, platform.headless(760, 520)!, 760, 520)!
	send(mut editor, `f`, platform.mod_super, '')
	send(mut editor, 0, 0, 'abcdEF\nx\ntwo\nthree\nfour\nabcd')
	editor.frame()!
	// Page up to the short second row, then recover the column on the first.
	send(mut editor, platform.key_page_up, 0, '')
	editor.frame()!
	send(mut editor, platform.key_page_up, 0, '')
	send(mut editor, 0, 0, '!')
	assert editor.search_text() == 'abcd!EF\nx\ntwo\nthree\nfour\nabcd'
	send(mut editor, platform.key_page_down, platform.mod_shift, '')
	send(mut editor, 0, 0, '-')
	assert editor.search_text() == 'abcd!-\nabcd'
	send(mut editor, `a`, platform.mod_super, '')
	send(mut editor, 0, 0, 'hit')
	send(mut editor, `h`, platform.mod_control, '')
	send(mut editor, 0, 0, 'abcdEF\nx\ntwo\nthree\nfour\nabcd')
	editor.frame()!
	send(mut editor, platform.key_page_up, platform.mod_shift, '')
	send(mut editor, 0, 0, '!')
	send(mut editor, platform.key_enter, platform.mod_super, '')
	assert editor.document().text() == 'abcdEF\nx!'
}

fn check_search_field_column() ! {
	mut editor := editorui.new_editor(editorapp.new_document('hit')!, platform.headless(760, 520)!, 760, 520)!
	send(mut editor, `f`, platform.mod_super, '')
	send(mut editor, 0, 0, 'abcdEF\nx\nabcd')
	send(mut editor, platform.key_up, 0, '')
	editor.frame()!
	send(mut editor, platform.key_up, 0, '')
	send(mut editor, 0, 0, '!')
	assert editor.search_text() == 'abcd!EF\nx\nabcd'
	// A horizontal move starts a new column for the downward selection.
	send(mut editor, platform.key_left, 0, '')
	send(mut editor, platform.key_left, 0, '')
	send(mut editor, platform.key_down, platform.mod_shift, '')
	send(mut editor, platform.key_down, platform.mod_shift, '')
	send(mut editor, 0, 0, '-')
	assert editor.search_text() == 'abc-d'
	send(mut editor, `a`, platform.mod_super, '')
	send(mut editor, 0, 0, 'hit')
	send(mut editor, `h`, platform.mod_control, '')
	send(mut editor, 0, 0, 'abcdEF\n\nabcd')
	send(mut editor, platform.key_up, platform.mod_shift, '')
	send(mut editor, platform.key_up, platform.mod_shift, '')
	send(mut editor, 0, 0, '!')
	send(mut editor, platform.key_enter, platform.mod_super, '')
	assert editor.document().text() == 'abcd!'
}

fn check_search_field_keys() ! {
	mut editor := editorui.new_editor(editorapp.new_document('cat cat')!, platform.headless(760, 420)!, 760, 420)!
	shift := platform.mod_shift
	send(mut editor, `f`, platform.mod_super, '')
	send(mut editor, 0, 0, 'ca👩‍💻')
	send(mut editor, platform.key_left, shift, '')
	send(mut editor, 0, 0, 't')
	assert editor.search_text() == 'cat' && editor.search_match_count() == 2
	// Shrink a backward selection by one character, then collapse to its start.
	send(mut editor, platform.key_home, shift, '')
	send(mut editor, platform.key_right, shift, '')
	send(mut editor, platform.key_left, 0, '')
	send(mut editor, 0, 0, 'o')
	assert editor.search_text() == 'coat'
	send(mut editor, platform.key_right, platform.mod_super, '')
	send(mut editor, platform.key_up, shift, '')
	send(mut editor, 0, 0, 'cat')
	assert editor.search_text() == 'cat'
	send(mut editor, `h`, platform.mod_control, '')
	send(mut editor, 0, 0, 'red fox')
	send(mut editor, platform.key_left, shift | platform.mod_alt, '')
	send(mut editor, 0, 0, 'dog')
	send(mut editor, platform.key_left, shift | platform.mod_super, '')
	send(mut editor, platform.key_left, 0, '')
	send(mut editor, platform.key_right, shift | platform.mod_alt, '')
	send(mut editor, 0, 0, 'blue')
	send(mut editor, platform.key_enter, platform.mod_super, '')
	assert editor.document().text() == 'blue dog blue dog'
}

fn check_search_field_multi_click() ! {
	mut editor := editorui.new_editor(editorapp.new_document('cat fox')!, platform.headless(760, 520)!, 760, 520)!
	send(mut editor, `f`, platform.mod_super, '')
	send(mut editor, 0, 0, 'red café fox')
	editor.frame()!
	_, y := editor.search_field_center(false)
	left := 8 + 12.75
	// The trailing half of é is still part of the word, before the space.
	prefix := 'red café'
	x := left + editor.window.caret_x(&prefix, 14, prefix.len)! - 1
	editor.handle_event(&platform.Event{ kind: .mouse_down, button: 1, click_count: 2, x: x, y: y })!
	editor.handle_event(&platform.Event{ kind: .mouse_up, button: 1, x: x, y: y })!
	send(mut editor, 0, 0, 'cat')
	assert editor.search_text() == 'red cat fox'
	// Drag backwards, keeping both endpoint words whole.
	editor.handle_event(&platform.Event{ kind: .mouse_down, button: 1, click_count: 2, x: left + 42, y: y })!
	editor.handle_event(&platform.Event{ kind: .mouse_move, x: left + 10, y: y })!
	editor.frame()!
	editor.handle_event(&platform.Event{ kind: .mouse_up, button: 1, x: left + 10, y: y })!
	send(mut editor, 0, 0, 'cat')
	assert editor.search_text() == 'cat fox'
	send(mut editor, `h`, platform.mod_control, '')
	send(mut editor, 0, 0, 'one\ntwo\nthree\nfour')
	editor.frame()!
	right, center := editor.search_field_center(true)
	editor.handle_event(&platform.Event{ kind: .mouse_down, button: 1, click_count: 3, x: right, y: center - 9 })!
	editor.handle_event(&platform.Event{ kind: .mouse_up, button: 1, x: right, y: center + 9 })!
	send(mut editor, platform.key_backspace, 0, '')
	send(mut editor, platform.key_enter, platform.mod_super, '')
	assert editor.document().text() == 'one\nfour'
}

fn check_search_field_wheel() ! {
	mut editor := editorui.new_editor(editorapp.new_document('hit')!, platform.headless(760, 520)!, 760, 520)!
	send(mut editor, `f`, platform.mod_super, '')
	send(mut editor, 0, 0, 'a\nb\nc\nd\ne\nf\ng\nh')
	editor.frame()!
	x, center := editor.search_field_center(false)
	for _ in 0 .. 4 {
		editor.handle_event(&platform.Event{ kind: .scroll, x: x, y: center, wheel_y: -0.25 })!
	}
	editor.frame()!
	editor.handle_event(&platform.Event{ kind: .mouse_down, button: 1, x: x, y: center - 27 })!
	editor.handle_event(&platform.Event{ kind: .mouse_up, button: 1, x: x, y: center - 27 })!
	send(mut editor, 0, 0, '!')
	assert editor.search_text() == 'a\nb!\nc\nd\ne\nf\ng\nh'
	// Clicking and editing the top visible row must leave the next row in place.
	editor.frame()!
	editor.handle_event(&platform.Event{ kind: .mouse_down, button: 1, x: x, y: center - 9 })!
	editor.handle_event(&platform.Event{ kind: .mouse_up, button: 1, x: x, y: center - 9 })!
	send(mut editor, 0, 0, '?')
	assert editor.search_text() == 'a\nb!\nc?\nd\ne\nf\ng\nh'
	// Move just above the viewport. Only one new row should be revealed.
	send(mut editor, platform.key_up, 0, '')
	send(mut editor, platform.key_up, 0, '')
	editor.frame()!
	editor.handle_event(&platform.Event{ kind: .mouse_down, button: 1, x: x, y: center - 27 })!
	editor.handle_event(&platform.Event{ kind: .mouse_up, button: 1, x: x, y: center - 27 })!
	send(mut editor, 0, 0, '.')
	assert editor.search_text() == 'a.\nb!\nc?\nd\ne\nf\ng\nh'
	send(mut editor, `a`, platform.mod_super, '')
	send(mut editor, 0, 0, 'hit')
	send(mut editor, `h`, platform.mod_control, '')
	send(mut editor, 0, 0, 'a\nb\nc\nd\ne\nf')
	send(mut editor, platform.key_left, platform.mod_shift, '')
	editor.frame()!
	rx, ry := editor.search_field_center(true)
	editor.handle_event(&platform.Event{ kind: .scroll, x: rx, y: ry, wheel_y: -10 })!
	editor.frame()!
	send(mut editor, 0, 0, '!')
	send(mut editor, platform.key_enter, platform.mod_super, '')
	assert editor.document().text() == 'a\nb\nc\nd\ne\n!'
}

fn check_search_field_drag_scroll() ! {
	for up in [true, false] {
		mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(760, 520)!, 760, 520)!
		send(mut editor, `f`, platform.mod_super, '')
		send(mut editor, 0, 0, 'a\nb\nc\nd\ne\nf\ng\nh')
		if !up { send(mut editor, platform.key_up, platform.mod_super, '') }
		editor.frame()!
		x, center := editor.search_field_center(false)
		start := if up { center + 27 } else { center - 27 }
		edge := if up { center - 44 } else { center + 44 }
		editor.handle_event(&platform.Event{ kind: .mouse_down, button: 1, x: x, y: start })!
		editor.handle_event(&platform.Event{ kind: .mouse_move, x: x, y: edge })!
		hold_document_drag(mut editor, 2)!
		editor.handle_event(&platform.Event{ kind: .mouse_up, button: 1, x: x, y: edge })!
		hold_document_drag(mut editor, 1)!
		send(mut editor, 0, 0, '!')
		expected := if up { 'a\nb\nc!' } else { 'a!\ng\nh' }
		assert editor.search_text() == expected, editor.search_text()
	}
}

fn check_search_field_drag() ! {
	mut editor := editorui.new_editor(editorapp.new_document('πcat πcat')!, platform.headless(760, 520)!, 760, 520)!
	send(mut editor, `f`, platform.mod_super, '')
	send(mut editor, 0, 0, 'πdog')
	editor.frame()!
	right, y := editor.search_field_center(false)
	prefix := 'π'
	left := 8 + 12.75 + editor.window.caret_x(&prefix, 14, prefix.len)!
	editor.handle_event(&platform.Event{ kind: .mouse_down, button: 1, x: right, y: y })!
	editor.handle_event(&platform.Event{ kind: .mouse_move, x: left, y: y })!
	editor.frame()!
	editor.handle_event(&platform.Event{ kind: .mouse_up, button: 1, x: left, y: y })!
	editor.handle_event(&platform.Event{ kind: .mouse_move, x: right, y: y })!
	send(mut editor, 0, 0, 'cat')
	assert editor.search_text() == 'πcat' && editor.search_match_count() == 2
	send(mut editor, `h`, platform.mod_control, '')
	send(mut editor, 0, 0, 'one\ntwo\n三\nfour\nfive')
	editor.frame()!
	x, center := editor.search_field_center(true)
	// Drag from the end of two to the end of four in a scrolled field.
	editor.handle_event(&platform.Event{ kind: .mouse_down, button: 1, x: x, y: center - 27 })!
	editor.frame()!
	editor.handle_event(&platform.Event{ kind: .mouse_move, x: x, y: center - 9 })!
	editor.frame()!
	editor.handle_event(&platform.Event{ kind: .mouse_up, button: 1, x: x, y: center + 9 })!
	send(mut editor, 0, 0, '!')
	send(mut editor, platform.key_enter, platform.mod_super, '')
	assert editor.document().text() == 'one\ntwo!\nfive one\ntwo!\nfive'
}

fn check_search_field_clicks() ! {
	mut editor := editorui.new_editor(editorapp.new_document('πcat πcat')!, platform.headless(760, 420)!, 760, 420)!
	send(mut editor, `f`, platform.mod_super, '')
	send(mut editor, 0, 0, 'πct')
	send(mut editor, `h`, platform.mod_control, '')
	send(mut editor, 0, 0, 'red fox')
	editor.frame()!
	click := fn (mut editor editorui.Editor, replace bool, prefix string, extend bool) ! {
		_, y := editor.search_field_center(replace)
		x := 8 + 12.75 + editor.window.caret_x(&prefix, 14, prefix.len)!
		modifiers := if extend { platform.mod_shift } else { u32(0) }
		editor.handle_event(&platform.Event{ kind: .mouse_down, button: 1, modifiers: modifiers, x: x, y: y })!
		editor.handle_event(&platform.Event{ kind: .mouse_up, button: 1, modifiers: modifiers, x: x, y: y })!
	}
	click(mut editor, false, 'πc', false)!
	send(mut editor, 0, 0, 'a')
	assert editor.search_text() == 'πcat' && editor.search_match_count() == 2
	// Changing fields starts a new anchor, even with Shift held.
	click(mut editor, true, 'red', true)!
	click(mut editor, true, '', true)!
	editor.frame()!
	send(mut editor, 0, 0, 'blue')
	send(mut editor, platform.key_enter, platform.mod_super, '')
	assert editor.document().text() == 'blue fox blue fox'
}

fn check_replace_next_history() ! {
	cmd := platform.mod_super
	for within in [false, true] {
		mut editor := editorui.new_editor(editorapp.new_document('one one alone one')!, platform.headless(760, 359)!, 760, 359)!
		send(mut editor, `d`, cmd, '')
		send(mut editor, `d`, cmd, '')
		before := editor.document().selections()
		send(mut editor, `f`, cmd, '')
		if within { send(mut editor, `l`, cmd | platform.mod_alt, '') }
		send(mut editor, `h`, platform.mod_control, '')
		send(mut editor, 0, 0, 'four')
		send(mut editor, platform.key_enter, 0, '')
		send(mut editor, platform.key_escape, 0, '')
		assert editor.document().text() == 'one four alone one'
		after := editor.document().selections()
		assert after.len == 1 && editor.document().selected_text() == 'one'
		assert editor.document().anchor == if within { 0 } else { 11 }
		send(mut editor, `z`, cmd, '')
		assert editor.document().text() == 'one one alone one'
		assert editor.document().selections() == before
		send(mut editor, `z`, cmd | platform.mod_shift, '')
		assert editor.document().text() == 'one four alone one'
		assert editor.document().selections() == after
		send(mut editor, `z`, cmd, '')
		send(mut editor, `d`, cmd, '')
		assert editor.document().selections().map(it.cursor) == [3, 7, 17]
	}
}

fn check_scoped_replace_wrap() ! {
	cmd := platform.mod_super
	mut editor := editorui.new_editor(editorapp.new_document('one one one one')!, platform.headless(760, 359)!, 760, 359)!
	for _ in 0 .. 3 { send(mut editor, `d`, cmd, '') }
	send(mut editor, `f`, cmd, '')
	send(mut editor, `l`, cmd | platform.mod_alt, '')
	send(mut editor, `h`, platform.mod_control, '')
	send(mut editor, 0, 0, 'someone')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.document().text() == 'one one someone one' && editor.document().anchor == 0
	send(mut editor, platform.key_enter, 0, '')
	assert editor.document().text() == 'someone one someone one' && editor.document().anchor == 8
}

fn check_search_bar_selections() ! {
	check_scoped_replace_wrap()!
	check_replace_next_history()!
	cmd := platform.mod_super
	mut editor := editorui.new_editor(editorapp.new_document('one one alone one')!, platform.headless(760, 359)!, 760, 359)!
	send(mut editor, `d`, cmd, '')
	send(mut editor, `d`, cmd, '')
	pair := editor.document().selections()
	assert pair.map(it.cursor) == [3, 7]
	for key in [u64(`f`), `h`] {
		send(mut editor, key, platform.mod_control, '')
		editor.frame()!
		assert editor.prompt == .find && editor.search_text() == 'one'
		send(mut editor, platform.key_escape, 0, '')
		assert editor.document().selections() == pair
	}
	send(mut editor, `f`, cmd, '')
	send(mut editor, platform.key_enter, platform.mod_alt, '')
	assert editor.document().selections().map(it.cursor) == [3, 7, 13, 17]
	open_command_palette(mut editor, 'Undo Selection')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.document().selections() == pair
	send(mut editor, `d`, cmd, '')
	assert editor.document().selections().map(it.cursor) == [3, 7, 17]

	// Whole-file replacement also edits the unselected substring in "alone".
	before_all := editor.document().selections()
	send(mut editor, `h`, platform.mod_control, '')
	send(mut editor, 0, 0, 'four')
	send(mut editor, platform.key_enter, platform.mod_control, '')
	send(mut editor, platform.key_escape, 0, '')
	assert editor.document().text() == 'four four alfour four'
	after_all := editor.document().selections()
	assert after_all.map(it.anchor) == [0, 5, 17]
	assert after_all.map(it.cursor) == [4, 9, 21]
	send(mut editor, `z`, cmd, '')
	assert editor.document().selections() == before_all
	send(mut editor, `z`, cmd | platform.mod_shift, '')
	assert editor.document().selections() == after_all
	send(mut editor, `z`, cmd, '')

	// Restrict replacement to the three selected words.
	send(mut editor, `f`, cmd, '')
	send(mut editor, `l`, cmd | platform.mod_alt, '')
	editor.frame()!
	assert editor.search_match_count() == 3
	send(mut editor, `h`, platform.mod_control, '')
	before := editor.document().selections()
	revision := editor.document().revision()
	send(mut editor, `a`, platform.mod_control, '')
	send(mut editor, 0, 0, 'one')
	send(mut editor, platform.key_enter, platform.mod_control, '')
	assert editor.document().revision() == revision
	assert editor.document().selections() == before && editor.search_match_count() == 3
	send(mut editor, `a`, platform.mod_control, '')
	send(mut editor, 0, 0, 'four')
	send(mut editor, platform.key_enter, platform.mod_control, '')
	assert editor.document().text() == 'four four alone four'
	send(mut editor, platform.key_escape, 0, '')
	after := editor.document().selections()
	assert after.map(it.cursor) == [4, 9, 20]
	assert after.map(it.anchor) == [0, 5, 16]
	send(mut editor, `z`, cmd, '')
	assert editor.document().text() == 'one one alone one' && editor.document().selections() == before
	send(mut editor, `z`, cmd | platform.mod_shift, '')
	assert editor.document().text() == 'four four alone four' && editor.document().selections() == after
}

// Zed's regex option (Alt+Cmd+X) searches with a regex, reports a pattern
// that doesn't parse under the query, and edits the query with the regex
// grammar's brackets: typing one wraps the selection.
fn check_regex_search_bar() ! {
	mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(760, 359)!, 760, 359)!
	send(mut editor, 0, 0, 'fn main() { let x1 = 42; }'.to_owned())
	send(mut editor, platform.key_home, platform.mod_control, ''.to_owned())
	send(mut editor, platform.key_right, 0, ''.to_owned())
	send(mut editor, platform.key_right, 0, ''.to_owned())
	send(mut editor, platform.key_right, 0, ''.to_owned())
	send(mut editor, platform.key_right, 0, ''.to_owned())
	send(mut editor, `f`, platform.mod_control, ''.to_owned())
	assert editor.prompt == .find && editor.search_text() == 'main', editor.search_text()
	send(mut editor, `x`, platform.mod_super | platform.mod_alt, ''.to_owned())
	send(mut editor, 0, 0, '['.to_owned())
	assert editor.search_text() == '[main]', editor.search_text()
	send(mut editor, 0, 0, 'a-z'.to_owned())
	assert editor.search_text() == '[a-z]'
	send(mut editor, platform.key_end, 0, ''.to_owned())
	send(mut editor, 0, 0, '+\\d'.to_owned())
	assert editor.search_text() == '[a-z]+\\d' && editor.document().selected_text() == 'x1'
	editor.frame()!
	send(mut editor, `a`, platform.mod_control, ''.to_owned())
	send(mut editor, 0, 0, '(a'.to_owned())
	assert editor.search_text() == '(a'
	editor.frame()!
	assert editor.search_error() == 'Parsing error at position 2: Opening parenthesis without closing parenthesis'
	send(mut editor, 0, 0, ')'.to_owned())
	assert editor.search_error() == ''
	send(mut editor, `x`, platform.mod_super | platform.mod_alt, ''.to_owned())
	send(mut editor, `a`, platform.mod_control, ''.to_owned())
	send(mut editor, 0, 0, '('.to_owned())
	assert editor.search_text() == '(' && editor.search_error() == ''
	send(mut editor, platform.key_escape, 0, ''.to_owned())

	for pattern, message in {
		'(a':      'Parsing error at position 2: Opening parenthesis without closing parenthesis'
		'a)':      'Parsing error at position 1: General parsing error: end of string not reached'
		'*a':      'Parsing error at position 0: Target of repeat operator is invalid'
		'a**':     'Parsing error at position 2: Target of repeat operator is invalid'
		'a\\':     'Parsing error at position 1: Backslash without following character'
		'[a-z':    'Parsing error at position 4: Invalid character class'
		'\\q':     'Parsing error at position 0: Invalid escape: \\q'
		'(?z)':    'Parsing error at position 2: Unknown group flag: (?z'
		'\\x4':    'Parsing error at position 2: Invalid hex escape'
		'(?=a)*':  'Parsing error at position 5: Target of repeat operator is invalid'
		'a{2,}':   ''
		'a{':      ''
		'(?i)ab+': ''
		'[]a]\\d': ''
		'(?<n>a)': ''
	} {
		assert editorapp.regex_parse_error(&pattern) == message, pattern
	}
	// Ignoring case, whole words, and nothing for an invalid pattern.
	mut document := editorapp.new_untitled()
	document.insert('Cat cat concat CAT'.to_owned())!
	any_char := 'c.t'
	unclosed := '(cat'
	assert document.matches(&any_char, editorapp.SearchOptions{ regex: true, ignore_case: true }).len == 4
	assert document.matches(&any_char, editorapp.SearchOptions{ regex: true }).len == 2
	assert document.matches(&any_char, editorapp.SearchOptions{ regex: true, ignore_case: true, whole_word: true }).len == 3
	assert document.matches(&unclosed, editorapp.SearchOptions{ regex: true, ignore_case: true }).len == 0
	// Zed expands a regex replacement's groups and escapes for each match.
	for pattern, cases in {
		'(\\w+)=(\\d+)':      ['foo=1, BAR=22', '\$2:\$1', '1:foo, 22:BAR']
		'(?P<key>\\w+)=\\d+': ['foo=1, bar=2', '\${key}\$\$', 'foo\$, bar\$']
		'a(b)':                 ['ab', '[\$0|\$1|\$9|\${1}x|\$1é|\\t]', '[ab|b||bx|bé|\t]']
		'x':                    ['x x', 'y\\ny', 'y\ny y\ny']
	} {
		mut replaced := editorapp.new_untitled()
		replaced.insert(cases[0].clone())!
		replacement := cases[1]
		assert replaced.replace_all(&pattern, &replacement, editorapp.SearchOptions{ regex: true, ignore_case: true })! > 0, pattern
		assert replaced.text() == cases[2], '${pattern}: ${replaced.text()}'
	}
	println('editor integration: regex search matches, reports invalid patterns, and wraps the query selection in brackets')
	check_search_within_selection()!
}

// check_search_within_selection follows Zed's Toggle Search Selection
// (Alt+Cmd+L): the bar searches and replaces only within the selection it
// took, and the next time without a selection within the same ranges.
fn check_search_within_selection() ! {
	mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(760, 359)!, 760, 359)!
	send(mut editor, 0, 0, 'cat\ncat dog cat\ncat'.to_owned())
	send(mut editor, platform.key_home, platform.mod_control, ''.to_owned())
	send(mut editor, platform.key_down, 0, ''.to_owned())
	send(mut editor, platform.key_end, platform.mod_shift, ''.to_owned())
	send(mut editor, `f`, platform.mod_control, ''.to_owned())
	send(mut editor, `l`, platform.mod_super | platform.mod_alt, ''.to_owned())
	send(mut editor, `a`, platform.mod_control, ''.to_owned())
	send(mut editor, 0, 0, 'cat'.to_owned())
	editor.frame()!
	assert editor.search_match_count() == 2, '${editor.document().anchor} ${editor.search_match_count()} ${editor.search_text()}'
	send(mut editor, `h`, platform.mod_control, ''.to_owned())
	send(mut editor, 0, 0, 'x'.to_owned())
	send(mut editor, platform.key_enter, platform.mod_control, ''.to_owned())
	assert editor.document().text() == 'cat\nx dog x\ncat'
	send(mut editor, platform.key_tab, platform.mod_shift, ''.to_owned())
	// The ranges now cover the replacements, without a `cat`; turning the
	// option off searches the whole buffer again.
	assert editor.search_match_count() == 0
	send(mut editor, `l`, platform.mod_super | platform.mod_alt, ''.to_owned())
	assert editor.search_match_count() == 2
	editor.frame()!
	send(mut editor, platform.key_escape, 0, ''.to_owned())
	// With two carets, reopening the scope after undo must include
	// both restored matches and exclude the two surrounding lines.
	send(mut editor, `z`, platform.mod_super, '')
	send(mut editor, platform.key_home, platform.mod_control, '')
	send(mut editor, platform.key_down, platform.mod_super | platform.mod_alt, '')
	send(mut editor, `f`, platform.mod_control, '')
	assert editor.document().selection_count() == 2 && !editor.document().has_selection()
	send(mut editor, `l`, platform.mod_super | platform.mod_alt, '')
	assert editor.search_match_count() == 2
	send(mut editor, platform.key_escape, 0, '')
	println('editor integration: the search bar searches and replaces within the selection, as Zed toggles it')
	check_multiline_search_query()!
	check_multiline_buffer_replacement()!
}

fn check_multiline_buffer_replacement() ! {
	services := platform.HostServices{
		set_title: fn (_ string) {}
		set_clipboard: fn (_ string) bool { return true }
		clipboard_text: fn () ?string { return 'one\r\ntwo\r\n三\r\nfour'.to_owned() }
	}
	original := 'a.b\nπ\naxb\nπ\na.b\nπ'
	mut editor := editorui.new_editor(editorapp.new_document(original.clone())!, platform.hosted(760, 610, services)!, 760, 610)!
	send(mut editor, `f`, platform.mod_super, '')
	send(mut editor, 0, 0, 'a.b\nπ')
	send(mut editor, `h`, platform.mod_control, '')
	editor.frame()!
	_, before := editor.search_field_center(true)
	send(mut editor, `v`, platform.mod_super, '')
	reply := editor.window.poll(0)!
	assert reply.kind == .clipboard
	editor.handle_event(&reply)!
	send(mut editor, platform.key_enter, platform.mod_shift, '')
	send(mut editor, 0, 0, 'five')
	editor.frame()!
	assert editor.document().text() == original
	assert editor.search_query_row_count() == 2 && editor.search_match_count() == 2
	x, center := editor.search_field_center(true)
	assert center - before == 25
	// The fifth line scrolls the first out of view. Click after 三.
	editor.handle_event(&platform.Event{ kind: .mouse_down, button: 1, x: x, y: center - 9 })!
	editor.handle_event(&platform.Event{ kind: .mouse_up, button: 1, x: x, y: center - 9 })!
	send(mut editor, 0, 0, '!')
	send(mut editor, platform.key_up, 0, '')
	send(mut editor, platform.key_home, 0, '')
	send(mut editor, 0, 0, '?')
	send(mut editor, platform.key_enter, platform.mod_super, '')
	block := 'one\n?two\n三!\nfour\nfive'
	assert editor.document().text() == block + '\naxb\nπ\n' + block
	send(mut editor, platform.key_escape, 0, '')
	send(mut editor, `z`, platform.mod_super, '')
	assert editor.document().text() == original
}

// check_multiline_search_query follows Zed's query editor, which takes a
// selection over several lines, grows to 4 rows, starts a line with
// Ctrl+Enter, and moves between rows with Up and Down.
fn check_multiline_search_query() ! {
	mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(760, 359)!, 760, 359)!
	send(mut editor, 0, 0, 'one\ntwo\none\ntwo'.to_owned())
	send(mut editor, platform.key_home, platform.mod_control, ''.to_owned())
	send(mut editor, platform.key_down, platform.mod_shift, ''.to_owned())
	send(mut editor, platform.key_end, platform.mod_shift, ''.to_owned())
	send(mut editor, `f`, platform.mod_control, ''.to_owned())
	editor.frame()!
	assert editor.search_text() == 'one\ntwo' && editor.search_match_count() == 2
	// The input grows a row at a time.
	assert editor.search_query_row_count() == 2
	send(mut editor, platform.key_end, 0, ''.to_owned())
	send(mut editor, platform.key_enter, platform.mod_control, ''.to_owned())
	send(mut editor, 0, 0, 'x'.to_owned())
	editor.frame()!
	assert editor.search_text() == 'one\ntwo\nx' && editor.search_match_count() == 0
	assert editor.search_query_row_count() == 3
	send(mut editor, platform.key_up, 0, ''.to_owned())
	send(mut editor, 0, 0, 'y'.to_owned())
	assert editor.search_text() == 'one\ntywo\nx'
	send(mut editor, platform.key_escape, 0, ''.to_owned())
	check_search_history()!
	check_wrapped_search_history()!
	check_wrapped_search_graphemes()!
	println('editor integration: the search bar query takes several lines and grows as in Zed')
}

fn check_wrapped_search_graphemes() ! {
	mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(760, 420)!, 760, 420)!
	send(mut editor, `f`, platform.mod_super, '')
	for cluster in ['e\u0301', '👩‍💻'] {
		send(mut editor, `a`, platform.mod_super, '')
		send(mut editor, 0, 0, cluster.repeat(80))
		editor.frame()!
		assert editor.search_query_row_count() > 1
		// Remove the first display row and verify the next starts at a full cluster.
		send(mut editor, platform.key_up, platform.mod_super, '')
		send(mut editor, platform.key_down, platform.mod_shift, '')
		send(mut editor, platform.key_delete, 0, '')
		remaining := editor.search_text()
		assert remaining.len > 0 && remaining.len < 80 * cluster.len
		assert remaining == cluster.repeat(remaining.len / cluster.len)
	}
}

fn check_wrapped_search_history() ! {
	mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(760, 420)!, 760, 420)!
	send(mut editor, `f`, platform.mod_super, '')
	send(mut editor, 0, 0, 'previous')
	send(mut editor, `a`, platform.mod_super, '')
	word := 'w'.repeat(120)
	send(mut editor, 0, 0, 'π ' + word)
	editor.frame()!
	assert editor.search_query_row_count() > 1
	// The long word wraps after the space. Down starts at the word.
	send(mut editor, platform.key_up, platform.mod_super, '')
	send(mut editor, platform.key_down, 0, '')
	for _ in 0 .. 3 { send(mut editor, platform.key_right, 0, '') }
	send(mut editor, platform.key_up, 0, '')
	send(mut editor, 0, 0, '!')
	assert editor.search_text() == 'π! ' + word
	// At the start of the field, Up still recalls a prior query.
	send(mut editor, platform.key_up, platform.mod_super, '')
	send(mut editor, platform.key_up, 0, '')
	assert editor.search_text() == 'π ' + word
}

// check_search_history follows Zed's buffer search history: typing a word
// keeps one entry, Up and Down recall the queries around the current one,
// and a query of several lines recalls only from its start or end.
fn check_search_history() ! {
	mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(760, 359)!, 760, 359)!
	send(mut editor, 0, 0, 'cat dog\n'.to_owned())
	send(mut editor, `f`, platform.mod_control, ''.to_owned())
	send(mut editor, 0, 0, 'c'.to_owned())
	send(mut editor, 0, 0, 'at'.to_owned())
	send(mut editor, `a`, platform.mod_control, ''.to_owned())
	send(mut editor, 0, 0, 'd'.to_owned())
	send(mut editor, 0, 0, 'og'.to_owned())
	send(mut editor, platform.key_up, 0, ''.to_owned())
	assert editor.search_text() == 'cat' && editor.document().selected_text() == 'cat'
	send(mut editor, platform.key_up, 0, ''.to_owned())
	assert editor.search_text() == 'cat'
	send(mut editor, platform.key_down, 0, ''.to_owned())
	assert editor.search_text() == 'dog'
	// The history outlives the bar.
	send(mut editor, platform.key_escape, 0, ''.to_owned())
	send(mut editor, `f`, platform.mod_control, ''.to_owned())
	send(mut editor, platform.key_up, 0, ''.to_owned())
	assert editor.search_text() == 'cat'
	// In a query of several lines, Up moves a row until the start.
	send(mut editor, platform.key_end, 0, ''.to_owned())
	send(mut editor, platform.key_enter, platform.mod_control, ''.to_owned())
	send(mut editor, 0, 0, 'd'.to_owned())
	send(mut editor, platform.key_up, 0, ''.to_owned())
	assert editor.search_text() == 'cat\nd'
	// The new query is the newest entry, so Up from its start recalls the
	// one before it.
	send(mut editor, platform.key_home, 0, ''.to_owned())
	send(mut editor, platform.key_up, 0, ''.to_owned())
	assert editor.search_text() == 'dog', editor.search_text()
	send(mut editor, platform.key_escape, 0, ''.to_owned())
	println('editor integration: the search bar keeps a history that Up and Down recall, as in Zed')
}
