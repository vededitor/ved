// SPDX-License-Identifier: GPL-3.0-or-later
module main

import editorapp
import editorplatform as platform
import editorui

fn check_line_edit_keys() ! {
	mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(480, 320)!, 480, 320)!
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
	println('editor integration: move, duplicate, join, and delete line shortcuts, caret tracking, and undo passed')
}
