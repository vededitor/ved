// SPDX-License-Identifier: GPL-3.0-or-later
module main

import editorapp
import editorplatform as platform
import editorui
import os

fn check_line_navigation(root &string) ! {
	path := os.join_path(*root, 'navigation.txt')
	original := 'before\né中🙂 field\nlast'
	os.write_file(path, original)!
	mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(480, 320)!, 480, 320)!
	send(mut editor, 0, 0, 'scratch'.to_owned())
	positioned := path + ':2:3'
	open_tab(mut editor, &positioned)
	assert editor.document().position(editor.document().cursor) == editorapp.Position{ row: 1, column: 2 }
	send(mut editor, 0, 0, '!'.to_owned())
	assert editor.document().text() == 'before\né中!🙂 field\nlast'

	send(mut editor, `l`, platform.mod_control, ''.to_owned())
	assert editor.prompt == .go_to_line
	send(mut editor, 0, 0, '2:bad'.to_owned())
	send(mut editor, platform.key_enter, 0, ''.to_owned())
	assert editor.prompt == .go_to_line && editor.status.contains('positive line')
	assert editor.document().position(editor.document().cursor) == editorapp.Position{ row: 1, column: 3 }
	send(mut editor, platform.key_escape, 0, ''.to_owned())
	assert editor.prompt == .none
	assert editor.document().position(editor.document().cursor) == editorapp.Position{ row: 1, column: 3 }

	send(mut editor, `l`, platform.mod_control, ''.to_owned())
	send(mut editor, 0, 0, '4294967295:4294967295'.to_owned())
	send(mut editor, platform.key_enter, 0, ''.to_owned())
	assert editor.prompt == .none
	assert editor.document().cursor == editor.document().len()

	open_tab(mut editor, &positioned)
	assert editor.document().position(editor.document().cursor) == editorapp.Position{ row: 1, column: 2 }
	assert editor.document().is_dirty()
	send(mut editor, platform.key_tab, platform.mod_control | platform.mod_shift, ''.to_owned())
	assert editor.document().text() == 'scratch'
	send(mut editor, platform.key_tab, platform.mod_control, ''.to_owned())
	send(mut editor, `z`, platform.mod_control, ''.to_owned())
	assert editor.document().text() == original
	println('editor integration: positioned open, Unicode columns, canceled jump, clamping, and tab reuse passed')
}
