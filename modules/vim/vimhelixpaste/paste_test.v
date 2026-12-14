// vtest vflags: -ownership
module vimhelixpaste

struct TestRegisters {
	text    string
	entries []ClipboardSelection
mut:
	reads     int
	last_name ?rune
}

fn (mut provider TestRegisters) read_register(name ?rune) ?Register {
	provider.reads++
	provider.last_name = name
	return Register{provider.text.clone(), provider.entries.clone()}
}

fn test_clipboard_zip_repeats_last_entry_and_ignores_excess() {
	register := Register{'a\nbb\nccc'.to_owned(), [ClipboardSelection{1, false},
		ClipboardSelection{2, false}, ClipboardSelection{3, false}]}
	assert replacement_texts(register, 4) == ['a', 'bb', 'ccc', 'ccc']
	assert replacement_texts(Register{'first\nsecond\n'.to_owned(), [
		ClipboardSelection{6, true},
		ClipboardSelection{7, true},
	]}, 1) == ['first\n']
	assert replacement_texts(Register{'abc'.to_owned(), []ClipboardSelection{}}, 0).len == 0
}

fn test_character_paste_count_and_selection_spans() {
	mut vim := Vim{ editor: Editor{ text: 'abcd'.to_owned(), selections: [Selection{1, 1}] }, count: 2, selected_register: `a` }
	mut registers := TestRegisters{ text: 'X'.to_owned() }
	vim.helix_paste(&HelixPaste{}, mut registers)
	assert vim.editor.text == 'abXXcd'
	assert vim.editor.selections == [Selection{2, 4}]
	assert vim.count == none && vim.selected_register == none
	assert registers.reads == 1 && registers.last_name == ?rune(`a`)
	assert vim.mode == .helix_normal
}

fn test_empty_line_and_utf8_cursor_after_behavior() {
	mut vim := Vim{ editor: Editor{ text: '\nαx'.to_owned(), selections: [
		Selection{0, 0},
		Selection{1, 1},
	] } }
	mut registers := TestRegisters{ text: 'q'.to_owned() }
	vim.helix_paste(&HelixPaste{}, mut registers)
	assert vim.editor.text == 'q\nαqx'
	assert vim.editor.selections == [Selection{0, 1}, Selection{4, 5}]
}

fn test_linewise_paste_before_and_after_whole_selection() {
	mut before := Vim{ editor: Editor{ text: 'abc\ndef'.to_owned(), selections: [Selection{1, 2}] } }
	mut registers := TestRegisters{ text: 'X\n'.to_owned() }
	before.helix_paste(&HelixPaste{ before: true }, mut registers)
	assert before.editor.text == 'X\nabc\ndef'
	mut after := Vim{ editor: Editor{ text: 'abc\ndef'.to_owned(), selections: [Selection{1, 1}] } }
	after.helix_paste(&HelixPaste{}, mut registers)
	assert after.editor.text == 'abc\nX\ndef'
}

fn test_read_only_keeps_selected_register_but_consumes_count_and_switches_mode() {
	mut vim := Vim{ editor: Editor{ text: 'abc'.to_owned(), selections: [Selection{0, 0}], read_only: true }, count: 3, selected_register: `b` }
	mut registers := TestRegisters{ text: 'X'.to_owned() }
	vim.helix_paste(&HelixPaste{}, mut registers)
	assert vim.editor.text == 'abc' && registers.reads == 0
	assert vim.selected_register == ?rune(`b`) && vim.count == none
	assert vim.recorded_actions == 1 && vim.stored_visual_marks == 1
	assert vim.editor.transactions == 0 && vim.editor.clip_at_line_ends
}

fn test_missing_or_empty_register_preserves_text_and_still_enters_transaction() {
	mut vim := Vim{ editor: Editor{ text: 'abc'.to_owned(), selections: [Selection{0, 0}] } }
	mut registers := UnavailableRegisters{}
	vim.helix_paste(&HelixPaste{}, mut registers)
	assert vim.editor.text == 'abc' && vim.editor.transactions == 1
	assert !vim.editor.clip_at_line_ends
}

fn test_equal_offsets_use_stable_order_and_anchor_whole_insertion_group() {
	mut vim := Vim{ editor: Editor{ text: 'x'.to_owned(), selections: [
		Selection{0, 0},
		Selection{0, 0},
	] } }
	mut registers := TestRegisters{ text: 'a\nb'.to_owned(), entries: [
		ClipboardSelection{1, false},
		ClipboardSelection{1, false},
	] }
	vim.helix_paste(&HelixPaste{ before: true }, mut registers)
	assert vim.editor.text == 'abx'
	assert vim.editor.selections == [Selection{0, 2}, Selection{0, 2}]
}
