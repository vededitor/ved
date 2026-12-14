// SPDX-License-Identifier: GPL-3.0-or-later
module main

import modules.application.editorapp
import modules.platform.native.editorplatform as platform
import modules.application.editorui
import os

fn rewrap_words(first int, last int) string {
	mut words := []string{}
	for index in first .. last + 1 { words << 'word${index:02}' }
	return words.join(' ')
}

// check_rewrap follows Zed's Rewrap: a comment refills to 80 columns with
// its indentation and prefix, code outside comments stays, and Markdown
// joins a paragraph's lines and keeps list items apart.
fn check_rewrap(root &string) ! {
	path := os.join_path(*root, 'rewrap.rs')
	long := '    // ' + rewrap_words(1, 30)
	os.write_file(path, 'fn main() {\n${long}\n    let x = 1;\n}\n')!
	mut editor := editorui.new_editor(editorapp.open_document(path.clone())!, platform.headless(480, 359)!, 480, 359)!
	// The caret sits inside word15.
	editor.go_to_location(editorapp.FileLocation{ line: 2, column: 8 + 14 * 7 + 3 })
	open_command_palette(mut editor, 'Rewrap')
	send(mut editor, platform.key_enter, 0, '')
	wrapped := 'fn main() {\n    // ${rewrap_words(1, 10)}\n    // ${rewrap_words(11, 20)}\n    // ${rewrap_words(21, 30)}\n    let x = 1;\n}\n'
	assert editor.document().text() == wrapped
	assert editor.document().position(editor.document().cursor) == editorapp.Position{ row: 2, column: 7 + 4 * 7 + 3 }
	// Rewrapping again changes nothing, and code is no comment to rewrap.
	open_command_palette(mut editor, 'Rewrap')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.document().text() == wrapped
	editor.go_to_location(editorapp.FileLocation{ line: 5, column: 5 })
	open_command_palette(mut editor, 'Rewrap')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.document().text() == wrapped
	// One undo restores the long line.
	send(mut editor, `z`, platform.mod_super, '')
	assert editor.document().text() == 'fn main() {\n${long}\n    let x = 1;\n}\n'

	markdown := os.join_path(*root, 'rewrap.md')
	os.write_file(markdown, 'one\ntwo\nthree\n\n- alpha\n  beta\n- gamma\n')!
	mut prose := editorui.new_editor(editorapp.open_document(markdown.clone())!, platform.headless(480, 359)!, 480, 359)!
	$if macos {
		send(mut prose, `k`, platform.mod_super, '')
		send(mut prose, `q`, 0, '')
	} $else {
		open_command_palette(mut prose, 'Rewrap')
		send(mut prose, platform.key_enter, 0, '')
	}
	assert prose.document().text() == 'one two three\n\n- alpha\n  beta\n- gamma\n'
	prose.go_to_location(editorapp.FileLocation{ line: 3, column: 3 })
	open_command_palette(mut prose, 'Rewrap')
	send(mut prose, platform.key_enter, 0, '')
	assert prose.document().text() == 'one two three\n\n- alpha beta\n- gamma\n'
	// An edit refreshes the breadcrumbs' outline symbols, as Zed's
	// Edited event does, even when the caret keeps its place.
	mut fresh := editorui.new_editor(editorapp.open_document(path.clone())!, platform.headless(480, 359)!, 480, 359)!
	fresh.go_to_location(editorapp.FileLocation{ line: 2, column: 1 })
	fresh.frame()!
	assert !fresh.breadcrumb_symbols_ready()
	cursor := fresh.document().cursor
	open_command_palette(mut fresh, 'Rewrap')
	send(mut fresh, platform.key_enter, 0, '')
	fresh.frame()!
	assert fresh.document().cursor == cursor && fresh.document().text() == wrapped
	assert fresh.breadcrumb_symbols_ready()
	println('editor integration: Rewrap refills comments and Markdown paragraphs as Zed does')
}
