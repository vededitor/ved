// SPDX-License-Identifier: GPL-3.0-or-later
module main

import editorapp
import editorplatform as platform
import editorui

// Zed's buffer search bar on macOS selects the closest match as the query
// changes; Enter and Shift+Enter move between matches with the bar open,
// and the editor's shortcuts close it, keeping the query.
fn check_search_bar() ! {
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
	// The seeded query selected the first `dog`, so `cat` matched after it.
	assert editor.document().text() == 'cat dog cow dog cat' && editor.document().anchor == 16
	send(mut editor, platform.key_enter, platform.mod_control, ''.to_owned())
	assert editor.document().text() == 'cow dog cow dog cow'
	send(mut editor, platform.key_escape, 0, ''.to_owned())
	assert editor.prompt == .none
	println('editor integration: the macOS search bar selects and steps through matches, replaces, and shortcuts close it')
}
