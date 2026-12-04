// vtest vflags: -ownership
// SPDX-License-Identifier: GPL-3.0-or-later
module vimpaste

fn editor_at(text string, selection Selection) Editor {
	return Editor{text: text, selections: [selection]}
}

fn vim_with(text string) Vim {
	mut vim := Vim{}
	vim.registers[rune(34)] = Register{text: text}
	return vim
}

fn test_character_paste_repeat_utf8_and_marks() {
	mut vim := vim_with('é'.to_owned())
	vim.count = 2
	mut editor := editor_at('abc'.to_owned(), Selection{})
	action := Paste{before: true}
	vim.paste(&action, mut editor)
	assert editor.text == 'ééabc'
	assert editor.selections[0].start == Point{column: 2}
	assert vim.start_marks[0].offset == 0 && vim.end_marks[0].offset == 2
	assert vim.count == none && vim.mode == .normal
	assert (vim.registers[rune(34)] or { panic('register missing') }).text == 'é'
}

fn test_line_paste_after_and_indentation_cursor() {
	mut vim := vim_with('  x\r\n'.to_owned())
	mut editor := editor_at('a\nb'.to_owned(), Selection{})
	editor.auto_indent_on_paste = true
	action := Paste{}
	vim.paste(&action, mut editor)
	assert editor.text == 'a\n  x\nb'
	assert editor.selections[0].start == Point{row: 1, column: 2}
	assert vim.start_marks[0].offset == 2 && vim.end_marks[0].offset == 4
	assert editor.block_indent_requested
}

fn test_visual_line_preserves_following_newline_and_clipboard_request() {
	mut vim := vim_with('x\n'.to_owned())
	vim.mode = .visual_line
	mut editor := editor_at('a\nb\nc'.to_owned(), Selection{end: Point{row: 1}})
	action := Paste{}
	vim.paste(&action, mut editor)
	assert editor.text == 'x\nb\nc'
	assert editor.clipboard_copy_modes == [Mode.visual_line]
	assert editor.selections[0].start == Point{}
}

fn test_block_register_extends_rows_and_preserves_only_original_cursor() {
	mut vim := Vim{mode: .visual_block}
	vim.registers[rune(34)] = Register{
		text: 'X\nY'.to_owned()
		clipboard_selections: [
			ClipboardSelection{len: 1, first_line_indent: 2},
			ClipboardSelection{len: 1, first_line_indent: 4},
		]
	}
	mut editor := editor_at('aa\nbb'.to_owned(), Selection{})
	action := Paste{before: true, preserve_clipboard: true}
	vim.paste(&action, mut editor)
	assert editor.text == 'Xaa\nYbb'
	assert editor.selections.len == 1
	assert editor.clipboard_copy_modes.len == 0
	assert editor.original_indent_columns[0] == ?int(2)
	assert editor.original_indent_columns[1] == ?int(4)
}

fn test_read_only_and_empty_register_keep_source_early_return_order() {
	mut vim := Vim{mode: .visual, helix_mode: true, selected_register: rune(97), count: 3, forced_motion: true}
	mut editor := Editor{read_only: true}
	action := Paste{}
	vim.paste(&action, mut editor)
	assert vim.recorded_actions == 1 && vim.visual_mark_stores == 1
	assert vim.count == none && !vim.forced_motion
	assert vim.selected_register == ?rune(97)
	assert vim.mode == .helix_normal && editor.transactions == 0
	editor.read_only = false
	editor.text = 'a'.to_owned()
	editor.selections = [Selection{}]
	vim.paste(&action, mut editor)
	assert vim.selected_register == none
	assert vim.status_label == 'Nothing in register a'
	assert !editor.clip_at_line_ends && editor.transactions == 1
}

fn object_expansion(snapshot &Snapshot, selection Selection, around bool) Selection {
	assert snapshot.text == 'abc'
	return Selection{end: Point{column: if around { 3 } else { 2 }}}
}

fn motion_expansion(snapshot &Snapshot, selection Selection, times ?int, forced bool) Selection {
	assert forced
	return Selection{end: Point{column: times or { 1 }}}
}

fn test_object_and_motion_adapters_replace_then_collapse() {
	mut vim := vim_with('Q'.to_owned())
	mut editor := editor_at('abc'.to_owned(), Selection{})
	vim.replace_with_register_object(Object{expand_selection: object_expansion}, false, mut editor)
	assert editor.text == 'Qc' && editor.selections[0].start == Point{}
	assert vim.recording_stopped && editor.clip_at_line_ends
	assert editor.no_scroll_changes == 2
	mut second := editor_at('abc'.to_owned(), Selection{})
	vim.replace_with_register_motion(Motion{expand_selection: motion_expansion}, 3, true, mut second)
	assert second.text == 'Q' && second.selections[0].start == Point{}
}

fn test_temp_mode_retains_cursor_after_character_paste() {
	mut vim := vim_with('X'.to_owned())
	vim.temp_mode = true
	mut editor := editor_at('ab'.to_owned(), Selection{})
	action := Paste{}
	vim.paste(&action, mut editor)
	assert editor.text == 'aXb'
	assert editor.selections[0].start == Point{column: 2}
}

