// SPDX-License-Identifier: GPL-3.0-or-later
module main

import editorapp
import editorplatform as platform
import editorui

fn check_search_options() ! {
	mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(480, 320)!, 480, 320)!
	text := 'cat scatter cat_cat cat'
	toggle := platform.mod_control | platform.mod_shift
	send(mut editor, 0, 0, text.clone())
	send(mut editor, platform.key_home, platform.mod_control, ''.to_owned())
	send(mut editor, `f`, platform.mod_control, ''.to_owned())
	send(mut editor, 0, 0, 'cat'.to_owned())
	editor.frame()!
	send(mut editor, `w`, toggle, ''.to_owned())
	editor.frame()!
	assert editor.prompt == .find && editor.document().cursor == 0 && !editor.document().has_selection()
	send(mut editor, platform.key_enter, 0, ''.to_owned())
	assert editor.document().selected_text() == 'cat' && editor.document().anchor == 0
	send(mut editor, `g`, platform.mod_control, ''.to_owned())
	assert editor.document().selected_text() == 'cat' && editor.document().anchor == text.len - 3
	send(mut editor, `g`, toggle, ''.to_owned())
	assert editor.document().anchor == 0

	send(mut editor, `n`, platform.mod_control, ''.to_owned())
	send(mut editor, 0, 0, 'scatter'.to_owned())
	send(mut editor, `f`, platform.mod_control, ''.to_owned())
	send(mut editor, 0, 0, 'cat'.to_owned())
	send(mut editor, platform.key_enter, 0, ''.to_owned())
	assert editor.document().selected_text() == 'cat' && editor.document().anchor == 1

	send(mut editor, platform.key_tab, toggle, ''.to_owned())
	send(mut editor, `h`, platform.mod_control, ''.to_owned())
	send(mut editor, platform.key_enter, 0, ''.to_owned())
	send(mut editor, 0, 0, 'dog'.to_owned())
	editor.frame()!
	send(mut editor, platform.key_enter, platform.mod_control, ''.to_owned())
	assert editor.document().text() == 'dog scatter cat_cat dog'
	send(mut editor, platform.key_escape, 0, ''.to_owned())
	send(mut editor, `z`, platform.mod_control, ''.to_owned())
	assert editor.document().text() == text
	println('editor integration: whole-word find, match preview, tab options, and replace passed')
}

fn check_case_insensitive_search() ! {
	mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(480, 320)!, 480, 320)!
	text := 'Straße STRASSE Straßen'
	toggle := platform.mod_control | platform.mod_shift
	send(mut editor, 0, 0, text.clone())
	send(mut editor, platform.key_home, platform.mod_control, ''.to_owned())
	send(mut editor, `f`, platform.mod_control, ''.to_owned())
	send(mut editor, 0, 0, 'strasse'.to_owned())
	editor.frame()!
	send(mut editor, `c`, toggle, ''.to_owned())
	send(mut editor, `w`, toggle, ''.to_owned())
	editor.frame()!
	assert editor.document().cursor == 0 && !editor.document().has_selection()
	send(mut editor, platform.key_enter, 0, ''.to_owned())
	assert editor.document().selected_text() == 'Straße'
	send(mut editor, `g`, platform.mod_control, ''.to_owned())
	assert editor.document().selected_text() == 'STRASSE'
	send(mut editor, `g`, platform.mod_control, ''.to_owned())
	assert editor.document().selected_text() == 'Straße'

	send(mut editor, `h`, platform.mod_control, ''.to_owned())
	send(mut editor, platform.key_enter, 0, ''.to_owned())
	send(mut editor, 0, 0, 'road'.to_owned())
	editor.frame()!
	send(mut editor, platform.key_enter, platform.mod_control, ''.to_owned())
	assert editor.document().text() == 'road road Straßen'
	send(mut editor, platform.key_escape, 0, ''.to_owned())
	send(mut editor, `z`, platform.mod_control, ''.to_owned())
	assert editor.document().text() == text
	println('editor integration: Match Case, Unicode fold ranges, Whole Word, and replace passed')
}
