// SPDX-License-Identifier: GPL-3.0-or-later
module main

import modules.application.editorapp
import modules.platform.native.editorplatform as platform
import modules.application.editorui
import os

fn check_file_symbol_picker(root &string) ! {
	path := os.join_path(*root, 'file-symbols.rs')
	text := 'fn alpha() {}\n// fn phantom() {}\n'
	os.write_file(path, text.clone())!
	mut editor := editorui.new_editor(editorapp.open_document(path.clone())!, platform.headless(480, 359)!, 480, 359)!
	control := platform.mod_control
	send(mut editor, platform.key_end, control, '')
	send(mut editor, 0, 0, 'fn live_target() {}\n')
	send(mut editor, platform.key_home, control, '')
	revision := editor.document().revision()
	send(mut editor, `o`, control | platform.mod_shift, '')
	assert editor.prompt == .file_symbol_picker
	send(mut editor, 0, 0, 'phantom')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.prompt == .file_symbol_picker && editor.document().cursor == 0
	editor.frame()!
	send(mut editor, platform.key_escape, 0, '')
	assert editor.prompt == .none && editor.document().cursor == 0

	open_command_palette(mut editor, 'Go to Symbol in File')
	send(mut editor, platform.key_enter, 0, '')
	send(mut editor, 0, 0, 'lvtrgt')
	editor.frame()!
	send(mut editor, platform.key_enter, 0, '')
	assert editor.prompt == .none
	// Zed's outline view moves to the item's start, the name's elsewhere.
	assert editor.document().position(editor.document().cursor) == editorapp.Position{ row: 2, column: $if macos { 0 } $else { 3 } }
	send(mut editor, `[`, control | platform.mod_alt, '')
	assert editor.document().cursor == 0 && editor.document().revision() == revision
	assert os.read_file(path)! == text
	println('editor integration: file symbols search unsaved declarations, skip comments, and record navigation history')
	$if macos { check_zed_outline(root)! }
	check_markdown_fence_outline(root)!
}

// check_zed_outline follows Zed's outline view: an empty query selects the
// deepest item around the cursor, and confirming moves to the item's start.
fn check_zed_outline(root &string) ! {
	path := os.join_path(*root, 'outline-view.rs')
	text := 'const LIMIT: i32 = 1;\nimpl Sample {\n    fn run(&self) {\n        let x = 1;\n    }\n}\n'
	os.write_file(path, text.clone())!
	mut editor := editorui.new_editor(editorapp.open_document(path.clone())!, platform.headless(480, 359)!, 480, 359)!
	editor.go_to_location(editorapp.FileLocation{ line: 4, column: 9 })
	send(mut editor, `o`, platform.mod_super | platform.mod_shift, '')
	assert editor.prompt == .file_symbol_picker
	editor.frame()!
	send(mut editor, platform.key_enter, 0, '')
	assert editor.prompt == .none
	assert editor.document().position(editor.document().cursor) == editorapp.Position{ row: 2, column: 4 }

	send(mut editor, `o`, platform.mod_super | platform.mod_shift, '')
	send(mut editor, 0, 0, 'limit')
	editor.frame()!
	send(mut editor, platform.key_escape, 0, '')
	assert editor.prompt == .none
	assert editor.document().position(editor.document().cursor) == editorapp.Position{ row: 2, column: 4 }
	send(mut editor, `o`, platform.mod_super | platform.mod_shift, '')
	send(mut editor, 0, 0, 'limit')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.document().cursor == 0
	assert editor.document().text() == text
	println('editor integration: the outline view selects the item around the cursor and moves to item starts')
}

// check_markdown_fence_outline follows Zed's outline of a Markdown file,
// which includes the items of its Rust and JSON fences under their heading.
fn check_markdown_fence_outline(root &string) ! {
	path := os.join_path(*root, 'fence-outline.md')
	os.write_file(path, '# Notes\n\n## Code\n\n```rust\nfn main() {}\n```\n\n~~~json\n{"a": 1}\n~~~\n')!
	document := editorapp.open_document(path.clone())!
	mut highlights := editorapp.SyntaxHighlights{}
	entries := highlights.outline_entries(&document)
	assert entries.map('${it.depth}:${it.symbol.text}') == ['0:# Notes', '1:## Code', '2:fn main', '2:a']
	println('editor integration: Markdown outlines include their Rust and JSON fences')
}

fn check_symbol_under_caret(root &string) ! {
	path := os.join_path(*root, 'symbol-under-caret.rs')
	text := 'fn café() {}\n// café\nstruct Alpha;\nstruct Beta;\nimpl Alpha { fn write(&self) {} }\nimpl Beta { fn write(&self) {} }\nfn call() {\n    café();\n    item.write();\n    let text = "café";\n    r#yield();\n}\nfn r#yield() {}\n'
	os.write_file(path, text.clone())!
	mut editor := editorui.new_editor(editorapp.open_document(path.clone())!, platform.headless(480, 359)!, 480, 359)!
	command := 'Go to Symbol Under Caret'
	revision := editor.document().revision()
	editor.go_to_location(editorapp.FileLocation{ line: 8, column: 7 })
	origin := editor.document().cursor
	open_command_palette(mut editor, command)
	send(mut editor, platform.key_enter, 0, '')
	assert editor.document().cursor == 'fn '.len && editor.prompt == .none
	send(mut editor, `[`, platform.mod_control | platform.mod_alt, '')
	assert editor.document().cursor == origin

	for location in [editorapp.FileLocation{ line: 2, column: 5 }, editorapp.FileLocation{ line: 10, column: 18 }] {
		editor.go_to_location(location)
		before := editor.document().cursor
		open_command_palette(mut editor, command)
		send(mut editor, platform.key_enter, 0, '')
		assert editor.status == 'No matching declaration in this file.' && editor.document().cursor == before
	}

	editor.go_to_location(editorapp.FileLocation{ line: 9, column: 12 })
	open_command_palette(mut editor, command)
	send(mut editor, platform.key_enter, 0, '')
	assert editor.prompt == .file_symbol_picker
	send(mut editor, 0, 0, 'café')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.prompt == .file_symbol_picker
	send(mut editor, `a`, platform.mod_control, '')
	send(mut editor, 0, 0, 'write')
	send(mut editor, platform.key_down, 0, '')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.prompt == .none
	assert editor.document().position(editor.document().cursor) == editorapp.Position{ row: 5, column: 15 }

	editor.go_to_location(editorapp.FileLocation{ line: 11, column: 6 })
	open_command_palette(mut editor, command)
	send(mut editor, platform.key_enter, 0, '')
	assert editor.document().position(editor.document().cursor) == editorapp.Position{ row: 12, column: 3 }
	assert editor.document().text() == text && editor.document().revision() == revision
	println('editor integration: symbol lookup jumps from code, ignores comments and strings, and lists ambiguous declarations')
}

fn check_adjacent_file_symbols(root &string) ! {
	path := os.join_path(*root, 'adjacent-symbols.v')
	text := 'fn first() {}\n// fn phantom() {}\nfn café() {}\n'
	os.write_file(path, text.clone())!
	mut editor := editorui.new_editor(editorapp.open_document(path.clone())!, platform.headless(480, 359)!, 480, 359)!
	revision := editor.document().revision()
	open_command_palette(mut editor, 'Go to Previous Symbol')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.document().cursor == 0 && editor.status == 'No earlier symbol in this file.'
	for expected in [editorapp.Position{ row: 0, column: 3 }, editorapp.Position{ row: 2, column: 3 }] {
		open_command_palette(mut editor, 'Go to Next Symbol')
		send(mut editor, platform.key_enter, 0, '')
		assert editor.document().position(editor.document().cursor) == expected
	}
	last := editor.document().cursor
	open_command_palette(mut editor, 'Go to Next Symbol')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.document().cursor == last && editor.status == 'No later symbol in this file.'
	open_command_palette(mut editor, 'Go to Previous Symbol')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.document().position(editor.document().cursor) == editorapp.Position{ row: 0, column: 3 }
	send(mut editor, `[`, platform.mod_control | platform.mod_alt, '')
	assert editor.document().cursor == last && editor.document().revision() == revision
	assert editor.document().text() == text
	println('editor integration: next and previous symbols skip comments, stop at file boundaries, and record navigation history')
}

fn check_change_navigation() ! {
	mut editor := editorui.new_editor(editorapp.new_document('first\nsecond\nthird\n')!, platform.headless(480, 359)!, 480, 359)!
	send(mut editor, 0, 0, 'α ')
	editor.go_to_location(editorapp.FileLocation{ line: 3 })
	last := editor.document().cursor
	send(mut editor, 0, 0, '🐾 ')
	editor.go_to_location(editorapp.FileLocation{ line: 2 })
	revision := editor.document().revision()
	for offset in [last, 0] {
		open_command_palette(mut editor, 'Go to Previous Change')
		send(mut editor, platform.key_enter, 0, '')
		assert editor.document().cursor == offset
	}
	open_command_palette(mut editor, 'Go to Previous Change')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.status == 'No earlier edit location in this file.' && editor.document().cursor == 0
	open_command_palette(mut editor, 'Go to Next Change')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.document().cursor == last && editor.document().revision() == revision
	assert editor.document().text() == 'α first\nsecond\n🐾 third\n'
	send(mut editor, `[`, platform.mod_control | platform.mod_alt, '')
	assert editor.document().cursor == 0
	println('editor integration: change navigation visits edits by time, respects boundaries, and records navigation history')
}

fn check_open_selected_file(root &string) ! {
	project := os.join_path(*root, 'selected-reference-project')
	folder := os.join_path(project, 'notes')
	os.mkdir_all(folder)!
	source := os.join_path(folder, 'source.md')
	target := os.join_path(folder, 'guide notes.txt')
	root_file := os.join_path(project, 'root-only.txt')
	text := '"guide notes.txt:2:3"\nroot-only.txt:2\nmissing.txt\n'
	os.write_file(source, text.clone())!
	os.write_file(target, 'heading\né中 field\n')!
	os.write_file(root_file, 'first\nsecond\n')!
	mut editor := editorui.new_editor(editorapp.open_document(source.clone())!, platform.headless(480, 359)!, 480, 359)!
	editor.open_path(project.clone())!
	editor.open_path(source.clone())!
	command := 'Open Selected File'
	send(mut editor, platform.key_end, platform.mod_shift, '')
	origin := editor.document().cursor
	open_command_palette(mut editor, command)
	send(mut editor, platform.key_enter, 0, '')
	assert editor.document().path == os.real_path(target)
	assert editor.document().position(editor.document().cursor) == editorapp.Position{ row: 1, column: 2 }
	send(mut editor, 0, 0, '!')
	send(mut editor, `[`, platform.mod_control | platform.mod_alt, '')
	assert editor.document().path == os.real_path(source) && editor.document().cursor == origin
	assert editor.document().selected_text() == '"guide notes.txt:2:3"'
	open_command_palette(mut editor, command)
	send(mut editor, platform.key_enter, 0, '')
	assert editor.document().path == os.real_path(target)
	assert editor.document().text() == 'heading\né中! field\n' && editor.document().is_dirty()
	assert editor.document().position(editor.document().cursor) == editorapp.Position{ row: 1, column: 2 }

	send(mut editor, `[`, platform.mod_control | platform.mod_alt, '')
	editor.go_to_location(editorapp.FileLocation{ line: 2 })
	send(mut editor, platform.key_end, platform.mod_shift, '')
	open_command_palette(mut editor, command)
	send(mut editor, platform.key_enter, 0, '')
	assert editor.document().path == os.real_path(root_file) && editor.document().cursor == 'first\n'.len

	send(mut editor, `[`, platform.mod_control | platform.mod_alt, '')
	editor.go_to_location(editorapp.FileLocation{ line: 3 })
	send(mut editor, platform.key_end, platform.mod_shift, '')
	open_command_palette(mut editor, command)
	send(mut editor, platform.key_enter, 0, '')
	assert editor.status == 'No existing file matches the selected path.'
	assert editor.document().path == os.real_path(source) && editor.document().selected_text() == 'missing.txt'
	assert editor.document().text() == text && !os.exists(os.join_path(folder, 'missing.txt'))
	println('editor integration: opening selected paths resolves positioned references, reuses dirty tabs, and handles missing files')

	for action in ['Open Selected File', 'Open File at Caret'] {
		mut doc := editorapp.open_document(source.clone())!
		refs := [
			editorapp.SelectionState{ anchor: doc.line_end(1), cursor: doc.line_start(1), id: 1 },
			editorapp.SelectionState{ anchor: doc.line_end(0), cursor: 0, id: 2 },
		]
		doc.set_selections(&refs)
		mut batch := editorui.new_editor(doc, platform.headless(480, 359)!, 480, 359)!
		batch.open_path(project.clone())!
		batch.open_path(source.clone())!
		before := batch.document().selections()
		open_command_palette(mut batch, action.clone())
		send(mut batch, platform.key_enter, 0, '')
		assert batch.document().path == os.real_path(root_file) && batch.document().cursor == 'first\n'.len, batch.status
		send(mut batch, `[`, platform.mod_control | platform.mod_alt, '')
		assert batch.document().path == os.real_path(target)
		assert batch.document().position(batch.document().cursor) == editorapp.Position{ row: 1, column: 2 }
		send(mut batch, `[`, platform.mod_control | platform.mod_alt, '')
		assert batch.document().path == os.real_path(source)
		assert batch.document().selections() == before && batch.document().cursor == 0
		send(mut batch, `]`, platform.mod_control | platform.mod_alt, '')
		assert batch.document().path == os.real_path(target)
		previous_tab(mut batch)
		assert batch.document().path == os.real_path(source)
		send(mut batch, `w`, platform.mod_control, '')
		send(mut batch, `[`, platform.mod_control | platform.mod_alt, '')
		assert batch.document().path == os.real_path(source)
		assert batch.document().selections() == before && batch.document().cursor == 0

		open_command_palette(mut batch, 'Save Location')
		send(mut batch, platform.key_enter, 0, '')
		batch.go_to_location(editorapp.FileLocation{ line: 1 })
		send(mut batch, 0, 0, 'new ')
		send(mut batch, `[`, platform.mod_control | platform.mod_alt, '')
		shifted := batch.document().selections()
		assert shifted.len == before.len
		for i, selection in shifted {
			assert selection.anchor == before[i].anchor + 4 && selection.cursor == before[i].cursor + 4
		}
		send(mut batch, `]`, platform.mod_control | platform.mod_alt, '')
		assert batch.document().selection_count() == 1 && batch.document().cursor == 4
		send(mut batch, `[`, platform.mod_control | platform.mod_alt, '')
		assert batch.document().selections() == shifted

		mut invalid := editorapp.open_document(source.clone())!
		bad_refs := [
			refs[1],
			editorapp.SelectionState{ anchor: invalid.line_end(2), cursor: invalid.line_start(2), id: 3 },
		]
		invalid.set_selections(&bad_refs)
		mut failed := editorui.new_editor(invalid, platform.headless(480, 359)!, 480, 359)!
		open_command_palette(mut failed, action.clone())
		send(mut failed, platform.key_enter, 0, '')
		assert failed.status.contains('2:') && failed.document().path == os.real_path(source), failed.status
		assert failed.document().selections() == bad_refs
	}
	println('editor integration: multiple references resolve before opening and Go Back retraces them in order')
}

fn check_local_file_urls(root &string) ! {
	source := os.join_path(*root, 'url-source.txt')
	target := os.join_path(*root, 'url target.txt')
	url := 'file://localhost${*root}/url%20target.txt'
	range_url := '${url}#L2-L3'
	os.write_file(source, '"${url}#L3"\nSee [notes](${range_url}).\n')!
	os.write_file(target, 'heading\nsecond\nthird\nlast\n')!
	mut editor := editorui.new_editor(editorapp.open_document(source.clone())!, platform.headless(480, 359)!, 480, 359)!
	send(mut editor, platform.key_end, platform.mod_shift, '')
	open_command_palette(mut editor, 'Open Selected File')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.document().path == os.real_path(target) && editor.document().position(editor.document().cursor).row == 2
	assert !editor.document().has_selection()
	send(mut editor, `[`, platform.mod_control | platform.mod_alt, '')
	assert editor.document().path == os.real_path(source)
	editor.go_to_location(editorapp.FileLocation{ line: 2, column: 22 })
	open_command_palette(mut editor, 'Open File at Caret')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.document().path == os.real_path(target) && editor.document().selected_text() == 'second\nthird\n'
	send(mut editor, `[`, platform.mod_control | platform.mod_alt, '')
	assert editor.document().path == os.real_path(source)
	open_tab(mut editor, &range_url)
	assert editor.document().path == os.real_path(target) && editor.document().selected_text() == 'second\nthird\n'
	println('editor integration: local file URL line fragments work in Open File, Open Selected File, and Open File at Caret')
}

fn check_open_file_at_caret(root &string) ! {
	source := os.join_path(*root, 'caret-path-source.md')
	target := os.join_path(*root, 'caret-path-target.txt')
	text := 'See [the log](caret-path-target.txt:2-3)\nmissing.txt\n'
	os.write_file(source, text.clone())!
	os.write_file(target, 'heading\nsecond\nthird\nlast\n')!
	mut editor := editorui.new_editor(editorapp.open_document(source.clone())!, platform.headless(480, 359)!, 480, 359)!
	editor.go_to_location(editorapp.FileLocation{ line: 1, column: 20 })
	origin := editor.document().cursor
	assert !editor.document().has_selection()
	open_command_palette(mut editor, 'Open File at Caret')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.document().path == os.real_path(target) && editor.document().selected_text() == 'second\nthird\n'
	send(mut editor, `[`, platform.mod_control | platform.mod_alt, '')
	assert editor.document().path == os.real_path(source) && editor.document().cursor == origin

	editor.go_to_location(editorapp.FileLocation{ line: 2, column: 5 })
	open_command_palette(mut editor, 'Open File at Caret')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.status == 'No existing file path at the caret.'
	assert editor.document().text() == text && editor.document().path == os.real_path(source)
	assert editor.document().position(editor.document().cursor) == editorapp.Position{ row: 1, column: 4 }
	println('editor integration: opening a path at the caret follows Markdown references, supports Go Back, and handles missing files')
}

fn check_open_file_line_range(root &string) ! {
	source := os.join_path(*root, 'line-range-source.txt')
	target := os.join_path(*root, 'line-range-target.txt')
	reference := 'line-range-target.txt:2-3'
	os.write_file(source, reference.clone())!
	os.write_file(target, 'first\r\ncafé\r\n中🙂\r\nlast')!
	mut editor := editorui.new_editor(editorapp.open_document(source.clone())!, platform.headless(480, 359)!, 480, 359)!
	send(mut editor, `a`, platform.mod_control, '')
	open_command_palette(mut editor, 'Open Selected File')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.document().path == os.real_path(target)
	assert editor.document().selected_text() == 'café\n中🙂\n'
	assert editor.document().position(editor.document().cursor) == editorapp.Position{ row: 1, column: 0 }
	assert editor.document().line_ending_label() == 'CRLF' && !editor.document().is_dirty()
	assert editor.document().file_location_label(&target) == target + ':2-3'
	send(mut editor, `[`, platform.mod_control | platform.mod_alt, '')
	assert editor.document().path == os.real_path(source) && editor.document().cursor == reference.len

	through_end := target + ':3-99'
	open_tab(mut editor, &through_end)
	assert editor.document().path == os.real_path(target)
	assert editor.document().selected_text() == '中🙂\nlast' && editor.document().anchor == editor.document().len()
	assert editor.document().position(editor.document().cursor) == editorapp.Position{ row: 2, column: 0 }
	println('editor integration: opening copied line ranges selects whole Unicode lines and clamps at EOF')
}

fn check_line_navigation(root &string) ! {
	path := os.join_path(*root, 'navigation.txt')
	original := 'before\né中🙂 field\nlast'
	os.write_file(path, original)!
	mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(480, 359)!, 480, 359)!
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
	previous_tab(mut editor)
	assert editor.document().text() == 'scratch'
	next_tab(mut editor)
	send(mut editor, `z`, platform.mod_control, ''.to_owned())
	assert editor.document().text() == original
	println('editor integration: positioned open, Unicode columns, canceled jump, clamping, and tab reuse passed')
	check_go_to_line_preview()!
}

fn check_go_to_line_multiple_carets() ! {
	check_multiple_line_previews()!
	check_multiple_line_viewport()!
	mut doc := editorapp.new_document('alpha\n文🙂end\nthird\nx')!
	original := [
		editorapp.SelectionState{ id: 1, anchor: 0, cursor: 2 },
		editorapp.SelectionState{ id: 2, anchor: doc.line_end(2), cursor: doc.line_start(2) },
	]
	doc.set_selections(&original)
	mut editor := editorui.new_editor(doc, platform.headless(480, 359)!, 480, 359)!
	history := platform.mod_control | platform.mod_alt
	send(mut editor, `l`, platform.mod_control, '')
	send(mut editor, 0, 0, '+2:3')
	editor.frame()!
	send(mut editor, platform.key_escape, 0, '')
	assert editor.document().selections() == original
	send(mut editor, `l`, platform.mod_control, '')
	send(mut editor, 0, 0, '+2:3')
	send(mut editor, platform.key_enter, 0, '')
	moved := editor.document().selections()
	assert moved.len == 2 && moved[0].cursor == editor.document().offset_at(2, 2)
	assert moved[0].anchor == moved[0].cursor && moved[1].cursor == editor.document().len()
	send(mut editor, `[`, history, '')
	assert editor.document().selections() == original
	send(mut editor, `l`, platform.mod_control, '')
	send(mut editor, 0, 0, '+1:3')
	send(mut editor, platform.key_enter, platform.mod_shift, '')
	extended := editor.document().selections()
	assert extended.len == 2 && extended[0].anchor == 0 && extended[0].cursor == 'alpha\n文🙂'.len
	assert extended[1].anchor == original[1].anchor && extended[1].cursor == editor.document().len()
	send(mut editor, `l`, platform.mod_control, '')
	send(mut editor, 0, 0, ':2')
	send(mut editor, platform.key_enter, 0, '')
	columns := editor.document().selections()
	assert columns.len == 2 && columns[0].cursor == 'alpha\n文'.len && columns[1].cursor == editor.document().len()
	send(mut editor, `l`, platform.mod_control, '')
	send(mut editor, 0, 0, '1:2')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.document().selection_count() == 1 && editor.document().cursor == 1
	send(mut editor, `[`, history, '')
	assert editor.document().selections() == columns
	println('editor integration: Go to Line moves and extends each caret and restores all selections on Back')
}

fn check_multiple_line_viewport() ! {
	width := 480
	height := 459
	probe := editorui.new_editor(editorapp.new_untitled(), platform.headless(width, height)!, width, height)!
	rows := probe.visible_row_count()
	first := 24
	for scenario in 0 .. 3 {
		mut doc := editorapp.new_document('line contents\n'.repeat(80))!
		upper := doc.line_start(first)
		lower := doc.line_start(first + rows - 1 + if scenario == 2 { 1 } else { 0 })
		carets := [
			editorapp.SelectionState{ id: if scenario == 1 { 1 } else { 2 }, anchor: upper, cursor: upper },
			editorapp.SelectionState{ id: if scenario == 1 { 2 } else { 1 }, anchor: lower, cursor: lower },
		]
		doc.set_selections(&carets)
		mut editor := editorui.new_editor(doc, platform.headless(width, height)!, width, height)!
		send(mut editor, `l`, platform.mod_control, '')
		send(mut editor, 0, 0, '+1:2')
		editor.frame()!
		assert editor.document().selections() == carets
		send(mut editor, platform.key_enter, 0, '')
		editor.frame()!
		assert editor.document().selection_count() == 2
		// Exactly one page fits with either caret active. One extra row
		// restores the usual centered view around the newest caret.
		expected := if scenario == 2 { first + 1 - rows / 2 } else { first + 1 }
		editor.handle_event(&platform.Event{ kind: .mouse_down, x: editor.text_left() + 1, y: 118, button: 1 })!
		assert editor.document().cursor == editor.document().line_start(expected), 'scenario ${scenario}'
	}
	println('editor integration: Go to Line keeps fitting caret destinations visible and centers oversized jumps')
}

fn check_multiple_line_previews() ! {
	check_line_destination_count()!
	mut doc := editorapp.new_document('start\n' + '文🙂end\n'.repeat(13))!
	selections := [
		editorapp.SelectionState{ id: 2, anchor: 1, cursor: 0 },
		editorapp.SelectionState{ id: 1, anchor: doc.line_end(10), cursor: doc.line_start(10) },
	]
	doc.set_selections(&selections)
	mut editor := editorui.new_editor(doc, platform.headless(480, 459)!, 480, 459)!
	// The primary destination stays the same. Mask the prompt so only the
	// extra destination in the document distinguishes the two previews.
	top := platform.Rect{ x: 0, y: 0, width: 480, height: 240 }
	for pair in [['+1:3', '2:3'], [':3', '1:3']] {
		relative := line_preview_checksum(mut editor, pair[0].clone(), 80, true, top)!
		absolute := line_preview_checksum(mut editor, pair[1].clone(), 80, true, top)!
		assert relative != absolute
		assert editor.document().selections() == selections
	}
	println('editor integration: Go to Line previews secondary destinations without moving the selections')
}

fn check_line_destination_count() ! {
	mut doc := editorapp.new_document('abcd\n'.repeat(40) + 'last')!
	first := doc.line_start(2) + 1
	last := doc.line_start(40)
	carets := [
		editorapp.SelectionState{ id: 2, anchor: first, cursor: first },
		editorapp.SelectionState{ id: 1, anchor: last, cursor: last },
	]
	doc.set_selections(&carets)
	mut editor := editorui.new_editor(doc, platform.headless(480, 359)!, 480, 359)!
	// Keep the per-caret examples visible while an address is incomplete.
	hint := line_preview_checksum(mut editor, '', 115, false)!
	assert line_preview_checksum(mut editor, '+', 115, false)! == hint
	assert line_preview_checksum(mut editor, ':', 115, false)! == hint
	// The second destination is off screen. Only the help label changes.
	y := line_prompt_y_below_third_row(&editor)
	assert line_preview_checksum(mut editor, ':3', y, true)! == line_preview_checksum(mut editor, '3:3', y, true)!
	assert line_preview_checksum(mut editor, ':3', y, false)! != line_preview_checksum(mut editor, '3:3', y, false)!
	// Clamping both targets to the final line leaves one destination.
	assert line_preview_checksum(mut editor, '+99:3', 115, false)! == line_preview_checksum(mut editor, '41:3', 115, false)!
	assert editor.document().selections() == carets
	// Completing only the column keeps both carets on their own rows.
	send(mut editor, `l`, platform.mod_control, '')
	send(mut editor, 0, 0, ':')
	send(mut editor, platform.key_tab, 0, '')
	send(mut editor, platform.key_enter, 0, '')
	moved := editor.document().selections()
	assert moved.len == 2 && moved[0].cursor == first && moved[1].cursor == last + 1
	send(mut editor, `l`, platform.mod_control, '')
	send(mut editor, platform.key_tab, 0, '')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.document().selection_count() == 1 && editor.document().cursor == first
	println('editor integration: Go to Line counts distinct destinations and Tab completes the newest address')
}

fn check_go_to_line_preview() ! {
	check_go_to_line_multiple_carets()!
	width := 480
	height := 359
	text := 'start\n' + 'scrolling past an unsaved selection\n'.repeat(60) + 'final é中🙂'
	mut editor := editorui.new_editor(editorapp.new_document(text)!, platform.headless(width, height)!, width, height)!
	editor.go_to_location(editorapp.FileLocation{ line: 4, column: 3 })
	send(mut editor, platform.key_right, platform.mod_shift, '')
	scroll := platform.Event{ kind: .scroll, x: 100, y: 234, wheel_y: 1 }
	editor.handle_event(&scroll)!
	editor.frame()!
	original := editor.window.pixel_checksum()!
	revision := editor.document().revision()
	cursor := editor.document().cursor
	anchor := editor.document().anchor
	key := $if macos { u64(`g`) } $else { u64(`l`) }

	send(mut editor, key, platform.mod_control, '')
	assert editor.prompt == .go_to_line
	send(mut editor, 0, 0, '+48')
	editor.frame()!
	assert editor.window.pixel_checksum()! != original
	assert editor.document().cursor == cursor && editor.document().anchor == anchor
	assert editor.document().revision() == revision
	editor.handle_event(&scroll)!
	send(mut editor, platform.key_escape, 0, '')
	editor.frame()!
	assert editor.window.pixel_checksum()! == original

	send(mut editor, key, platform.mod_control, '')
	send(mut editor, 0, 0, '9999')
	editor.frame()!
	editor.handle_event(&platform.Event{ kind: .mouse_down, button: 1, x: 22, y: 309 })!
	editor.frame()!
	assert editor.prompt == .none && editor.window.pixel_checksum()! == original

	send(mut editor, key, platform.mod_control, '')
	send(mut editor, platform.key_tab, 0, '')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.prompt == .none && editor.document().cursor == cursor
	send(mut editor, key, platform.mod_control, '')
	send(mut editor, 0, 0, '48')
	// Before `48` in the input: Zed's modal sits 80 points below the window top.
	editor.handle_event(&platform.Event{ kind: .mouse_down, button: 1, x: 57, y: $if macos { 96 } $else { 130 } })!
	send(mut editor, 0, 0, '+')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.document().position(editor.document().cursor) == editorapp.Position{ row: 51, column: 0 }
	send(mut editor, key, platform.mod_control, '')
	send(mut editor, 0, 0, '+4294967295')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.document().position(editor.document().cursor) == editorapp.Position{ row: 61, column: 0 }
	send(mut editor, key, platform.mod_control, '')
	send(mut editor, 0, 0, '-4294967295')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.document().cursor == 0 && editor.document().revision() == revision
	println('editor integration: Go to Line preview, relative offsets, cancel, and Tab completion passed')
	check_go_to_line_horizontal_preview()!
	check_multiple_horizontal_jumps()!
	check_go_to_line_range_preview()!
	check_go_to_line_fitting_ranges()!
	check_go_to_line_fitting_wrapped_range()!
	check_go_to_line_clamped_preview()!
	check_line_fragments()!
	check_line_fragment_completion()!
	check_go_to_line_relative_columns()!
	check_go_to_line_current_column()!
	check_line_column_completion()!
	check_line_range_completion()!
	check_selected_line_completion()!
	check_line_address_history()!
	check_line_draft_selection()!
	check_line_address_selection()!
	check_line_address_drag()!
	check_line_address_clicks()!
	check_line_address_words()!
	check_line_address_undo()!
	check_line_number_undo()!
	check_line_digit_deletion_undo()!
	check_line_prompt_error()!
	check_go_to_line_extend_selection()!
	check_navigation_at_wrap_boundary()!
	check_go_to_line_wrapped_last_page()!
	check_go_to_line_relocated_prompt()!
}

fn horizontal_jump_left_column(short_len int, query string) !int {
	mut doc := editorapp.new_document('0123456789'.repeat(14) + '\n' + 's'.repeat(short_len))!
	second := doc.line_start(1)
	carets := [
		editorapp.SelectionState{ id: 1, anchor: 0, cursor: 0 },
		editorapp.SelectionState{ id: 2, anchor: second, cursor: second },
	]
	doc.set_selections(&carets)
	mut editor := editorui.new_editor(doc, platform.headless(480, 359)!, 480, 359)!
	send(mut editor, `l`, platform.mod_control, '')
	send(mut editor, 0, 0, query)
	editor.frame()!
	assert editor.document().selections() == carets
	send(mut editor, platform.key_enter, 0, '')
	editor.frame()!
	editor.handle_event(&platform.Event{ kind: .mouse_down, x: editor.text_left() + 1, y: 118, button: 1 })!
	return editor.document().cursor
}

fn check_multiple_horizontal_jumps() ! {
	// The newest caret stops at the shorter line's end. When both fit,
	// the longer line should scroll just as far as a jump to it alone.
	far := horizontal_jump_left_column(60, '1:81')!
	assert far > 0
	assert horizontal_jump_left_column(60, ':81')! == far
	assert horizontal_jump_left_column(3, ':81')! == 0
	println('editor integration: Go to Line fits horizontal jumps and prioritizes the newest caret')
}

fn check_go_to_line_horizontal_preview() ! {
	width := 480
	height := 359
	line := 'abcdef'.repeat(60)
	mut editor := editorui.new_editor(editorapp.new_document(('${line}\n').repeat(42))!, platform.headless(width, height)!, width, height)!
	mut preview_frame := u64(0)
	for wheel_steps in [0.0, 3.0] {
		editor.handle_event(&platform.Event{ kind: .scroll, x: 100, y: 234, wheel_x: wheel_steps })!
		editor.frame()!
		before := editor.window.pixel_checksum()!
		send(mut editor, `l`, platform.mod_control, '')
		send(mut editor, 0, 0, '32:240')
		editor.frame()!
		frame := editor.window.pixel_checksum()!
		if wheel_steps == 0 { preview_frame = frame } else { assert frame == preview_frame }
		assert editor.document().cursor == 0
		send(mut editor, platform.key_escape, 0, '')
		editor.frame()!
		assert editor.window.pixel_checksum()! == before
	}
	println('editor integration: Go to Line reveals off-screen columns and restores horizontal scrolling on Escape')
}

fn line_preview_checksum(mut editor editorui.Editor, query string, prompt_y f64, hide_help bool, masks ...platform.Rect) !u64 {
	send(mut editor, `l`, platform.mod_control, '')
	send(mut editor, 0, 0, query)
	editor.frame()!
	// Cover the input text for all comparisons, and mask the help text when
	// comparing the document previews alone.
	mask_height := if hide_help { 68 } else { 38 }
	// Zed's modal stays 80 points below the window's top on macOS.
	top := $if macos { 80.0 } $else { prompt_y - 3 }
	editor.window.fill_rect(platform.Rect{ x: 44, y: top, width: 392, height: mask_height }, platform.Color{})!
	for mask in masks { editor.window.fill_rect(mask, platform.Color{})! }
	checksum := editor.window.pixel_checksum()!
	send(mut editor, platform.key_escape, 0, '')
	return checksum
}

fn line_prompt_y_below_third_row(editor &editorui.Editor) f64 {
	caret_height := $if macos { editor.row_height() } $else { editor.row_height() - 3 }
	return 112 + 2 * editor.row_height() + caret_height + 6
}

fn check_go_to_line_range_preview() ! {
	wrapped := 'wrapped '.repeat(10)
	text := 'first\n${wrapped}\nthird\nfourth\nlast'
	mut editor := editorui.new_editor(editorapp.new_document(text)!, platform.headless(480, 359)!, 480, 359)!
	send(mut editor, `z`, platform.mod_control | platform.mod_alt, '')
	send(mut editor, platform.key_end, platform.mod_shift, '')
	editor.frame()!
	before := editor.window.pixel_checksum()!
	single_line := line_preview_checksum(mut editor, '2-2', 115, true)!
	whole_range := line_preview_checksum(mut editor, '2-5', 115, true)!
	assert whole_range != single_line
	through_end := line_preview_checksum(mut editor, '2-5', 115, false)!
	assert line_preview_checksum(mut editor, '2-4294967295', 115, false)! == through_end
	assert editor.document().selected_text() == 'first'
	editor.frame()!
	assert editor.window.pixel_checksum()! == before
	println('editor integration: Go to Line highlights the visible range and clamps it at the last line')
}

fn check_go_to_line_fitting_ranges() ! {
	width := 480
	height := 359
	text := 'line contents\n'.repeat(70)
	mut editor := editorui.new_editor(editorapp.new_document(text)!, platform.headless(width, height)!, width, height)!
	rows := editor.visible_row_count()
	first := 20
	nearly_full := '${first + 1}-${first + rows - 1}'
	full := '${first + 1}-${first + rows}'
	// Both ends are beyond the old centered viewport. Fitting them gives
	// each preview a different top row.
	assert line_preview_checksum(mut editor, nearly_full, 115, true)! != line_preview_checksum(mut editor, full, 115, true)!
	assert editor.document().cursor == 0

	send(mut editor, `l`, platform.mod_control, '')
	send(mut editor, 0, 0, '${first + 1}-${first + 2 * rows}')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.document().cursor == editor.document().line_start(first)
	assert editor.document().anchor == editor.document().line_start(first + 2 * rows)
	editor.frame()!
	editor.handle_event(&platform.Event{ kind: .mouse_down, button: 1, x: editor.text_left() + 1, y: 118 })!
	editor.handle_event(&platform.Event{ kind: .mouse_up, button: 1, x: editor.text_left() + 1, y: 118 })!
	assert editor.document().cursor == editor.document().line_start(first)
	println('editor integration: Go to Line brings fitting range ends into view and starts longer ranges at the top')
}

fn check_go_to_line_fitting_wrapped_range() ! {
	width := 480
	height := 359
	last := 40
	wrapped := 'wrapped '.repeat(17)
	text := 'before\n'.repeat(last) + wrapped + '\n' + 'after\n'.repeat(25)
	mut editor := editorui.new_editor(editorapp.new_document(text)!, platform.headless(width, height)!, width, height)!
	send(mut editor, `z`, platform.mod_control | platform.mod_alt, '')
	starts := editor.window.wrap_starts(&wrapped, editorui.default_editor_font_size, editor.wrap_width())!
	rows := editor.visible_row_count()
	assert starts.len > 1 && starts.len < rows - 1
	first := last - (rows - 1 - starts.len)
	send(mut editor, `l`, platform.mod_control, '')
	send(mut editor, 0, 0, '${first + 1}-${last + 1}')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.document().cursor == editor.document().line_start(first)
	assert editor.document().anchor == editor.document().line_start(last + 1)
	editor.frame()!
	editor.handle_event(&platform.Event{ kind: .mouse_down, button: 1, x: editor.text_left() + 1, y: 118 })!
	editor.handle_event(&platform.Event{ kind: .mouse_up, button: 1, x: editor.text_left() + 1, y: 118 })!
	assert editor.document().cursor == editor.document().line_start(first - 1)
	println('editor integration: Go to Line fits the wrapped end of a range with one preceding row')
}

fn check_go_to_line_clamped_preview() ! {
	text := 'é中🙂\nsecond\né中🙂'
	mut editor := editorui.new_editor(editorapp.new_document(text)!, platform.headless(480, 359)!, 480, 359)!
	prompt_y := line_prompt_y_below_third_row(&editor)
	last_line := line_preview_checksum(mut editor, '3', prompt_y, false)!
	assert line_preview_checksum(mut editor, '4294967295', prompt_y, false)! == last_line
	last_column := line_preview_checksum(mut editor, '3:4', prompt_y, false)!
	assert last_column != last_line
	// Zed's preview has no caret, so only the help names the column.
	$if macos {
		assert line_preview_checksum(mut editor, '3:1', prompt_y, true)! == line_preview_checksum(mut editor, '3:4', prompt_y, true)!
	} $else {
		assert line_preview_checksum(mut editor, '3:1', prompt_y, true)! != line_preview_checksum(mut editor, '3:4', prompt_y, true)!
	}
	assert line_preview_checksum(mut editor, '4294967295:4294967295', prompt_y, false)! == last_column
	assert editor.document().cursor == 0
	send(mut editor, `l`, platform.mod_control, '')
	send(mut editor, 0, 0, '4294967295:4294967295')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.document().position(editor.document().cursor) == editorapp.Position{ row: 2, column: 3 }
	println('editor integration: Go to Line marks the destination column and previews clamped addresses')
}

fn check_line_fragments() ! {
	mut editor := editorui.new_editor(editorapp.new_document('first\nsecond\né中🙂tail\nlast')!, platform.headless(480, 359)!, 480, 359)!
	y := line_prompt_y_below_third_row(&editor)
	for pair in [['#L3', '3'], ['L3C1', '3:1'], ['#L3C99', '3:99']] {
		fragment := line_preview_checksum(mut editor, pair[0].clone(), y, false)!
		assert fragment == line_preview_checksum(mut editor, pair[1].clone(), y, false)!
	}
	// A range has no preview caret, so the dialog stays at its default height.
	assert line_preview_checksum(mut editor, 'L3-L4', 115, false)! == line_preview_checksum(mut editor, '3-4', 115, false)!
	for bad in ['#L0', '#L2C0', 'L2C', '#L3-L2', '#L2-4', 'L4294967296', 'other.v#L3'] {
		send(mut editor, `l`, platform.mod_control, '')
		send(mut editor, 0, 0, bad)
		send(mut editor, platform.key_enter, 0, '')
		assert editor.prompt == .go_to_line && editor.document().cursor == 0
		send(mut editor, platform.key_escape, 0, '')
	}
	send(mut editor, `l`, platform.mod_control, '')
	send(mut editor, 0, 0, '#L3C3')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.document().cursor == 'first\nsecond\né中'.len
	send(mut editor, `l`, platform.mod_control, '')
	send(mut editor, 0, 0, '#L2-L3')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.document().selected_text() == 'second\né中🙂tail\n'
	println('editor integration: Go to Line previews standalone link fragments, Unicode columns and ranges')
}

fn check_line_fragment_completion() ! {
	mut editor := editorui.new_editor(editorapp.new_document('first\nsecond\né中🙂tail\nlast')!, platform.headless(480, 359)!, 480, 359)!
	editor.go_to_location(editorapp.FileLocation{ line: 3, column: 3 })
	origin := editor.document().cursor
	for query in ['#L4-', 'L4-L', '#L0C', 'L2CC', '#L3C1', 'other.v#L'] {
		send(mut editor, `l`, platform.mod_control, '')
		send(mut editor, 0, 0, query)
		editor.frame()!
		before := editor.window.pixel_checksum()!
		send(mut editor, platform.key_tab, 0, '')
		editor.frame()!
		assert editor.window.pixel_checksum()! == before
		send(mut editor, platform.key_escape, 0, '')
	}
	for query in ['#L', 'L2C', '#L2-', 'L2-L'] {
		line := query == '#L'
		range := query.contains('-')
		send(mut editor, `l`, platform.mod_control, '')
		send(mut editor, 0, 0, query)
		send(mut editor, platform.key_tab, 0, '')
		editor.frame()!
		assert editor.document().cursor == origin
		send(mut editor, platform.key_enter, 0, '')
		assert editor.prompt == .none
		if range {
			assert editor.document().selected_text() == 'second\né中🙂tail\n'
		} else {
			expected := if line { editor.document().line_start(2) } else { editor.document().offset_at(1, 2) }
			assert editor.document().cursor == expected
		}
		send(mut editor, `[`, platform.mod_control | platform.mod_alt, '')
		assert editor.document().cursor == origin
	}
	println('editor integration: Tab completes link fragment lines, Unicode columns and ascending ranges')
}

fn check_go_to_line_relative_columns() ! {
	text := 'é🙂top\nmiddle\n中🙂last'
	mut editor := editorui.new_editor(editorapp.new_document(text)!, platform.headless(480, 359)!, 480, 359)!
	prompt_y := line_prompt_y_below_third_row(&editor)
	assert line_preview_checksum(mut editor, '+2:3', prompt_y, true)! == line_preview_checksum(mut editor, '3:3', prompt_y, true)!
	assert line_preview_checksum(mut editor, 'f4294967295:4294967295', prompt_y, false)! == line_preview_checksum(mut editor, '+2:7', prompt_y, false)!
	assert editor.document().cursor == 0
	send(mut editor, `l`, platform.mod_control, '')
	send(mut editor, 0, 0, '+2:3')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.document().position(editor.document().cursor) == editorapp.Position{ row: 2, column: 2 }
	send(mut editor, `l`, platform.mod_control, '')
	send(mut editor, 0, 0, '-2:2')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.document().position(editor.document().cursor) == editorapp.Position{ row: 0, column: 1 }
	for invalid in ['+1:0', '+1:nope', '+1:', 'b1:2:3', '+1:4294967296'] {
		send(mut editor, `l`, platform.mod_control, '')
		send(mut editor, 0, 0, invalid)
		send(mut editor, platform.key_enter, 0, '')
		assert editor.prompt == .go_to_line
		assert editor.document().position(editor.document().cursor) == editorapp.Position{ row: 0, column: 1 }
		send(mut editor, platform.key_escape, 0, '')
	}
	println('editor integration: relative Go to Line previews and accepts Unicode columns and rejects invalid columns')
}

fn check_line_column_completion() ! {
	mut doc := editorapp.new_document('abcd\né🙂xy\nz')!
	start := doc.offset_at(1, 2)
	doc.set_selections(&[editorapp.SelectionState{ id: 1, anchor: start, cursor: start }])
	mut editor := editorui.new_editor(doc, platform.headless(480, 359)!, 480, 359)!
	for query in ['1:', '-1:', '+1:', ':', '1:2', '1-2:', '0:', '1::', 'bad:'] {
		complete := query in ['1:', '-1:', '+1:', ':']
		send(mut editor, `l`, platform.mod_control, '')
		send(mut editor, 0, 0, query)
		editor.frame()!
		before := editor.window.pixel_checksum()!
		send(mut editor, platform.key_tab, 0, '')
		editor.frame()!
		assert (editor.window.pixel_checksum()! != before) == complete
		assert editor.document().cursor == start
		send(mut editor, platform.key_escape, 0, '')
	}
	send(mut editor, `l`, platform.mod_control, '')
	send(mut editor, 0, 0, '-1:')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.prompt == .go_to_line
	send(mut editor, platform.key_tab, 0, '')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.prompt == .none && editor.document().cursor == 2
	println('editor integration: Tab completes a missing column using the Unicode caret position')
}

fn check_line_range_completion() ! {
	mut doc := editorapp.new_document('first\nsecond\nthird\nfourth')!
	carets := [
		editorapp.SelectionState{ id: 2, anchor: doc.line_start(2), cursor: doc.line_start(2) + 1 },
		editorapp.SelectionState{ id: 1, anchor: doc.line_start(3), cursor: doc.line_start(3) },
	]
	doc.set_selections(&carets)
	mut editor := editorui.new_editor(doc, platform.headless(480, 359)!, 480, 359)!
	for query in ['-', '0-', '4-', '2--', '2:1-', '2-3'] {
		send(mut editor, `l`, platform.mod_control, '')
		send(mut editor, 0, 0, query)
		editor.frame()!
		before := editor.window.pixel_checksum()!
		send(mut editor, platform.key_tab, 0, '')
		editor.frame()!
		assert editor.window.pixel_checksum()! == before
		send(mut editor, platform.key_escape, 0, '')
	}
	for first in [2, 3] {
		send(mut editor, `l`, platform.mod_control, '')
		send(mut editor, 0, 0, '${first}-')
		send(mut editor, platform.key_tab, 0, '')
		editor.frame()!
		assert editor.document().selections() == carets
		send(mut editor, platform.key_enter, 0, '')
		assert editor.prompt == .none && editor.document().selection_count() == 1
		assert editor.document().cursor == editor.document().line_start(first - 1)
		assert editor.document().anchor == editor.document().line_start(3)
		send(mut editor, `[`, platform.mod_control | platform.mod_alt, '')
		assert editor.document().selections() == carets
	}
	println('editor integration: Tab completes a range through the newest caret and Back restores all selections')
}

fn check_selected_line_completion() ! {
	for scenario in 0 .. 3 {
		mut doc := editorapp.new_document('first\r\nsecond\r\nthird\r\nfourth')!
		start := doc.line_start(1) + 2
		end := doc.line_start(3)
		carets := [
			editorapp.SelectionState{ id: 2, anchor: if scenario == 1 { end } else { start },
				cursor: if scenario == 0 { end } else { start } },
			editorapp.SelectionState{ id: 1, anchor: doc.len(), cursor: doc.len() },
		]
		doc.set_selections(&carets)
		mut editor := editorui.new_editor(doc, platform.headless(480, 359)!, 480, 359)!
		send(mut editor, `l`, platform.mod_control, '')
		send(mut editor, platform.key_tab, platform.mod_shift, '')
		editor.frame()!
		assert editor.document().selections() == carets
		send(mut editor, platform.key_tab, platform.mod_shift, '')
		send(mut editor, platform.key_enter, 0, '')
		assert editor.prompt == .none && editor.document().selection_count() == 1
		expected := if scenario == 2 { 'second\n' } else { 'second\nthird\n' }
		assert editor.document().selected_text() == expected
		send(mut editor, `[`, platform.mod_control | platform.mod_alt, '')
		assert editor.document().selections() == carets
	}
	println('editor integration: Shift+Tab fills the newest selection’s line range in either direction')
}

fn check_line_address_history() ! {
	mut editor := editorui.new_editor(editorapp.new_document('abcd\n'.repeat(10))!, platform.headless(480, 359)!, 480, 359)!
	for query in ['2', '+1', '+1'] {
		send(mut editor, `l`, platform.mod_control, '')
		send(mut editor, 0, 0, query)
		send(mut editor, platform.key_enter, 0, '')
	}
	start := editor.document().line_start(3)
	assert editor.document().cursor == start
	send(mut editor, `l`, platform.mod_control, '')
	send(mut editor, 0, 0, '1:2')
	send(mut editor, platform.key_up, 0, '')
	editor.frame()!
	assert editor.document().cursor == start
	send(mut editor, platform.key_down, 0, '')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.document().cursor == 1
	send(mut editor, `l`, platform.mod_control, '')
	send(mut editor, 0, 0, '9')
	send(mut editor, platform.key_escape, 0, '')
	send(mut editor, `l`, platform.mod_control, '')
	send(mut editor, 0, 0, ':0')
	send(mut editor, platform.key_enter, 0, '')
	for _ in 0 .. 3 { send(mut editor, platform.key_up, 0, '') }
	assert editor.status == ''
	send(mut editor, platform.key_enter, 0, '')
	assert editor.document().cursor == editor.document().line_start(1)
	// Recall +1 from the new position, then extend to it.
	send(mut editor, `l`, platform.mod_control, '')
	for _ in 0 .. 3 { send(mut editor, platform.key_up, 0, '') }
	send(mut editor, platform.key_enter, platform.mod_shift, '')
	assert editor.document().anchor == editor.document().line_start(1)
	assert editor.document().cursor == editor.document().line_start(2)
	println('editor integration: Go to Line address history restores drafts and replays relative jumps')
}

fn check_line_draft_selection() ! {
	mut editor := editorui.new_editor(editorapp.new_document('abcd\n'.repeat(15))!, platform.headless(480, 359)!, 480, 359)!
	for query in ['5', '6'] {
		send(mut editor, `l`, platform.mod_control, '')
		send(mut editor, 0, 0, query)
		send(mut editor, platform.key_enter, 0, '')
	}
	for replace in [false, true] {
		send(mut editor, `l`, platform.mod_control, '')
		send(mut editor, 0, 0, '2:3')
		send(mut editor, platform.key_home, 0, '')
		if replace { send(mut editor, `a`, platform.mod_control, '') }
		for _ in 0 .. 2 { send(mut editor, platform.key_up, 0, '') }
		for _ in 0 .. 2 { send(mut editor, platform.key_down, 0, '') }
		// Typing at the beginning makes 12:3. Replacing the selection makes 1.
		send(mut editor, 0, 0, '1')
		send(mut editor, platform.key_enter, 0, '')
		expected := if replace { 0 } else { editor.document().offset_at(11, 2) }
		assert editor.prompt == .none && editor.document().cursor == expected
	}
	println('editor integration: Go to Line history restores the draft cursor and selection')
}

fn check_line_address_selection() ! {
	mut editor := editorui.new_editor(editorapp.new_document('abcdef\n'.repeat(15))!, platform.headless(480, 359)!, 480, 359)!
	send(mut editor, `l`, platform.mod_control, '')
	send(mut editor, 0, 0, '5')
	send(mut editor, platform.key_enter, 0, '')
	send(mut editor, `l`, platform.mod_control, '')
	send(mut editor, 0, 0, '12:34')
	send(mut editor, platform.key_left, 0, '')
	editor.frame()!
	plain := editor.window.pixel_checksum()!
	send(mut editor, platform.key_end, 0, '')
	send(mut editor, platform.key_left, platform.mod_shift, '')
	editor.frame()!
	assert editor.window.pixel_checksum()! != plain
	send(mut editor, platform.key_up, 0, '')
	send(mut editor, platform.key_down, 0, '')
	send(mut editor, platform.key_left, platform.mod_shift, '')
	send(mut editor, 0, 0, '2')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.document().cursor == editor.document().offset_at(11, 1)

	send(mut editor, `l`, platform.mod_control, '')
	send(mut editor, 0, 0, '12:3')
	send(mut editor, platform.key_home, platform.mod_shift, '')
	send(mut editor, platform.key_left, 0, '')
	send(mut editor, platform.key_right, platform.mod_shift, '')
	send(mut editor, platform.key_right, 0, '')
	send(mut editor, platform.key_end, platform.mod_shift, '')
	send(mut editor, 0, 0, '0:4')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.document().cursor == editor.document().offset_at(9, 3)
	println('editor integration: Go to Line highlights and restores partial address selections')
}

fn check_line_address_drag() ! {
	mut editor := editorui.new_editor(editorapp.new_document('abcdef\n'.repeat(15))!, platform.headless(480, 359)!, 480, 359)!
	prefix := '12:'
	left := $if macos { 57 + editor.window.measure_ui_text(&prefix, 14)!.width } $else {
		58 + editor.window.measure_text(&prefix, editorui.default_editor_font_size)!.width
	}
	y := $if macos { 96.0 } $else { 130.0 }
	for scenario in 0 .. 3 {
		send(mut editor, `l`, platform.mod_control, '')
		send(mut editor, 0, 0, '12:bad')
		editor.frame()!
		from_x := if scenario == 1 { 240.0 } else { left }
		to_x := if scenario == 1 { left } else { 240.0 }
		editor.handle_event(&platform.Event{ kind: .mouse_down, button: 1, x: from_x, y: y })!
		if scenario == 2 {
			editor.handle_event(&platform.Event{ kind: .mouse_up, button: 1, x: from_x, y: y })!
			editor.handle_event(&platform.Event{ kind: .mouse_down, button: 1, x: to_x, y: y, modifiers: platform.mod_shift })!
		} else {
			editor.handle_event(&platform.Event{ kind: .mouse_move, x: to_x, y: y })!
			editor.frame()!
		}
		editor.handle_event(&platform.Event{ kind: .mouse_up, button: 1, x: to_x, y: y })!
		editor.handle_event(&platform.Event{ kind: .mouse_move, x: 57, y: y })!
		send(mut editor, 0, 0, '${scenario + 2}')
		send(mut editor, platform.key_enter, 0, '')
		assert editor.prompt == .none && editor.document().cursor == editor.document().offset_at(11, scenario + 1)
	}
	println('editor integration: Go to Line address drag and Shift+click replace only the selected column')
}

fn check_line_address_clicks() ! {
	queries := ['00:3', '12:00', '+12:3', '12-10', '12:00']
	prefixes := ['0', '12:0', '+1', '12-1', '12:0']
	replacements := ['4', '5', '2', '14', '6']
	rows := [3, 11, 2, 11, 5]
	columns := [2, 4, 2, 0, 0]
	for i, query in queries {
		mut editor := editorui.new_editor(editorapp.new_document('abcdef\n'.repeat(20))!, platform.headless(480, 359)!, 480, 359)!
		send(mut editor, `l`, platform.mod_control, '')
		send(mut editor, 0, 0, query)
		editor.frame()!
		x := $if macos { 57 + editor.window.measure_ui_text(&prefixes[i], 14)!.width } $else {
			58 + editor.window.measure_text(&prefixes[i], editorui.default_editor_font_size)!.width
		}
		y := $if macos { 96.0 } $else { 130.0 }
		clicks := if i == 4 { 3 } else { 2 }
		for count in 1 .. clicks + 1 {
			editor.handle_event(&platform.Event{ kind: .mouse_down, button: 1, x: x, y: y, click_count: count })!
			editor.handle_event(&platform.Event{ kind: .mouse_up, button: 1, x: x, y: y })!
		}
		send(mut editor, 0, 0, replacements[i].clone())
		send(mut editor, platform.key_enter, 0, '')
		assert editor.prompt == .none && editor.document().cursor == editor.document().offset_at(rows[i], columns[i]), 'case ${i}'
		if i == 3 { assert editor.document().anchor == editor.document().line_start(14) }
	}
	println('editor integration: double-click selects Go to Line address components and triple-click selects all')
}

fn check_line_address_words() ! {
	word := $if macos { platform.mod_alt } $else { platform.mod_control }
	mut editor := editorui.new_editor(editorapp.new_document('abcdef\n'.repeat(15))!, platform.headless(480, 359)!, 480, 359)!
	for scenario in 0 .. 4 {
		send(mut editor, `l`, platform.mod_control, '')
		send(mut editor, 0, 0, '12:345')
		match scenario {
			0 { send(mut editor, platform.key_left, word | platform.mod_shift, '') }
			1 { send(mut editor, platform.key_backspace, word, '') }
			2 {
				send(mut editor, platform.key_left, word, '')
				send(mut editor, platform.key_delete, word, '')
			}
			else {
				send(mut editor, platform.key_home, 0, '')
				send(mut editor, platform.key_right, word, '')
				send(mut editor, platform.key_right, word, '')
				send(mut editor, platform.key_right, word | platform.mod_shift, '')
				send(mut editor, platform.key_backspace, word, '')
			}
		}
		send(mut editor, 0, 0, '${scenario + 2}')
		send(mut editor, platform.key_enter, 0, '')
		assert editor.prompt == .none && editor.document().cursor == editor.document().offset_at(11, scenario + 1)
	}
	println('editor integration: Go to Line address word movement, selection and deletion preserve separators')
	// Backward deletion leaves the column marker in place.
	send(mut editor, `l`, platform.mod_control, '')
	send(mut editor, 0, 0, '#L12C345')
	send(mut editor, platform.key_backspace, word, '')
	send(mut editor, 0, 0, '3')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.prompt == .none && editor.document().cursor == editor.document().offset_at(11, 2)

	// Move past L, then replace only the line number before C.
	send(mut editor, `l`, platform.mod_control, '')
	send(mut editor, 0, 0, 'L12C4')
	send(mut editor, platform.key_home, 0, '')
	send(mut editor, platform.key_right, word, '')
	send(mut editor, platform.key_right, word | platform.mod_shift, '')
	send(mut editor, 0, 0, '2')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.prompt == .none && editor.document().cursor == editor.document().offset_at(1, 3)

	send(mut editor, `l`, platform.mod_control, '')
	send(mut editor, 0, 0, '#L2-L14')
	send(mut editor, platform.key_left, word, '')
	send(mut editor, platform.key_delete, word, '')
	send(mut editor, 0, 0, '3')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.prompt == .none && editor.document().selected_text() == 'abcdef\nabcdef\n'
	println('editor integration: Go to Line word edits preserve fragment markers and range separators')
}

fn check_line_address_undo() ! {
	mut editor := editorui.new_editor(editorapp.new_document('first\nsecond\nthird')!, platform.headless(480, 359)!, 480, 359)!
	mod := $if macos { platform.mod_super } $else { platform.mod_control }
	word := $if macos { platform.mod_alt } $else { platform.mod_control }
	send(mut editor, 0, 0, 'x')
	revision := editor.document().revision()
	send(mut editor, `l`, platform.mod_control, '')
	send(mut editor, 0, 0, '2:')
	send(mut editor, platform.key_tab, 0, '')
	editor.frame()!
	completed := editor.window.pixel_checksum()!
	send(mut editor, `z`, mod, '')
	editor.frame()!
	assert editor.window.pixel_checksum()! != completed
	send(mut editor, `z`, mod | platform.mod_shift, '')
	editor.frame()!
	assert editor.window.pixel_checksum()! == completed
	send(mut editor, platform.key_backspace, word, '')
	send(mut editor, `z`, mod, '')
	send(mut editor, platform.key_left, platform.mod_shift, '')
	send(mut editor, 0, 0, '4')
	send(mut editor, `z`, mod, '')
	// Undo restored the selected column. Replacing it discards redo.
	send(mut editor, 0, 0, '3')
	send(mut editor, `y`, mod, '')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.prompt == .none && editor.document().cursor == editor.document().offset_at(1, 2)
	send(mut editor, `l`, platform.mod_control, '')
	send(mut editor, `z`, mod, '')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.document().cursor == editor.document().offset_at(1, 2)
	assert editor.document().revision() == revision
	send(mut editor, `z`, mod, '')
	assert editor.document().text() == 'first\nsecond\nthird'
	println('editor integration: Go to Line address undo and redo restore selections independently of document edits')
}

fn check_line_number_undo() ! {
	mut editor := editorui.new_editor(editorapp.new_document('abcdef\n'.repeat(15))!, platform.headless(480, 359)!, 480, 359)!
	mod := $if macos { platform.mod_super } $else { platform.mod_control }
	send(mut editor, `l`, platform.mod_control, '')
	for part in ['1', '2', ':', '3', '4', '5'] { send(mut editor, 0, 0, part) }
	send(mut editor, `z`, mod, '')
	send(mut editor, `z`, mod | platform.mod_shift, '')
	send(mut editor, `z`, mod, '')
	send(mut editor, 0, 0, '2')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.prompt == .none && editor.document().cursor == editor.document().offset_at(11, 1)

	// Moving away and back breaks the group even at the same offset.
	send(mut editor, `l`, platform.mod_control, '')
	send(mut editor, 0, 0, '1')
	send(mut editor, platform.key_left, 0, '')
	send(mut editor, platform.key_right, 0, '')
	send(mut editor, 0, 0, '3')
	send(mut editor, `z`, mod, '')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.prompt == .none && editor.document().cursor == 0

	// A grouped replacement must restore the original selection.
	send(mut editor, `l`, platform.mod_control, '')
	send(mut editor, 0, 0, '5:3')
	send(mut editor, platform.key_left, platform.mod_shift, '')
	send(mut editor, 0, 0, '1')
	send(mut editor, 0, 0, '2')
	send(mut editor, `z`, mod, '')
	send(mut editor, 0, 0, '4')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.document().cursor == editor.document().offset_at(4, 3)
	println('editor integration: Go to Line groups typed digits for undo and restores replaced selections')
}

fn check_line_digit_deletion_undo() ! {
	mut editor := editorui.new_editor(editorapp.new_document('abcdef\n'.repeat(15))!, platform.headless(480, 359)!, 480, 359)!
	mod := $if macos { platform.mod_super } $else { platform.mod_control }
	for key in [platform.key_backspace, platform.key_delete] {
		send(mut editor, `l`, platform.mod_control, '')
		send(mut editor, 0, 0, '12:04')
		if key == platform.key_delete { send(mut editor, platform.key_home, 0, '') }
		editor.frame()!
		original := editor.window.pixel_checksum()!
		// Remove two digits and the colon. Undo the separator separately.
		for _ in 0 .. 3 { send(mut editor, key, 0, '') }
		for _ in 0 .. 2 { send(mut editor, `z`, mod, '') }
		editor.frame()!
		assert editor.window.pixel_checksum()! == original
		send(mut editor, `z`, mod | platform.mod_shift, '')
		send(mut editor, 0, 0, '2')
		send(mut editor, platform.key_enter, 0, '')
		expected := if key == platform.key_backspace { 11 } else { 1 }
		column := if key == platform.key_backspace { 1 } else { 3 }
		assert editor.prompt == .none && editor.document().cursor == editor.document().offset_at(expected, column)
	}
	// Changing direction starts a new group. Undo restores only the 4.
	send(mut editor, `l`, platform.mod_control, '')
	send(mut editor, 0, 0, '12:34')
	send(mut editor, platform.key_left, 0, '')
	send(mut editor, platform.key_backspace, 0, '')
	send(mut editor, platform.key_delete, 0, '')
	send(mut editor, `z`, mod, '')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.prompt == .none && editor.document().cursor == editor.document().offset_at(11, 3)
	println('editor integration: Go to Line groups digit deletions by direction and separates punctuation')
}

fn line_error_checksum(mut editor editorui.Editor) !u64 {
	editor.frame()!
	// Exclude the separate status bar message.
	editor.window.fill_rect(platform.Rect{ x: 0, y: 280, width: 480, height: 79 }, platform.Color{})!
	return editor.window.pixel_checksum()!
}

fn check_line_prompt_error() ! {
	mut editor := editorui.new_editor(editorapp.new_document('first\nsecond')!, platform.headless(480, 359)!, 480, 359)!
	empty := line_preview_checksum(mut editor, '', 115, false)!
	for modifiers in [u32(0), platform.mod_shift] {
		send(mut editor, `l`, platform.mod_control, '')
		send(mut editor, 0, 0, ':0')
		hint := line_error_checksum(mut editor)!
		send(mut editor, platform.key_enter, modifiers, '')
		assert editor.prompt == .go_to_line && editor.document().cursor == 0
		assert line_error_checksum(mut editor)! != hint
		// Return to the same input to isolate the change in feedback.
		send(mut editor, platform.key_backspace, 0, '')
		send(mut editor, 0, 0, '0')
		assert editor.status == '' && line_error_checksum(mut editor)! == hint
		send(mut editor, platform.key_enter, modifiers, '')
		send(mut editor, platform.key_escape, 0, '')
		assert line_preview_checksum(mut editor, '', 115, false)! == empty
	}
	println('editor integration: Go to Line clears inline address errors on edit and reopen')
}

fn check_go_to_line_current_column() ! {
	text := 'first\r\nmiddle\r\né中🙂\r\nlast'
	mut editor := editorui.new_editor(editorapp.new_document(text)!, platform.headless(480, 359)!, 480, 359)!
	editor.go_to_location(editorapp.FileLocation{ line: 3, column: 2 })
	send(mut editor, platform.key_left, platform.mod_shift, '')
	cursor := editor.document().cursor
	anchor := editor.document().anchor
	editor.frame()!
	before := editor.window.pixel_checksum()!
	prompt_y := line_prompt_y_below_third_row(&editor)
	assert line_preview_checksum(mut editor, ':3', prompt_y, false)! == line_preview_checksum(mut editor, '3:3', prompt_y, false)!
	assert line_preview_checksum(mut editor, ':4294967295', prompt_y, false)! == line_preview_checksum(mut editor, '3:4', prompt_y, false)!
	assert editor.document().cursor == cursor && editor.document().anchor == anchor
	editor.frame()!
	assert editor.window.pixel_checksum()! == before
	for invalid in [':', ':0', ':word', ':2:3'] {
		send(mut editor, `l`, platform.mod_control, '')
		send(mut editor, 0, 0, invalid)
		send(mut editor, platform.key_enter, 0, '')
		assert editor.prompt == .go_to_line
		assert editor.document().cursor == cursor && editor.document().anchor == anchor
		send(mut editor, platform.key_escape, 0, '')
	}
	send(mut editor, `l`, platform.mod_control, '')
	send(mut editor, 0, 0, ':3')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.prompt == .none
	assert editor.document().position(editor.document().cursor) == editorapp.Position{ row: 2, column: 2 }
	send(mut editor, `[`, platform.mod_control | platform.mod_alt, '')
	assert editor.document().cursor == cursor
	println('editor integration: Go to Line previews and jumps to a Unicode column on the current line')
}

fn check_go_to_line_extend_selection() ! {
	text := 'first\r\né中🙂 tail\r\nthird\r\nlast'
	mut editor := editorui.new_editor(editorapp.new_document(text)!, platform.headless(480, 359)!, 480, 359)!
	editor.go_to_location(editorapp.FileLocation{ line: 2, column: 3 })
	anchor := editor.document().cursor
	revision := editor.document().revision()
	send(mut editor, `l`, platform.mod_control, '')
	send(mut editor, 0, 0, ':4294967295')
	editor.frame()!
	assert editor.document().cursor == anchor && !editor.document().has_selection()
	// X11 commonly reports Caps Lock in LockMask and Num Lock in Mod2Mask.
	x11_lock_state := u32(2 | 16)
	send(mut editor, platform.key_enter, platform.mod_shift | x11_lock_state, '')
	assert editor.prompt == .none && editor.document().selected_text() == '🙂 tail'
	assert editor.document().anchor == anchor && editor.document().cursor == editor.document().line_end(1)

	send(mut editor, `l`, platform.mod_control, '')
	send(mut editor, 0, 0, ':0')
	send(mut editor, platform.key_enter, platform.mod_shift, '')
	assert editor.prompt == .go_to_line && editor.document().selected_text() == '🙂 tail'
	send(mut editor, `a`, platform.mod_control, '')
	send(mut editor, 0, 0, '-1:2')
	send(mut editor, platform.key_enter, platform.mod_shift, '')
	assert editor.prompt == .none && editor.document().selected_text() == 'irst\né中'
	assert editor.document().anchor == anchor && editor.document().cursor == 1
	navigation := platform.mod_control | platform.mod_alt
	send(mut editor, `[`, navigation, '')
	assert editor.document().selected_text() == '🙂 tail' && editor.document().anchor == anchor
	send(mut editor, `]`, navigation, '')
	assert editor.document().selected_text() == 'irst\né中' && editor.document().cursor == 1

	send(mut editor, `l`, platform.mod_control, '')
	send(mut editor, 0, 0, '1:2')
	send(mut editor, platform.key_enter, platform.mod_control | platform.mod_shift | x11_lock_state, '')
	assert editor.document().cursor == 1 && !editor.document().has_selection()
	send(mut editor, `[`, navigation, '')
	assert editor.document().anchor == anchor && editor.document().cursor == 1
	send(mut editor, `]`, navigation, '')
	assert editor.document().cursor == 1 && !editor.document().has_selection()
	send(mut editor, `l`, platform.mod_control, '')
	send(mut editor, 0, 0, '2-3')
	send(mut editor, platform.key_enter, platform.mod_shift, '')
	assert editor.prompt == .none && editor.document().selected_text() == 'é中🙂 tail\nthird\n'
	assert editor.document().revision() == revision
	println('editor integration: Shift+Enter extends selections with X11 lock state and preserves their anchor')
}

fn check_go_to_line_wrapped_last_page() ! {
	width := 480
	height := 359
	prefix := 'first\nsecond\n'
	last := 'abcdef '.repeat(160)
	mut editor := editorui.new_editor(editorapp.new_document(prefix + last)!, platform.headless(width, height)!, width, height)!
	send(mut editor, `z`, platform.mod_control | platform.mod_alt, '')
	send(mut editor, platform.key_end, platform.mod_shift, '')
	editor.frame()!
	before := editor.window.pixel_checksum()!
	starts := editor.window.wrap_starts(&last, editorui.default_editor_font_size, editor.wrap_width())!
	rows := editor.visible_row_count()
	assert starts.len > rows
	// Zed centers the target with its one_page overscroll, so the last row
	// is centered too; elsewhere the view stops at the last full page.
	last_page := $if macos { starts.len - 1 - rows / 2 } $else { starts.len - rows }
	center_column := $if macos { starts[starts.len - 1] + 1 } $else { starts[last_page + rows / 2] + 1 }
	row_height := editor.row_height()
	// Pad the masks to cover antialiased pixels at fractional row boundaries.
	center_row := platform.Rect{ x: editor.text_left() - 1, y: 111 + f64(rows / 2) * row_height, width: f64(width) - editor.text_left() + 1, height: row_height + 2 }
	last_row := platform.Rect{ x: editor.text_left() - 1, y: 111 + f64(rows - 1) * row_height, width: f64(width) - editor.text_left() + 1, height: row_height + 2 }
	centered_preview := line_preview_checksum(mut editor, '3:${center_column}', 115, true, center_row, last_row)!
	assert line_preview_checksum(mut editor, '3:4294967295', 115, true, center_row, last_row)! == centered_preview
	assert editor.document().selected_text() == 'first'
	editor.frame()!
	assert editor.window.pixel_checksum()! == before

	send(mut editor, `l`, platform.mod_control, '')
	send(mut editor, 0, 0, '3:4294967295')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.document().cursor == editor.document().len()
	editor.frame()!
	editor.handle_event(&platform.Event{ kind: .mouse_down, button: 1, x: editor.text_left() + 1, y: 118 })!
	editor.handle_event(&platform.Event{ kind: .mouse_up, button: 1, x: editor.text_left() + 1, y: 118 })!
	assert editor.document().cursor == prefix.len + starts[last_page]
	send(mut editor, `l`, platform.mod_control, '')
	send(mut editor, 0, 0, ':3')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.document().position(editor.document().cursor) == editorapp.Position{ row: 2, column: 2 }
	println('editor integration: Go to Line previews and jumps to the end of a wrapped line like Zed')
}

fn caret_at_top_checksum(mut editor editorui.Editor) !u64 {
	open_command_palette(mut editor, 'Scroll Caret to Top')
	send(mut editor, platform.key_enter, 0, '')
	editor.frame()!
	mask_tab_bar(mut editor)!
	return editor.window.pixel_checksum()
}

// Go Back and Go Forward reflect the history, so navigation checks leave out
// the tab bar.
fn mask_tab_bar(mut editor editorui.Editor) ! {
	editor.window.fill_rect(platform.Rect{ y: 35, width: editor.window.width, height: 32 }, platform.Color{})!
}

fn check_navigation_at_wrap_boundary() ! {
	width := 480
	height := 359
	prefix := 'before\n'
	wrapped := 'part '.repeat(60)
	text := prefix + wrapped + '\nafter\n'
	mut editor := editorui.new_editor(editorapp.new_document(text)!, platform.headless(width, height)!, width, height)!
	starts := editor.window.wrap_starts(&wrapped, editorui.default_editor_font_size, editor.wrap_width())!
	assert starts.len > 4
	navigation := platform.mod_control | platform.mod_alt
	send(mut editor, `z`, navigation, '')
	editor.go_to_location(editorapp.FileLocation{ line: 2, column: u32(starts[3]) + 1 })
	send(mut editor, platform.key_end, 0, '')
	boundary := prefix.len + starts[4]
	assert editor.document().cursor == boundary
	end_side := caret_at_top_checksum(mut editor)!

	send(mut editor, platform.key_control_left, 0, '')
	send(mut editor, `l`, platform.mod_control, '')
	send(mut editor, platform.key_escape, 0, '')
	assert caret_at_top_checksum(mut editor)! == end_side

	send(mut editor, platform.key_control_left, 0, '')
	send(mut editor, `l`, platform.mod_control, '')
	send(mut editor, 0, 0, '2:${starts[4] + 1}')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.document().cursor == boundary
	start_side := caret_at_top_checksum(mut editor)!
	assert start_side != end_side

	send(mut editor, `[`, navigation, '')
	assert editor.document().cursor == boundary && caret_at_top_checksum(mut editor)! == end_side
	send(mut editor, `]`, navigation, '')
	assert editor.document().cursor == boundary && caret_at_top_checksum(mut editor)! == start_side
	send(mut editor, `z`, navigation, '')
	send(mut editor, `[`, navigation, '')
	assert editor.document().cursor == boundary && editor.status == 'No earlier location available.'
	println('editor integration: navigation history restores both visual sides of a wrap boundary at the same text offset')
}

fn check_go_to_line_relocated_prompt() ! {
	$if linux {
		mut doc := editorapp.new_document('example\n'.repeat(9))!
		carets := [
			editorapp.SelectionState{ id: 1, cursor: 0, anchor: 0 },
			editorapp.SelectionState{ id: 2, cursor: doc.line_start(2), anchor: doc.line_start(2) },
			editorapp.SelectionState{ id: 3, cursor: doc.line_start(8), anchor: doc.line_start(8) },
		]
		doc.set_selections(&carets)
		mut multi := editorui.new_editor(doc, platform.headless(480, 540)!, 480, 540)!
		send(mut multi, `l`, platform.mod_control, '')
		send(mut multi, 0, 0, ':3')
		multi.frame()!
		// The newest caret is well below the dialog. The other two force it
		// past the third row. A click in its input must still edit the query.
		y := line_prompt_y_below_third_row(&multi) + 14
		multi.handle_event(&platform.Event{ kind: .mouse_down, button: 1, x: 57, y: y })!
		assert multi.prompt == .go_to_line
		send(mut multi, platform.key_escape, 0, '')
		restored := multi.document().selections()
		assert restored.len == 3 && restored[0] == carets[0] && restored[1] == carets[1] && restored[2] == carets[2]
		// In a short window the dialog fits only above both destinations.
		mut short_doc := editorapp.new_document('example\nexample\nexample')!
		short_carets := [carets[0], carets[1]]
		short_doc.set_selections(&short_carets)
		mut short_view := editorui.new_editor(short_doc, platform.headless(480, 223)!, 480, 223)!
		send(mut short_view, `l`, platform.mod_control, '')
		send(mut short_view, 0, 0, ':3')
		short_view.frame()!
		short_view.handle_event(&platform.Event{ kind: .mouse_down, button: 1, x: 57, y: 58 })!
		assert short_view.prompt == .go_to_line
		send(mut short_view, platform.key_enter, 0, '')
		assert short_view.document().selection_count() == 2 && short_view.document().cursor == 18
		println('editor integration: Go to Line moves past secondary preview carets and keeps its input clickable')
	}
	mut editor := editorui.new_editor(editorapp.new_document('first\nsecond\nthird\nfourth')!, platform.headless(480, 359)!, 480, 359)!
	send(mut editor, `l`, platform.mod_control, '')
	send(mut editor, 0, 0, '3')
	editor.frame()!
	assert editor.document().cursor == 0
	// Zed's modal stays 80 points below the window's top on macOS, with its
	// input at y 81 to 112; elsewhere the dialog moves off the caret.
	editor.handle_event(&platform.Event{ kind: .mouse_down, button: 1, x: 57, y: $if macos { 200 } $else { 130 } })!
	assert editor.prompt == .none && editor.document().cursor == 0

	send(mut editor, `l`, platform.mod_control, '')
	send(mut editor, 0, 0, '3')
	editor.frame()!
	y := $if macos { 96.0 } $else { line_prompt_y_below_third_row(&editor) + 14 }
	editor.handle_event(&platform.Event{ kind: .mouse_down, button: 1, x: 57, y: y })!
	assert editor.prompt == .go_to_line
	send(mut editor, 0, 0, '+')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.document().position(editor.document().cursor) == editorapp.Position{ row: 3, column: 0 }

	mut compact := editorui.new_editor(editorapp.new_document('first\nsecond\nthird')!, platform.headless(480, 230)!, 480, 230)!
	send(mut compact, `l`, platform.mod_control, '')
	send(mut compact, 0, 0, '3')
	compact.frame()!
	// Zed's dialog keeps its place on macOS. Elsewhere the last page keeps
	// line 3 on the third row, with the dialog above the caret in the short
	// window.
	dialog_y := $if macos {
		82.0
	} $else {
		112 + 2 * compact.row_height() - 62 - 6
	}
	compact.handle_event(&platform.Event{ kind: .mouse_down, button: 1, x: 57, y: dialog_y + 14 })!
	assert compact.prompt == .go_to_line
	send(mut compact, 0, 0, '-')
	send(mut compact, platform.key_enter, 0, '')
	assert compact.prompt == .none && compact.document().cursor == 0
	println('editor integration: clicking the relocated Go to Line dialog edits the address and clicking outside dismisses it')
}

fn check_status_line_navigation() ! {
	width := 480
	height := 359
	mut editor := editorui.new_editor(editorapp.new_document('first\r\né中🙂 field\r\nthird\r\nlast')!, platform.headless(width, height)!, width, height)!
	editor.go_to_location(editorapp.FileLocation{ line: 2, column: 3 })
	send(mut editor, platform.key_left, platform.mod_shift, '')
	cursor := editor.document().cursor
	anchor := editor.document().anchor
	revision := editor.document().revision()
	editor.status = 'Location saved to navigation history.'
	editor.frame()!
	y := height - 13
	position_x := editor.status_position_x()!
	editor.handle_event(&platform.Event{ kind: .mouse_down, button: 1, x: position_x, y: y })!
	editor.handle_event(&platform.Event{ kind: .mouse_up, button: 1, x: position_x, y: y })!
	assert editor.prompt == .go_to_line
	assert editor.document().cursor == cursor && editor.document().anchor == anchor
	send(mut editor, 0, 0, '3-2')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.prompt == .go_to_line && editor.status.contains('ascending first-last')
	send(mut editor, `a`, platform.mod_control, '')
	send(mut editor, 0, 0, '2-3')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.prompt == .none
	assert editor.document().selected_text() == 'é中🙂 field\nthird\n'
	assert editor.document().position(editor.document().cursor) == editorapp.Position{ row: 1, column: 0 }
	assert editor.document().revision() == revision && editor.document().line_ending_label() == 'CRLF'
	send(mut editor, `[`, platform.mod_control | platform.mod_alt, '')
	assert editor.document().cursor == cursor && editor.document().anchor == anchor
	$if macos {
		// Zed hides the line ending button by default.
		open_command_palette(mut editor, 'Change Line Endings')
		send(mut editor, platform.key_enter, 0, '')
	} $else {
		editor.handle_event(&platform.Event{ kind: .mouse_down, button: 1, x: width - 10, y: y })!
	}
	assert editor.prompt == .line_ending
	send(mut editor, platform.key_escape, 0, '')
	send(mut editor, `l`, platform.mod_control, '')
	send(mut editor, 0, 0, '3-4294967295')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.document().selected_text() == 'third\nlast'
	println('editor integration: clicking the caret position opens Go to Line and selects whole line ranges')
}

fn check_occurrence_navigation(root &string) ! {
	path := os.join_path(*root, 'history-occurrences.txt')
	os.write_file(path, 'one one alone one\ntwo twos two')!
	mut editor := editorui.new_editor(editorapp.open_document(path.clone())!, platform.headless(480, 359)!, 480, 359)!
	cmd := platform.mod_super
	send(mut editor, `d`, cmd, '')
	send(mut editor, `d`, cmd, '')
	pair := editor.document().selections()
	editor.open_path(path + ':2')!
	send(mut editor, `d`, cmd, '')
	send(mut editor, `-`, platform.mod_control, '')
	assert editor.document().selections() == pair
	send(mut editor, `d`, cmd, '')
	assert editor.document().selections().map(it.cursor) == [3, 7, 17]
	send(mut editor, `-`, platform.mod_control | platform.mod_shift, '')
	assert editor.document().selected_text() == 'two'
	send(mut editor, `d`, cmd, '')
	assert editor.document().selections().map(it.cursor) == [21, 30]

	// Exhaust the search, then add a whole word on disk while the tab is closed.
	send(mut editor, `d`, cmd, '')
	send(mut editor, `n`, cmd, '')
	send(mut editor, `1`, cmd, '')
	send(mut editor, `w`, cmd, '')
	os.write_file(path, 'one one alone one\ntwo twos two two')!
	send(mut editor, `t`, cmd | platform.mod_shift, '')
	assert editor.document().selections().map(it.cursor) == [21, 30]
	send(mut editor, `d`, cmd, '')
	assert editor.document().selections().map(it.cursor) == [21, 30, 34]
	send(mut editor, `l`, cmd | platform.mod_shift, '')
	assert editor.document().selections().map(it.cursor) == [21, 30, 34]
	send(mut editor, `-`, platform.mod_control, '')
	assert editor.document().len() == 0
	send(mut editor, `-`, platform.mod_control, '')
	assert editor.document().selections().map(it.cursor) == [3, 7, 17]
	send(mut editor, `l`, cmd | platform.mod_shift, '')
	assert editor.document().selections().map(it.cursor) == [3, 7, 17]
}

fn check_navigation_history(root &string) ! {
	$if macos {
		check_occurrence_navigation(root)!
	}
	north := os.join_path(*root, 'history-north.txt')
	south := os.join_path(*root, 'history-south.txt')
	east := os.join_path(*root, 'history-east.txt')
	os.write_file(north, 'first\ncafé\nlast\n')!
	os.write_file(south, 'other\n🐾 paw\n')!
	os.write_file(east, 'east\n')!
	mut editor := editorui.new_editor(editorapp.open_document(north.clone())!, platform.headless(480, 359)!, 480, 359)!
	enter := platform.key_enter
	control := platform.mod_control
	open_command_palette(mut editor, 'Go Back')
	send(mut editor, enter, 0, '')
	assert editor.status == 'No earlier location available.'

	send(mut editor, `l`, control, '')
	send(mut editor, 0, 0, '2:4')
	send(mut editor, enter, 0, '')
	send(mut editor, platform.key_left, platform.mod_shift, '')
	editor.open_path(south + ':2:2')!
	south_offset := editor.document().cursor
	open_command_palette(mut editor, 'Move Tab Left')
	send(mut editor, enter, 0, '')
	next_tab(mut editor)
	send(mut editor, platform.key_home, control, '')
	send(mut editor, 0, 0, 'inserted\n')
	next_tab(mut editor)

	open_command_palette(mut editor, 'Go Back')
	send(mut editor, enter, 0, '')
	assert editor.document().path == os.real_path(north)
	assert editor.document().position(editor.document().cursor) == editorapp.Position{ row: 2, column: 2 }
	assert editor.document().selected_text() == 'f'
	assert editor.document().position(editor.document().anchor) == editorapp.Position{ row: 2, column: 3 }
	open_command_palette(mut editor, 'Go Back')
	send(mut editor, enter, 0, '')
	assert editor.document().position(editor.document().cursor) == editorapp.Position{ row: 1, column: 0 }

	// Confirming the current location leaves Forward available.
	send(mut editor, `l`, control, '')
	send(mut editor, enter, 0, '')
	open_command_palette(mut editor, 'Go Forward')
	send(mut editor, enter, 0, '')
	assert editor.document().position(editor.document().cursor) == editorapp.Position{ row: 2, column: 2 }
	open_command_palette(mut editor, 'Go Forward')
	send(mut editor, enter, 0, '')
	assert editor.document().path == os.real_path(south) && editor.document().cursor == south_offset

	open_command_palette(mut editor, 'Go Back')
	send(mut editor, enter, 0, '')
	send(mut editor, `l`, control, '')
	send(mut editor, 0, 0, '4')
	send(mut editor, enter, 0, '')
	open_command_palette(mut editor, 'Go Forward')
	send(mut editor, enter, 0, '')
	assert editor.status == 'No later location available.'
	assert editor.document().position(editor.document().cursor).row == 3

	editor.open_path(south.clone())!
	editor.open_path(east.clone())!
	next_tab(mut editor)
	assert editor.document().path == os.real_path(south)
	send(mut editor, `w`, control, '')
	open_command_palette(mut editor, 'Go Back')
	send(mut editor, enter, 0, '')
	assert editor.document().path == os.real_path(south) && editor.document().cursor == south_offset
	open_command_palette(mut editor, 'Go Forward')
	send(mut editor, enter, 0, '')
	assert editor.document().path == os.real_path(north)
	assert editor.document().position(editor.document().cursor) == editorapp.Position{ row: 3, column: 0 }
	assert editor.document().is_dirty()
	println('editor integration: navigation history follows edited text and tab moves, branches on new jumps, and revisits a closed file')
	check_search_viewport()!
	check_selection_search_viewport()!
	check_selection_history_viewport()!
	check_cancel_picker_viewport(root)!
	check_focus_and_resize_preserve_viewport()!
	check_navigation_restores_viewport()!
	check_navigation_records_view_only_jumps()!
	check_navigation_viewport_follows_edits()!
	check_navigation_records_reopened_tabs(root)!
}

fn check_navigation_records_reopened_tabs(root &string) ! {
	source := os.join_path(*root, 'reopen-history-source.txt')
	target := os.join_path(*root, 'reopen-history-target.txt')
	os.write_file(source, 'north\nsouth\n')!
	os.write_file(target, 'target')!
	mut editor := editorui.new_editor(editorapp.open_document(source.clone())!, platform.headless(480, 359)!, 480, 359)!
	control := platform.mod_control
	shift := platform.mod_shift
	history := control | platform.mod_alt
	enter := platform.key_enter

	editor.open_path(target.clone())!
	send(mut editor, `a`, control, '')
	send(mut editor, `w`, control, '')
	send(mut editor, platform.key_down, 0, '')
	send(mut editor, platform.key_end, shift, '')
	assert editor.document().selected_text() == 'south'
	send(mut editor, `t`, control | shift, '')
	assert editor.document().path == os.real_path(target) && editor.document().selected_text() == 'target'
	send(mut editor, `[`, history, '')
	assert editor.document().path == os.real_path(source) && editor.document().selected_text() == 'south'
	send(mut editor, `]`, history, '')
	assert editor.document().path == os.real_path(target) && editor.document().selected_text() == 'target'

	send(mut editor, `w`, control, '')
	editor.open_path(target.clone())!
	send(mut editor, platform.key_home, control, '')
	previous_tab(mut editor)
	send(mut editor, platform.key_home, 0, '')
	send(mut editor, platform.key_right, shift, '')
	assert editor.document().path == os.real_path(source) && editor.document().selected_text() == 's'
	open_command_palette(mut editor, 'Recently Closed Tabs')
	send(mut editor, enter, 0, '')
	send(mut editor, enter, 0, '')
	assert editor.prompt == .none && editor.document().path == os.real_path(target)
	send(mut editor, `[`, history, '')
	assert editor.document().path == os.real_path(source) && editor.document().selected_text() == 's'
	send(mut editor, `]`, history, '')
	assert editor.document().path == os.real_path(target) && !editor.document().has_selection()
	println('editor integration: reopening a tab records Back and Forward locations from the shortcut and picker')
}

fn navigation_view_checksum(mut editor editorui.Editor, width int, height int) !u64 {
	editor.frame()!
	editor.window.fill_rect(platform.Rect{ x: 0, y: height - 32, width: width, height: 32 }, platform.Color{})!
	mask_tab_bar(mut editor)!
	return editor.window.pixel_checksum()
}

fn navigation_view_editor(width int, height int) !editorui.Editor {
	mut lines := []string{cap: 60}
	long_text := '0123456789abcdef'.repeat(20)
	for row in 1 .. 61 { lines << 'row ${row} ${long_text}' }
	return editorui.new_editor(editorapp.new_document(lines.join('\n'))!, platform.headless(width, height)!, width, height)
}

fn check_selection_history_viewport() ! {
	width := 640
	height := 359
	mut editor := navigation_view_editor(width, height)!
	send(mut editor, platform.key_right, platform.mod_shift, '')
	assert editor.document().selected_text() == 'r'
	scroll := platform.Event{ kind: .scroll, x: 480, y: 224, wheel_x: 4, wheel_y: 8 }
	for redo in [false, true] {
		command := if redo { 'Redo Selection' } else { 'Undo Selection' }
		expected_cursor := if redo { 1 } else { 0 }
		editor.frame()!
		editor.handle_event(&scroll)!
		before := navigation_view_checksum(mut editor, width, height)!
		open_command_palette(mut editor, command.clone())
		send(mut editor, platform.key_enter, 0, '')
		assert editor.document().cursor == expected_cursor && editor.document().anchor == 0
		assert navigation_view_checksum(mut editor, width, height)! != before

		// Repeating the command at the end of the history only reports status.
		editor.handle_event(&scroll)!
		scrolled := navigation_view_checksum(mut editor, width, height)!
		open_command_palette(mut editor, command.clone())
		send(mut editor, platform.key_enter, 0, '')
		assert editor.status == if redo { 'No later selection.' } else { 'No earlier selection.' }
		assert editor.document().cursor == expected_cursor && editor.document().anchor == 0
		assert navigation_view_checksum(mut editor, width, height)! == scrolled
	}
	println('editor integration: exhausted selection history preserves manual scrolling')
}

fn check_selection_search_viewport() ! {
	width := 640
	height := 359
	control := platform.mod_control
	occurrence := control | platform.mod_alt
	mut editor := navigation_view_editor(width, height)!
	for _ in 0 .. 6 { send(mut editor, platform.key_right, platform.mod_shift, '') }
	assert editor.document().selected_text() == 'row 1 '
	origin := navigation_view_checksum(mut editor, width, height)!
	editor.handle_event(&platform.Event{ kind: .scroll, x: 480, y: 224, wheel_x: 4, wheel_y: 8 })!
	scrolled := navigation_view_checksum(mut editor, width, height)!
	assert scrolled != origin

	send(mut editor, `e`, control, '')
	assert navigation_view_checksum(mut editor, width, height)! == scrolled
	for modifiers in [occurrence, occurrence | platform.mod_shift] {
		send(mut editor, `g`, modifiers, '')
		assert editor.status.contains('No other occurrence')
		assert editor.document().selected_text() == 'row 1 ' && editor.document().anchor == 0
		assert navigation_view_checksum(mut editor, width, height)! == scrolled
	}
	// Find Next can still use the seeded query and wrap to the original match.
	send(mut editor, `g`, find_step_modifier, '')
	assert editor.prompt == .none && editor.document().selected_text() == 'row 1 '
	assert navigation_view_checksum(mut editor, width, height)! != scrolled
	println('editor integration: setting the Find query and missing selection occurrences preserve scrolling')
}

fn check_search_viewport() ! {
	width := 640
	height := 359
	control := platform.mod_control
	scroll := platform.Event{ kind: .scroll, x: 480, y: 224, wheel_x: 4, wheel_y: 8 }
	for key in [`f`, `h`] {
		mut editor := navigation_view_editor(width, height)!
		// Start on an empty line so Find has no word to select.
		send(mut editor, platform.key_enter, 0, '')
		send(mut editor, platform.key_home, control, '')
		origin := navigation_view_checksum(mut editor, width, height)!
		editor.handle_event(&scroll)!
		scrolled := navigation_view_checksum(mut editor, width, height)!
		assert scrolled != origin
		if key == `f` {
			send(mut editor, `g`, find_step_modifier, '')
			assert editor.prompt == .find
			editor.frame()!
			send(mut editor, platform.key_escape, 0, '')
			assert navigation_view_checksum(mut editor, width, height)! == scrolled
		}
		send(mut editor, u64(key), control, '')
		assert editor.prompt in [.find, .replace_query]
		send(mut editor, 0, 0, 'missing')
		if editor.prompt == .replace_query {
			send(mut editor, platform.key_enter, 0, '')
			assert editor.prompt == .replace_value
		}
		if key == `h` {
			$if macos { send(mut editor, platform.key_tab, 0, '') }
			send(mut editor, 0, 0, 'replacement')
			revision := editor.document().revision()
			for modifiers in [u32(0), control] {
				send(mut editor, platform.key_enter, modifiers, '')
				assert editor.document().revision() == revision && editor.document().cursor == 0
				editor.frame()!
			}
		}
		editor.frame()!
		send(mut editor, platform.key_escape, 0, '')
		assert editor.prompt == .none && editor.document().cursor == 0
		assert navigation_view_checksum(mut editor, width, height)! == scrolled

		if key == `f` {
			// The modal prompt only remembers a query after Enter.
			$if !macos {
				send(mut editor, `f`, control, '')
				send(mut editor, 0, 0, 'missing')
				confirm_find(mut editor)
				assert navigation_view_checksum(mut editor, width, height)! == scrolled
			}
			for shift in [u32(0), platform.mod_shift] {
				send(mut editor, `g`, find_step_modifier | shift, '')
				assert editor.status.contains('No matches') && editor.document().cursor == 0
				assert navigation_view_checksum(mut editor, width, height)! == scrolled
				send(mut editor, 0xffc0, shift, '') // F3 and Shift+F3
				assert editor.status.contains('No matches') && editor.document().cursor == 0
				assert navigation_view_checksum(mut editor, width, height)! == scrolled
			}
		}

		// A real match above the viewport should still bring the caret back.
		send(mut editor, `f`, control, '')
		send(mut editor, 0, 0, 'row 1 ')
		confirm_find(mut editor)
		assert editor.document().selected_text() == 'row 1 '
		assert navigation_view_checksum(mut editor, width, height)! != scrolled
	}
	// Compare an identical Replace All with simply dismissing the same prompt.
	mut dismissed := u64(0)
	for submit in [false, true] {
		mut editor := navigation_view_editor(width, height)!
		send(mut editor, `f`, control, '')
		send(mut editor, 0, 0, 'row 1 ')
		confirm_find(mut editor)
		assert editor.document().selected_text() == 'row 1 '
		send(mut editor, `h`, control, '')
		confirm_replace_query(mut editor)
		send(mut editor, 0, 0, 'row 1 ')
		editor.frame()!
		editor.handle_event(&scroll)!
		if submit {
			revision := editor.document().revision()
			send(mut editor, platform.key_enter, control, '')
			assert editor.document().revision() == revision
		}
		send(mut editor, platform.key_escape, 0, '')
		view := navigation_view_checksum(mut editor, width, height)!
		if submit { assert view == dismissed }
		dismissed = view
	}
	println('editor integration: unmatched Find and Replace preserve manual scrolling')
}

fn check_cancel_picker_viewport(root &string) ! {
	project := os.join_path(*root, 'picker-viewport')
	os.mkdir_all(project)!
	path := os.join_path(project, 'rust.txt')
	width := 640
	height := 359
	for picker in [editorui.PromptKind.open, .file_picker, .language_selector] {
		if picker == .language_selector {
			$if !macos { continue }
		}
		mut editor := navigation_view_editor(width, height)!
		if picker == .file_picker {
			os.write_file(path, editor.document().text())!
			editor.open_path(path.clone())!
		}
		send(mut editor, platform.key_right, platform.mod_shift, '')
		origin := navigation_view_checksum(mut editor, width, height)!
		editor.handle_event(&platform.Event{ kind: .scroll, x: 480, y: 224, wheel_x: 4, wheel_y: 8 })!
		scrolled := navigation_view_checksum(mut editor, width, height)!
		assert scrolled != origin
		if picker == .language_selector {
			open_command_palette(mut editor, 'Toggle Language Selector')
			send(mut editor, platform.key_enter, 0, '')
		} else {
			send(mut editor, `p`, platform.mod_control, '')
		}
		assert editor.prompt == picker
		send(mut editor, 0, 0, 'rust')
		editor.frame()!
		send(mut editor, platform.key_escape, 0, '')
		assert editor.prompt == .none && editor.document().selected_text() == 'r'
		assert navigation_view_checksum(mut editor, width, height)! == scrolled
	}
	println('editor integration: canceling pickers preserves manual scrolling and selection')
}

fn check_focus_and_resize_preserve_viewport() ! {
	width := 480
	height := 359
	for scroll in [
		platform.Event{ kind: .scroll, x: 200, y: 224, wheel_x: 8 },
		platform.Event{ kind: .scroll, x: 200, y: 224, wheel_y: 8 },
	] {
		mut editor := navigation_view_editor(width, height)!
		origin := navigation_view_checksum(mut editor, width, height)!
		editor.handle_event(&scroll)!
		scrolled := navigation_view_checksum(mut editor, width, height)!
		assert scrolled != origin
		editor.handle_event(&platform.Event{ kind: .resize, width: width + 80, height: height + 60 })!
		editor.frame()!
		editor.handle_event(&platform.Event{ kind: .resize, width: width, height: height })!
		assert navigation_view_checksum(mut editor, width, height)! == scrolled
		editor.handle_event(&platform.Event{ kind: .focus, focused: false })!
		editor.frame()!
		editor.handle_event(&platform.Event{ kind: .focus, focused: true })!
		assert navigation_view_checksum(mut editor, width, height)! == scrolled
		assert editor.document().cursor == 0
		$if macos {
			send(mut editor, platform.key_tab, platform.mod_control, '')
			assert editor.prompt == .tab_switcher
			editor.handle_event(&platform.Event{ kind: .focus, focused: false })!
			editor.handle_event(&platform.Event{ kind: .focus, focused: true })!
			assert editor.prompt == .none
			assert navigation_view_checksum(mut editor, width, height)! == scrolled
		}
		send(mut editor, platform.key_right, 0, '')
		assert editor.document().cursor == 1
		assert navigation_view_checksum(mut editor, width, height)! != scrolled
	}
	// Shrinking a window should keep a previously visible caret on screen.
	mut editor := navigation_view_editor(width, height)!
	send(mut editor, platform.key_end, platform.mod_control, '')
	editor.frame()!
	editor.handle_event(&platform.Event{ kind: .resize, width: 360, height: 280 })!
	resized := navigation_view_checksum(mut editor, 360, 280)!
	send(mut editor, platform.key_left, 0, '')
	send(mut editor, platform.key_right, 0, '')
	assert navigation_view_checksum(mut editor, 360, 280)! == resized
	println('editor integration: focus and resize preserve manual scrolling and keep a visible caret in view')
}

fn check_navigation_restores_viewport() ! {
	width := 480
	height := 359
	mut editor := navigation_view_editor(width, height)!
	editor.go_to_location(editorapp.FileLocation{ line: 25, column: 1 })
	editor.frame()!
	cursor := editor.document().cursor
	scroll := platform.Event{ kind: .scroll, x: 200, y: 224, wheel_x: 2, wheel_y: 2 }
	editor.handle_event(&scroll)!
	before := navigation_view_checksum(mut editor, width, height)!
	open_command_palette(mut editor, 'Save Location')
	send(mut editor, platform.key_enter, 0, '')
	editor.handle_event(&scroll)!
	after := navigation_view_checksum(mut editor, width, height)!
	assert before != after && editor.document().cursor == cursor

	navigation := platform.mod_control | platform.mod_alt
	send(mut editor, `[`, navigation, '')
	assert editor.document().cursor == cursor && navigation_view_checksum(mut editor, width, height)! == before
	send(mut editor, `]`, navigation, '')
	assert editor.document().cursor == cursor && navigation_view_checksum(mut editor, width, height)! == after
	println('editor integration: navigation restores horizontal and vertical scrolling with an unchanged caret')
}

fn check_navigation_records_view_only_jumps() ! {
	width := 480
	height := 359
	mut editor := navigation_view_editor(width, height)!
	editor.go_to_location(editorapp.FileLocation{ line: 25, column: 1 })
	centered := navigation_view_checksum(mut editor, width, height)!
	cursor := editor.document().cursor
	navigation := platform.mod_control | platform.mod_alt
	for scroll in [platform.Event{ kind: .scroll, x: 200, y: 224, wheel_y: 2 },
		platform.Event{ kind: .scroll, x: 200, y: 224, wheel_x: 2 }] {
		editor.handle_event(&scroll)!
		before := navigation_view_checksum(mut editor, width, height)!
		assert before != centered && editor.document().cursor == cursor
		send(mut editor, `l`, platform.mod_control, '')
		send(mut editor, 0, 0, '25:1')
		send(mut editor, platform.key_enter, 0, '')
		assert editor.document().cursor == cursor && navigation_view_checksum(mut editor, width, height)! == centered
		send(mut editor, `[`, navigation, '')
		assert editor.document().cursor == cursor && navigation_view_checksum(mut editor, width, height)! == before
		send(mut editor, `]`, navigation, '')
		assert editor.document().cursor == cursor && navigation_view_checksum(mut editor, width, height)! == centered
	}

	send(mut editor, `l`, platform.mod_control, '')
	send(mut editor, 0, 0, '30')
	send(mut editor, platform.key_enter, 0, '')
	send(mut editor, `[`, navigation, '')
	assert editor.document().cursor == cursor
	send(mut editor, `l`, platform.mod_control, '')
	send(mut editor, 0, 0, '25:1')
	send(mut editor, platform.key_enter, 0, '')
	send(mut editor, `]`, navigation, '')
	assert editor.document().position(editor.document().cursor) == editorapp.Position{ row: 29, column: 0 }
	println('editor integration: viewport-only jumps are recorded and confirming an unchanged view preserves Forward')
}

fn check_navigation_viewport_follows_edits() ! {
	width := 480
	height := 359
	prefix := 'before\n'
	added := 'inserted line\n'
	wrapped := 'part '.repeat(100)
	text := prefix + wrapped + '\nafter\n'
	mut editor := editorui.new_editor(editorapp.new_document(text)!, platform.headless(width, height)!, width, height)!
	starts := editor.window.wrap_starts(&wrapped, editorui.default_editor_font_size, editor.wrap_width())!
	assert starts.len > 5
	navigation := platform.mod_control | platform.mod_alt
	send(mut editor, `z`, navigation, '')
	editor.go_to_location(editorapp.FileLocation{ line: 2, column: u32(starts[3]) + 1 })
	open_command_palette(mut editor, 'Scroll Caret to Top')
	send(mut editor, platform.key_enter, 0, '')
	send(mut editor, platform.key_down, 0, '')
	assert editor.document().cursor == prefix.len + starts[4]
	editor.frame()!

	send(mut editor, `l`, platform.mod_control, '')
	send(mut editor, 0, 0, '1')
	send(mut editor, platform.key_enter, 0, '')
	send(mut editor, 0, 0, added.clone())
	send(mut editor, `[`, navigation, '')
	assert editor.document().cursor == added.len + prefix.len + starts[4]
	editor.frame()!
	editor.handle_event(&platform.Event{ kind: .mouse_down, x: editor.text_left() + 1, y: 118, button: 1 })!
	editor.handle_event(&platform.Event{ kind: .mouse_up, x: editor.text_left() + 1, y: 118, button: 1 })!
	assert editor.document().cursor == added.len + prefix.len + starts[3]
	println('editor integration: navigation restores the same top wrapped row after edits above it')
}

fn check_navigation_reopens_files(root &string) ! {
	start := os.join_path(*root, 'reopen-history-start.txt')
	notes := os.join_path(*root, 'reopen-history-notes.txt')
	landing := os.join_path(*root, 'reopen-history-landing.txt')
	os.write_file(start, 'start\n')!
	os.write_file(notes, 'start\ncafé line\nthird line')!
	os.write_file(landing, 'landing\n')!
	mut editor := editorui.new_editor(editorapp.open_document(start.clone())!, platform.headless(480, 359)!, 480, 359)!
	control := platform.mod_control
	switch_back := control | platform.mod_shift
	history := control | platform.mod_alt
	editor.open_path(notes + ':2:4')!
	send(mut editor, `l`, control, '')
	send(mut editor, 0, 0, '3:11')
	send(mut editor, platform.key_enter, platform.mod_shift, '')
	open_command_palette(mut editor, 'Scroll Caret to Top')
	send(mut editor, platform.key_enter, 0, '')
	editor.open_path(landing.clone())!
	previous_tab(mut editor)
	assert editor.document().path == os.real_path(notes)
	send(mut editor, `w`, control, '')
	os.write_file(notes, 'start\ncafé line\nz')!

	send(mut editor, `[`, history, '')
	assert editor.document().path == os.real_path(notes) && editor.document().text() == 'start\ncafé line\nz'
	assert editor.document().position(editor.document().cursor) == editorapp.Position{ row: 2, column: 1 }
	assert editor.document().position(editor.document().anchor) == editorapp.Position{ row: 1, column: 3 }
	assert editor.document().selected_text() == 'é line\nz'
	editor.frame()!
	editor.handle_event(&platform.Event{ kind: .mouse_down, x: editor.text_left() + 1, y: 118, button: 1 })!
	editor.handle_event(&platform.Event{ kind: .mouse_up, x: editor.text_left() + 1, y: 118, button: 1 })!
	assert editor.document().cursor == editor.document().line_start(2)
	send(mut editor, platform.key_home, control, '')
	send(mut editor, 0, 0, 'added\n')
	send(mut editor, `[`, history, '')
	assert editor.document().position(editor.document().cursor) == editorapp.Position{ row: 2, column: 3 }
	send(mut editor, `]`, history, '')
	assert editor.document().position(editor.document().cursor) == editorapp.Position{ row: 1, column: 0 }

	previous_tab(mut editor)
	assert editor.document().path == os.real_path(landing)
	send(mut editor, `w`, control, '')
	os.write_file(landing, 'updated landing\n')!
	send(mut editor, `]`, history, '')
	assert editor.document().path == os.real_path(landing) && editor.document().text() == 'updated landing\n'

	previous_tab(mut editor)
	assert editor.document().path == os.real_path(notes)
	send(mut editor, `w`, control, '')
	assert editor.prompt == .confirm_discard
	send(mut editor, `d`, 0, '')
	os.rm(notes)!
	send(mut editor, `[`, history, '')
	assert editor.document().path == os.real_path(start) && !os.exists(notes)
	println('editor integration: closed navigation restores the viewport, clamps and reanchors positions, and skips missing files')
	check_navigation_reopens_tab_settings(root)!
}

fn check_navigation_reopens_tab_settings(root &string) ! {
	width := 480
	height := 359
	notes := os.join_path(*root, 'reopen-wrap-notes.txt')
	landing := os.join_path(*root, 'reopen-wrap-landing.txt')
	prefix := 'before\n'
	wrapped := 'part '.repeat(100)
	os.write_file(notes, prefix + wrapped + '\nafter\n')!
	os.write_file(landing, 'landing\n')!
	mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(width, height)!, width, height)!
	control := platform.mod_control
	history := control | platform.mod_alt
	editor.open_path(notes.clone())!
	send(mut editor, `z`, history, '')
	open_command_palette(mut editor, 'Toggle Line Numbers')
	send(mut editor, platform.key_enter, 0, '')
	// Wrapping leaves room for the 8-point scrollbar and two points for the
	// caret at the wrap edge.
	starts := editor.window.wrap_starts(&wrapped, editorui.default_editor_font_size, editor.wrap_width())!
	assert starts.len > 4
	editor.go_to_location(editorapp.FileLocation{ line: 2, column: u32(starts[3]) + 1 })
	open_command_palette(mut editor, 'Scroll Caret to Top')
	send(mut editor, platform.key_enter, 0, '')
	send(mut editor, platform.key_down, 0, '')
	assert editor.document().cursor == prefix.len + starts[4]
	editor.frame()!
	editor.open_path(landing.clone())!
	previous_tab(mut editor)
	assert editor.document().path == os.real_path(notes)
	send(mut editor, `w`, control, '')
	assert editor.document().path == os.real_path(landing)

	send(mut editor, `[`, history, '')
	assert editor.document().path == os.real_path(notes) && editor.document().cursor == prefix.len + starts[4]
	editor.frame()!
	editor.handle_event(&platform.Event{ kind: .mouse_down, x: 13, y: 118, button: 1 })!
	editor.handle_event(&platform.Event{ kind: .mouse_up, x: 13, y: 118, button: 1 })!
	assert editor.document().cursor == prefix.len + starts[3] && !editor.document().has_selection()
	println('editor integration: Go Back reopens a wrapped tab with its hidden gutter and saved display row')
}

fn check_saved_navigation_location() ! {
	mut editor := editorui.new_editor(editorapp.new_document('first\ncafé\nlast\n')!, platform.headless(480, 359)!, 480, 359)!
	navigation := platform.mod_control | platform.mod_alt
	editor.go_to_location(editorapp.FileLocation{ line: 2, column: 3 })
	send(mut editor, platform.key_left, platform.mod_shift, '')
	saved := editor.document().cursor
	anchor := editor.document().anchor
	revision := editor.document().revision()
	was_dirty := editor.document().is_dirty()
	for _ in 0 .. 2 {
		open_command_palette(mut editor, 'Save Location')
		send(mut editor, platform.key_enter, 0, '')
		assert editor.status == 'Location saved to navigation history.'
	}
	send(mut editor, `[`, navigation, '')
	assert editor.document().cursor == saved && editor.document().anchor == anchor
	assert editor.status == 'No earlier location available.'
	send(mut editor, `l`, platform.mod_control, '')
	send(mut editor, `[`, navigation, '\x1b')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.prompt == .none && editor.document().cursor == saved

	send(mut editor, platform.key_end, 0, '')
	later := editor.document().cursor
	assert later > saved
	send(mut editor, `[`, navigation, '')
	assert editor.document().cursor == saved && editor.document().anchor == anchor
	open_command_palette(mut editor, 'Save Location')
	send(mut editor, platform.key_enter, 0, '')
	send(mut editor, `]`, navigation, '')
	assert editor.document().cursor == later
	send(mut editor, `[`, navigation, '')
	assert editor.document().cursor == saved && editor.document().anchor == anchor
	assert editor.document().revision() == revision && editor.document().is_dirty() == was_dirty
	println('editor integration: saved selections survive a no-op navigation and work with Back and Forward shortcuts')
}

fn check_clear_navigation_history(root &string) ! {
	main_path := os.join_path(*root, 'clear-history-main.txt')
	other := os.join_path(*root, 'clear-history-open.txt')
	closed := os.join_path(*root, 'clear-history-closed.txt')
	os.write_file(main_path, 'first\nsecond\nthird\n')!
	os.write_file(other, 'open tab')!
	os.write_file(closed, 'closed tab')!
	mut editor := editorui.new_editor(editorapp.open_document(main_path.clone())!, platform.headless(480, 359)!, 480, 359)!
	enter := platform.key_enter
	control := platform.mod_control
	history := control | platform.mod_alt
	editor.open_path(other.clone())!
	editor.open_path(closed.clone())!
	open_command_palette(mut editor, 'Save Location')
	send(mut editor, enter, 0, '')
	send(mut editor, `w`, control, '')
	editor.open_path(main_path.clone())!
	for location in ['2', '3'] {
		send(mut editor, `l`, control, '')
		send(mut editor, 0, 0, location.clone())
		send(mut editor, enter, 0, '')
	}
	send(mut editor, `[`, history, '')
	assert editor.document().position(editor.document().cursor).row == 1
	open_command_palette(mut editor, 'Toggle Bookmark')
	send(mut editor, enter, 0, '')
	send(mut editor, 0, 0, 'unsaved ')

	open_command_palette(mut editor, 'Clear Navigation History')
	send(mut editor, enter, 0, '')
	assert editor.prompt == .confirm_clear_navigation_history
	editor.frame()!
	send(mut editor, enter, 0, '')
	send(mut editor, `y`, control, '')
	assert editor.prompt == .confirm_clear_navigation_history
	send(mut editor, platform.key_escape, 0, '')
	send(mut editor, `]`, history, '')
	assert editor.document().position(editor.document().cursor).row == 2
	send(mut editor, `[`, history, '')
	assert editor.document().position(editor.document().cursor).row == 1
	send(mut editor, platform.key_right, platform.mod_shift, '')
	assert editor.document().has_selection()
	cursor := editor.document().cursor
	anchor := editor.document().anchor
	revision := editor.document().revision()

	open_command_palette(mut editor, 'Clear Navigation History')
	send(mut editor, enter, 0, '')
	send(mut editor, `y`, 0, '')
	assert editor.prompt == .none && editor.status == 'Navigation history cleared.'
	assert editor.document().path == os.real_path(main_path)
	assert editor.document().text() == 'first\nunsaved second\nthird\n'
	assert editor.document().revision() == revision && editor.document().is_dirty()
	assert editor.document().cursor == cursor && editor.document().anchor == anchor
	assert editor.document().bookmark_rows() == [1]
	assert os.read_file(closed)! == 'closed tab'

	send(mut editor, `[`, history, '')
	assert editor.status == 'No earlier location available.'
	send(mut editor, `]`, history, '')
	assert editor.status == 'No later location available.'
	open_command_palette(mut editor, 'Recently Opened Files')
	send(mut editor, enter, 0, '')
	send(mut editor, enter, 0, '')
	assert editor.prompt == .recent_file_picker
	send(mut editor, platform.key_escape, 0, '')
	send(mut editor, `t`, control | platform.mod_shift, '')
	assert editor.status == 'No closed file tabs to reopen.'
	open_command_palette(mut editor, 'Clear Navigation History')
	send(mut editor, enter, 0, '')
	assert editor.prompt == .none && editor.status == 'Navigation history is already empty.'

	next_tab(mut editor)
	assert editor.document().path == os.real_path(other) && editor.document().text() == 'open tab'
	editor.open_path(main_path.clone())!
	send(mut editor, `[`, history, '')
	assert editor.document().path == os.real_path(other)
	println('editor integration: clearing navigation history requires confirmation, preserves open editor state, and allows new history')
}

fn check_bookmark_commands() ! {
	text := 'first\ncafé\nthird\nlast\n'
	mut editor := editorui.new_editor(editorapp.new_document(text.clone())!, platform.headless(480, 359)!, 480, 359)!
	open_command_palette(mut editor, 'Go to Next Bookmark')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.status == 'No bookmarks in this tab.' && editor.document().cursor == 0
	editor.go_to_location(editorapp.FileLocation{ line: 2, column: 2 })
	editor.frame()!
	before := editor.window.pixel_checksum()!
	revision := editor.document().revision()
	open_command_palette(mut editor, 'Toggle Bookmark')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.status == 'Bookmark added.'
	send(mut editor, platform.key_escape, 0, '')
	editor.frame()!
	assert editor.window.pixel_checksum()! != before
	editor.go_to_location(editorapp.FileLocation{ line: 4, column: 2 })
	open_command_palette(mut editor, 'Toggle Bookmark')
	send(mut editor, platform.key_enter, 0, '')
	open_command_palette(mut editor, 'Go to Next Bookmark')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.document().position(editor.document().cursor) == editorapp.Position{ row: 1, column: 0 }
	open_command_palette(mut editor, 'Go to Previous Bookmark')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.document().position(editor.document().cursor) == editorapp.Position{ row: 3, column: 0 }
	open_command_palette(mut editor, 'Toggle Bookmark')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.status == 'Bookmark removed.' && editor.document().bookmark_rows() == [1]
	assert editor.document().revision() == revision && editor.document().text() == text
	println('editor integration: bookmark commands draw a gutter marker and wrap in both directions without editing')
}

fn check_bookmark_picker(root &string) ! {
	path := os.join_path(*root, 'north-notes.txt')
	peer := os.join_path(*root, 'south-notes.txt')
	os.write_file(path, 'start\nsecond\nfinish\n')!
	os.write_file(peer, 'another file\nviolet\n')!
	mut editor := editorui.new_editor(editorapp.open_document(path.clone())!, platform.headless(480, 359)!, 480, 359)!
	enter := platform.key_enter
	open_command_palette(mut editor, 'View Bookmarks')
	send(mut editor, enter, 0, '')
	assert editor.prompt == .bookmark_picker
	send(mut editor, enter, 0, '')
	assert editor.prompt == .bookmark_picker && editor.document().cursor == 0
	send(mut editor, platform.key_escape, 0, '')

	open_command_palette(mut editor, 'Toggle Bookmark')
	send(mut editor, enter, 0, '')
	editor.go_to_location(editorapp.FileLocation{ line: 3, column: 1 })
	open_command_palette(mut editor, 'Toggle Bookmark')
	send(mut editor, enter, 0, '')
	editor.open_path(peer.clone())!
	editor.go_to_location(editorapp.FileLocation{ line: 2, column: 1 })
	open_command_palette(mut editor, 'Toggle Bookmark')
	send(mut editor, enter, 0, '')
	editor.open_path(path.clone())!

	open_command_palette(mut editor, 'View Bookmarks')
	send(mut editor, enter, 0, '')
	send(mut editor, 0, 0, 'unmatched')
	send(mut editor, enter, 0, '')
	assert editor.prompt == .bookmark_picker && editor.document().path == os.real_path(path)
	send(mut editor, `a`, platform.mod_control, '')
	send(mut editor, 0, 0, 'violet')
	editor.frame()!
	send(mut editor, enter, 0, '')
	assert editor.prompt == .none && editor.document().path == os.real_path(peer)
	assert editor.document().position(editor.document().cursor) == editorapp.Position{ row: 1, column: 0 }

	open_command_palette(mut editor, 'View Bookmarks')
	send(mut editor, enter, 0, '')
	send(mut editor, 0, 0, 'north-notes.txt')
	send(mut editor, platform.key_down, 0, '')
	send(mut editor, enter, 0, '')
	assert editor.prompt == .none && editor.document().path == os.real_path(path)
	assert editor.document().position(editor.document().cursor) == editorapp.Position{ row: 2, column: 0 }

	open_command_palette(mut editor, 'View Bookmarks')
	send(mut editor, enter, 0, '')
	send(mut editor, 0, 0, 'violet')
	editor.handle_event(&platform.Event{ kind: .mouse_down, x: 90, y: 182, button: 1 })!
	assert editor.prompt == .none && editor.document().path == os.real_path(peer)
	assert editor.document().position(editor.document().cursor) == editorapp.Position{ row: 1, column: 0 }
	assert !editor.document().is_dirty()
	open_command_palette(mut editor, 'Go Back')
	send(mut editor, enter, 0, '')
	assert editor.document().path == os.real_path(path) && editor.document().position(editor.document().cursor).row == 2
	println('editor integration: the bookmark picker filters by path and preview and jumps across tabs by keyboard or mouse')
	$if macos { check_bookmark_picker_keeps_preview(root)! }
}

fn check_bookmark_picker_keeps_preview(root &string) ! {
	project := os.join_path(*root, 'bookmark preview')
	os.mkdir_all(project)!
	first := os.join_path(project, 'a.txt')
	second := os.join_path(project, 'b.txt')
	os.write_file(first, 'first\nmarked text\nlast')!
	os.write_file(second, 'another file')!
	mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(760, 429)!, 760, 429)!
	enter := platform.key_enter
	control := platform.mod_control
	label := 'first checkpoint'
	editor.open_path(project.clone())!
	editor.open_path(first + ':2:1')!
	open_command_palette(mut editor, 'Toggle Bookmark With Label')
	send(mut editor, enter, 0, '')
	send(mut editor, 0, 0, label.clone())
	send(mut editor, enter, 0, '')
	send(mut editor, platform.key_home, control, '')
	send(mut editor, `w`, control, '')
	click_project_file(mut editor, 0, 1)!
	assert editor.document().path == os.real_path(first) && editor.document().cursor == 0
	send(mut editor, `1`, platform.mod_super, '')
	assert editor.document().path.len == 0
	open_command_palette(mut editor, 'View Bookmarks')
	send(mut editor, enter, 0, '')
	send(mut editor, 0, 0, label.clone())
	send(mut editor, enter, 0, '')
	assert editor.prompt == .none && editor.document().path == os.real_path(first)
	assert editor.document().cursor == editor.document().line_start(1)
	click_project_file(mut editor, 1, 1)!
	assert editor.document().path == os.real_path(second)
	send(mut editor, `2`, platform.mod_super, '')
	assert editor.document().path == os.real_path(first)
	assert (editor.document().bookmark_label_at_caret() or { panic('Expected a bookmark label') }) == label
	send(mut editor, `3`, platform.mod_super, '')
	assert editor.document().path == os.real_path(second)
	println('editor integration: choosing a bookmark keeps the preview and jumps to the marked line')
}

fn check_bookmark_labels() ! {
	mut editor := editorui.new_editor(editorapp.new_document('first\nsecond\n')!, platform.headless(480, 359)!, 480, 359)!
	enter := platform.key_enter
	editor.go_to_location(editorapp.FileLocation{ line: 2, column: 3 })
	cursor := editor.document().cursor
	revision := editor.document().revision()
	open_command_palette(mut editor, 'Edit Bookmark Label')
	send(mut editor, enter, 0, '')
	assert editor.status == 'No bookmark on this line.'

	open_command_palette(mut editor, 'Toggle Bookmark With Label')
	send(mut editor, enter, 0, '')
	assert editor.prompt == .bookmark_label
	send(mut editor, 0, 0, 'discarded')
	send(mut editor, platform.key_escape, 0, '')
	assert editor.document().bookmark_rows().len == 0

	open_command_palette(mut editor, 'Toggle Bookmark With Label')
	send(mut editor, enter, 0, '')
	send(mut editor, 0, 0, '  Résumé  ')
	send(mut editor, enter, 0, '')
	assert editor.status == 'Bookmark added.' && editor.document().cursor == cursor
	assert (editor.document().bookmark_label_at_caret() or { panic('Expected a bookmark') }) == 'Résumé'

	open_command_palette(mut editor, 'Edit Bookmark Label')
	send(mut editor, enter, 0, '')
	send(mut editor, platform.key_end, 0, '')
	send(mut editor, 0, 0, ' checkpoint')
	send(mut editor, enter, 0, '')
	assert editor.status == 'Bookmark label updated.'
	assert (editor.document().bookmark_label_at_caret() or { panic('Expected a bookmark') }) == 'Résumé checkpoint'
	editor.go_to_location(editorapp.FileLocation{ line: 1 })
	open_command_palette(mut editor, 'View Bookmarks')
	send(mut editor, enter, 0, '')
	send(mut editor, 0, 0, 'Résumé checkpoint')
	editor.frame()!
	send(mut editor, enter, 0, '')
	assert editor.prompt == .none && editor.document().cursor == editor.document().line_start(1)

	open_command_palette(mut editor, 'Edit Bookmark Label')
	send(mut editor, enter, 0, '')
	send(mut editor, platform.key_backspace, 0, '')
	send(mut editor, enter, 0, '')
	assert editor.document().bookmark_rows() == [1]
	open_command_palette(mut editor, 'View Bookmarks')
	send(mut editor, enter, 0, '')
	send(mut editor, 0, 0, 'checkpoint')
	send(mut editor, enter, 0, '')
	assert editor.prompt == .bookmark_picker
	send(mut editor, platform.key_escape, 0, '')

	open_command_palette(mut editor, 'Toggle Bookmark With Label')
	send(mut editor, enter, 0, '')
	assert editor.prompt == .none && editor.status == 'Bookmark removed.'
	assert editor.document().bookmark_rows().len == 0 && editor.document().revision() == revision
	println('editor integration: bookmark labels can be canceled, added, edited, searched, cleared, and toggled without editing text')
}

fn check_scroll_caret_commands() ! {
	width := 480
	height := 359
	mut lines := []string{cap: 60}
	for row in 1 .. 61 { lines << 'row ${row}' }
	text := lines.join('\n') + '\n'
	mut editor := editorui.new_editor(editorapp.new_document(text.clone())!, platform.headless(width, height)!, width, height)!

	rows := editor.visible_row_count()
	revision := editor.document().revision()
	was_dirty := editor.document().is_dirty()
	for command, offset in {
		'Scroll Caret to Top': 0
		'Scroll Caret to Center': rows / 2
		'Scroll Caret to Bottom': rows - 1
	} {
		editor.go_to_location(editorapp.FileLocation{ line: 30, column: 7 })
		send(mut editor, platform.key_home, platform.mod_shift, '')
		cursor := editor.document().cursor
		anchor := editor.document().anchor
		editor.handle_event(&platform.Event{ kind: .scroll, x: 120, y: 134, wheel_y: 12 })!
		open_command_palette(mut editor, command.clone())
		send(mut editor, platform.key_enter, 0, '')
		assert editor.prompt == .none && editor.document().cursor == cursor && editor.document().anchor == anchor
		assert editor.document().revision() == revision && editor.document().is_dirty() == was_dirty
		editor.frame()!
		editor.handle_event(&platform.Event{ kind: .mouse_down, x: 40, y: 119, button: 1 })!
		assert editor.document().selected_text() == 'row ${30 - offset}\n'
		editor.handle_event(&platform.Event{ kind: .mouse_up, button: 1 })!
	}
	println('editor integration: scroll commands place the caret on the requested display row while preserving selection')
}

fn check_scroll_caret_at_wrap_boundary() ! {
	width := 260
	height := 319
	before := 'before\n'
	wrapped := 'part '.repeat(60)
	text := before + wrapped + '\nafter\n'
	mut editor := editorui.new_editor(editorapp.new_document(text.clone())!, platform.headless(width, height)!, width, height)!
	starts := editor.window.wrap_starts(&wrapped, editorui.default_editor_font_size, editor.wrap_width())!
	assert starts.len > 4
	send(mut editor, `z`, platform.mod_control | platform.mod_alt, '')
	editor.go_to_location(editorapp.FileLocation{ line: 2, column: u32(starts[3]) + 1 })
	send(mut editor, platform.key_end, platform.mod_shift, '')
	assert editor.document().cursor == before.len + starts[4]
	assert editor.document().anchor == before.len + starts[3]
	open_command_palette(mut editor, 'Scroll Caret to Top')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.prompt == .none && editor.document().cursor == before.len + starts[4]
	editor.frame()!
	editor.handle_event(&platform.Event{ kind: .mouse_down, x: editor.text_left() + 1, y: 119, button: 1 })!
	editor.handle_event(&platform.Event{ kind: .mouse_up, x: editor.text_left() + 1, y: 119, button: 1 })!
	assert editor.document().cursor == before.len + starts[3]
	println('editor integration: scrolling to the caret keeps the correct side of a soft wrap boundary')
}

fn check_document_scrollbar() ! {
	width := 480
	height := 359
	mut lines := []string{cap: 60}
	for row in 1 .. 61 { lines << 'row ${row}' }
	text := lines.join('\n')
	mut editor := editorui.new_editor(editorapp.new_document(text.clone())!, platform.headless(width, height)!, width, height)!

	rows := editor.visible_row_count()
	revision := editor.document().revision()
	x := width - 4
	bottom := height - 41
	send(mut editor, platform.key_end, platform.mod_shift, '')
	assert editor.document().selected_text() == 'row 1'
	editor.frame()!
	editor.handle_event(&platform.Event{ kind: .mouse_down, button: 1, x: x, y: bottom })!
	editor.handle_event(&platform.Event{ kind: .mouse_up, button: 1, x: x, y: bottom })!
	assert editor.document().selected_text() == 'row 1'
	editor.frame()!
	editor.handle_event(&platform.Event{ kind: .mouse_down, button: 1, x: 40, y: 118 })!
	editor.handle_event(&platform.Event{ kind: .mouse_up, button: 1, x: 40, y: 118 })!
	assert editor.document().selected_text() == 'row ${rows}\n'

	send(mut editor, platform.key_home, platform.mod_control, '')
	send(mut editor, platform.key_end, platform.mod_shift, '')
	editor.frame()!
	editor.handle_event(&platform.Event{ kind: .mouse_down, button: 1, x: x, y: 116 })!
	editor.handle_event(&platform.Event{ kind: .mouse_move, x: x, y: bottom })!
	editor.handle_event(&platform.Event{ kind: .mouse_up, button: 1, x: x, y: bottom })!
	assert editor.document().selected_text() == 'row 1' && editor.document().revision() == revision
	editor.frame()!
	editor.handle_event(&platform.Event{ kind: .mouse_down, button: 1, x: 40, y: 118 })!
	editor.handle_event(&platform.Event{ kind: .mouse_up, button: 1, x: 40, y: 118 })!
	assert editor.document().selected_text() == 'row ${61 - rows}\n'

	// On the last page, Zed's thumb leaves room for scrolling past the end.
	editor.handle_event(&platform.Event{ kind: .mouse_down, button: 1, x: x, y: editor.vertical_thumb_middle()! })!
	editor.handle_event(&platform.Event{ kind: .mouse_move, x: x, y: 116 })!
	editor.handle_event(&platform.Event{ kind: .mouse_up, button: 1, x: x, y: 116 })!
	assert editor.document().selected_text() == 'row ${61 - rows}\n'
	editor.frame()!
	editor.handle_event(&platform.Event{ kind: .mouse_down, button: 1, x: 40, y: 118 })!
	editor.handle_event(&platform.Event{ kind: .mouse_up, button: 1, x: 40, y: 118 })!
	assert editor.document().selected_text() == 'row 1\n' && editor.document().text() == text

	editor.handle_event(&platform.Event{ kind: .scroll, x: 120, y: 124, wheel_y: 100 })!
	editor.frame()!
	assert editor.document().selected_text() == 'row 1\n' && editor.document().revision() == revision
	editor.handle_event(&platform.Event{ kind: .mouse_down, button: 1, x: 40, y: 118 })!
	editor.handle_event(&platform.Event{ kind: .mouse_up, button: 1, x: 40, y: 118 })!
	assert editor.document().selected_text() == 'row ${61 - rows}\n'

	editor.handle_event(&platform.Event{ kind: .scroll, x: 120, y: 124, wheel_y: -100 })!
	editor.frame()!
	editor.handle_event(&platform.Event{ kind: .mouse_down, button: 1, x: 40, y: 118 })!
	editor.handle_event(&platform.Event{ kind: .mouse_up, button: 1, x: 40, y: 118 })!
	assert editor.document().selected_text() == 'row 1\n'

	editor.go_to_location(editorapp.FileLocation{ line: 59 })
	open_command_palette(mut editor, 'Scroll Caret to Top')
	send(mut editor, platform.key_enter, 0, '')
	editor.frame()!
	caret_at_top := editor.window.pixel_checksum()!
	editor.handle_event(&platform.Event{ kind: .scroll, x: 120, y: 124, wheel_y: 1 })!
	editor.frame()!
	assert editor.window.pixel_checksum()! == caret_at_top
	editor.handle_event(&platform.Event{ kind: .scroll, x: 120, y: 124, wheel_y: -1 })!
	editor.frame()!
	editor.handle_event(&platform.Event{ kind: .mouse_down, button: 1, x: 40, y: 118 })!
	editor.handle_event(&platform.Event{ kind: .mouse_up, button: 1, x: 40, y: 118 })!
	assert editor.document().selected_text() == 'row 56\n'
	println('editor integration: the vertical wheel and scrollbar stay within the first and last pages')
}

fn check_vertical_wheel_on_short_document() ! {
	mut editor := editorui.new_editor(editorapp.new_document('first\nlast')!, platform.headless(260, 259)!, 260, 259)!
	editor.frame()!
	before := editor.window.pixel_checksum()!
	editor.handle_event(&platform.Event{ kind: .scroll, x: 120, y: 124, wheel_y: 1 })!
	editor.frame()!
	assert editor.window.pixel_checksum()! == before
}

fn check_wrapped_document_scrollbar() ! {
	width := 260
	height := 259
	text := 'part '.repeat(90)
	mut editor := editorui.new_editor(editorapp.new_document(text.clone())!, platform.headless(width, height)!, width, height)!
	send(mut editor, `z`, platform.mod_control | platform.mod_alt, '')
	send(mut editor, platform.key_right, platform.mod_shift, '')
	editor.frame()!
	starts := editor.window.wrap_starts(&text, editorui.default_editor_font_size, editor.wrap_width())!

	rows := editor.visible_row_count()
	x := width - 4
	bottom := height - 41
	editor.handle_event(&platform.Event{ kind: .mouse_down, button: 1, x: x, y: 116 })!
	editor.handle_event(&platform.Event{ kind: .mouse_move, x: x, y: bottom })!
	editor.handle_event(&platform.Event{ kind: .mouse_up, button: 1, x: x, y: bottom })!
	assert editor.document().selected_text() == 'p'
	editor.frame()!
	editor.handle_event(&platform.Event{ kind: .mouse_down, button: 1, x: editor.text_left() + 1, y: 118 })!
	editor.handle_event(&platform.Event{ kind: .mouse_up, button: 1, x: editor.text_left() + 1, y: 118 })!
	assert editor.document().cursor == starts[starts.len - rows]

	send(mut editor, platform.key_home, platform.mod_control, '')
	send(mut editor, platform.key_right, platform.mod_shift, '')
	editor.frame()!
	editor.handle_event(&platform.Event{ kind: .scroll, x: 120, y: 124, wheel_y: 100 })!
	editor.frame()!
	assert editor.document().selected_text() == 'p'
	editor.handle_event(&platform.Event{ kind: .mouse_down, button: 1, x: editor.text_left() + 1, y: 118 })!
	editor.handle_event(&platform.Event{ kind: .mouse_up, button: 1, x: editor.text_left() + 1, y: 118 })!
	assert editor.document().cursor == starts[starts.len - rows]
	println('editor integration: the vertical wheel and scrollbar reach the final page of a single wrapped line')
}

fn check_horizontal_scrollbar() ! {
	width := 260
	height := 259
	line := 'left' + '0123456789'.repeat(16) + 'right'
	mut editor := editorui.new_editor(editorapp.new_document(line.clone())!, platform.headless(width, height)!, width, height)!
	revision := editor.document().revision()
	bar_y := height - 32
	left := editor.text_left() + 4
	// Four points past the end of the horizontal track.
	right := editor.text_left() + editor.wrap_width() + 6
	send(mut editor, platform.key_right, platform.mod_shift, '')
	editor.frame()!
	editor.handle_event(&platform.Event{ kind: .mouse_down, button: 1, x: right - 8, y: bar_y })!
	editor.handle_event(&platform.Event{ kind: .mouse_up, button: 1, x: right - 8, y: bar_y })!
	assert editor.document().selected_text() == 'l'
	editor.frame()!
	editor.handle_event(&platform.Event{ kind: .mouse_down, button: 1, x: editor.text_left(), y: 118 })!
	editor.handle_event(&platform.Event{ kind: .mouse_up, button: 1, x: editor.text_left(), y: 118 })!
	page := editor.wrap_width() - 14
	assert editor.document().cursor == editor.window.hit_test(&line, editorui.default_editor_font_size, page)!

	send(mut editor, platform.key_home, platform.mod_control, '')
	send(mut editor, platform.key_right, platform.mod_shift, '')
	editor.frame()!
	editor.handle_event(&platform.Event{ kind: .mouse_down, button: 1, x: left, y: bar_y })!
	editor.handle_event(&platform.Event{ kind: .mouse_move, x: right, y: bar_y })!
	editor.handle_event(&platform.Event{ kind: .mouse_up, button: 1, x: right, y: bar_y })!
	assert editor.document().selected_text() == 'l' && editor.document().revision() == revision
	editor.frame()!
	editor.handle_event(&platform.Event{ kind: .mouse_down, button: 1, x: right - 8, y: 118 })!
	editor.handle_event(&platform.Event{ kind: .mouse_up, button: 1, x: right - 8, y: 118 })!
	assert editor.document().cursor == line.len
	editor.frame()!
	editor.handle_event(&platform.Event{ kind: .mouse_down, button: 1, x: right - 6, y: bar_y })!
	editor.handle_event(&platform.Event{ kind: .mouse_move, x: editor.text_left(), y: bar_y })!
	editor.handle_event(&platform.Event{ kind: .mouse_up, button: 1, x: editor.text_left(), y: bar_y })!
	assert editor.document().cursor == line.len
	editor.frame()!
	editor.handle_event(&platform.Event{ kind: .mouse_down, button: 1, x: editor.text_left(), y: 118 })!
	editor.handle_event(&platform.Event{ kind: .mouse_up, button: 1, x: editor.text_left(), y: 118 })!
	assert editor.document().cursor == 0 && editor.document().text() == line

	send(mut editor, `z`, platform.mod_control | platform.mod_alt, '')
	editor.frame()!
	wrapped_frame := editor.window.pixel_checksum()!
	editor.handle_event(&platform.Event{ kind: .scroll, x: 140, y: 122, wheel_x: 100 })!
	editor.handle_event(&platform.Event{ kind: .mouse_down, button: 1, x: left, y: bar_y })!
	editor.handle_event(&platform.Event{ kind: .mouse_move, x: right, y: bar_y })!
	editor.handle_event(&platform.Event{ kind: .mouse_up, button: 1, x: right, y: bar_y })!
	editor.frame()!
	assert editor.window.pixel_checksum()! == wrapped_frame
	println('editor integration: the horizontal scrollbar pages and drags without editing, and hides under soft wrap')
}

fn check_horizontal_wheel() ! {
	width := 260
	height := 259
	rightward := platform.Event{ kind: .scroll, x: 140, y: 122, wheel_x: 100 }
	mut short := editorui.new_editor(editorapp.new_document('short')!, platform.headless(width, height)!, width, height)!
	short.frame()!
	short_frame := short.window.pixel_checksum()!
	short.handle_event(&rightward)!
	short.frame()!
	assert short.window.pixel_checksum()! == short_frame

	line := 'left' + '0123456789'.repeat(16) + 'right'
	mut editor := editorui.new_editor(editorapp.new_document(line.clone())!, platform.headless(width, height)!, width, height)!
	revision := editor.document().revision()
	send(mut editor, platform.key_right, platform.mod_shift, '')
	editor.frame()!
	left_frame := editor.window.pixel_checksum()!
	editor.handle_event(&rightward)!
	editor.frame()!
	assert editor.window.pixel_checksum()! != left_frame
	assert editor.document().selected_text() == 'l' && editor.document().revision() == revision
	editor.handle_event(&platform.Event{ kind: .mouse_down, button: 1, x: editor.text_left(), y: 118 })!
	editor.handle_event(&platform.Event{ kind: .mouse_up, button: 1, x: editor.text_left(), y: 118 })!
	assert editor.document().cursor > line.len / 2 && editor.document().cursor < line.len
	editor.handle_event(&platform.Event{ kind: .scroll, x: 140, y: 122, wheel_x: -100 })!
	editor.frame()!
	editor.handle_event(&platform.Event{ kind: .mouse_down, button: 1, x: editor.text_left(), y: 118 })!
	editor.handle_event(&platform.Event{ kind: .mouse_up, button: 1, x: editor.text_left(), y: 118 })!
	assert editor.document().cursor == 0
	println('editor integration: the horizontal wheel stops at the visible text and preserves the selection')
}

fn check_horizontal_scrollbar_returns_from_empty_space() ! {
	height := 259
	text := '0123456789'.repeat(16) + '\n' + 'short\n'.repeat(16)
	mut editor := editorui.new_editor(editorapp.new_document(text.clone())!, platform.headless(260, height)!, 260, height)!
	editor.frame()!
	editor.handle_event(&platform.Event{ kind: .scroll, x: 140, y: 122, wheel_x: 8 })!
	editor.handle_event(&platform.Event{ kind: .scroll, x: 140, y: 122, wheel_y: 1 })!
	editor.frame()!
	short_page := editor.window.pixel_checksum()!
	editor.handle_event(&platform.Event{ kind: .scroll, x: 140, y: 122, wheel_x: 8 })!
	editor.frame()!
	$if macos {
		// Zed scrolls as far as the longest line in the buffer, even out of view.
		assert editor.window.pixel_checksum()! != short_page
	} $else {
		assert editor.window.pixel_checksum()! == short_page
	}
	thumb_x, bar_y := editor.horizontal_thumb_middle()!
	editor.handle_event(&platform.Event{ kind: .mouse_down, button: 1, x: thumb_x, y: bar_y })!
	editor.handle_event(&platform.Event{ kind: .mouse_move, x: thumb_x - 1000, y: bar_y })!
	editor.handle_event(&platform.Event{ kind: .mouse_up, button: 1, x: thumb_x - 1000, y: bar_y })!
	editor.frame()!
	editor.handle_event(&platform.Event{ kind: .mouse_down, button: 1, x: editor.text_left(), y: 118 })!
	editor.handle_event(&platform.Event{ kind: .mouse_up, button: 1, x: editor.text_left(), y: 118 })!
	assert editor.document().position(editor.document().cursor) == editorapp.Position{ row: 3, column: 0 }
	assert editor.document().text() == text
}

fn check_paragraph_navigation() ! {
	mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(260, 319)!, 260, 319)!
	wrapped := 'wrapped '.repeat(20)
	text := 'first\nβeta\n \t\n\u2003\nmiddle\n${wrapped}\n\nlast\n尾巴'
	send(mut editor, 0, 0, text.clone())
	revision := editor.document().revision()
	control := platform.mod_control
	extend := control | platform.mod_shift
	send(mut editor, `z`, control | platform.mod_alt, '')
	assert editor.status == 'Soft wrap on'
	send(mut editor, platform.key_home, control, '')
	send(mut editor, platform.key_down, control, '')
	assert editor.document().cursor == editor.document().line_start(2)
	send(mut editor, platform.key_down, control, '')
	assert editor.document().cursor == editor.document().line_start(6)
	send(mut editor, platform.key_down, extend, '')
	assert editor.document().cursor == editor.document().len()
	assert editor.document().selected_text() == '\nlast\n尾巴'

	send(mut editor, platform.key_up, control, '')
	assert editor.document().cursor == editor.document().line_start(6) && !editor.document().has_selection()
	send(mut editor, platform.key_up, control, '')
	assert editor.document().cursor == editor.document().line_start(3)
	send(mut editor, platform.key_up, extend, '')
	assert editor.document().cursor == 0 && editor.document().selected_text() == 'first\nβeta\n \t\n'

	editor.go_to_location(editorapp.FileLocation{ line: 6, column: 90 })
	anchor := editor.document().cursor
	open_command_palette(mut editor, 'select to start of paragraph')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.prompt == .none && editor.document().cursor == editor.document().line_start(3)
	assert editor.document().anchor == anchor && editor.document().text() == text
	assert editor.document().revision() == revision
	println('editor integration: paragraph movement and selection use blank logical lines across soft wraps')
}
