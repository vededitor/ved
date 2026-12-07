// SPDX-License-Identifier: GPL-3.0-or-later
module main

import editorapp
import editorplatform as platform
import editorui

fn check_editor_indentation() ! {
	mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(480, 320)!, 480, 320)!
	send(mut editor, 0, 0, '    first'.to_owned())
	send(mut editor, platform.key_end, 0, ''.to_owned())
	send(mut editor, platform.key_enter, 0, ''.to_owned())
	send(mut editor, 0, 0, 'second'.to_owned())
	assert editor.document().text() == '    first\n    second'

	send(mut editor, `a`, platform.mod_control, ''.to_owned())
	send(mut editor, platform.key_tab, 0, ''.to_owned())
	assert editor.document().text() == '        first\n        second'
	assert editor.document().has_selection()
	send(mut editor, platform.key_tab, platform.mod_shift, ''.to_owned())
	assert editor.document().text() == '    first\n    second'
	send(mut editor, `z`, platform.mod_control, ''.to_owned())
	assert editor.document().text() == '        first\n        second'
	send(mut editor, `z`, platform.mod_control, ''.to_owned())
	assert editor.document().text() == '    first\n    second'
	send(mut editor, platform.key_end, 0, ''.to_owned())
	send(mut editor, platform.key_tab, 0, ''.to_owned())
	assert editor.document().text() == '    first\n    second\t'
	println('editor integration: automatic indentation, Tab, Shift+Tab, and grouped selection undo passed')
}
