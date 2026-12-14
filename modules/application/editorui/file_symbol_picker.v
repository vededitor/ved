// SPDX-License-Identifier: GPL-3.0-or-later
module editorui

import modules.application.editorapp
import modules.platform.native.editorplatform
import modules.search.fuzzymatcher

struct FileSymbolPicker implements Owned {
mut:
	picker  FuzzyPicker
	symbols []editorapp.FileSymbol
	// On macOS, Zed's outline view lists every outline item instead.
	outline []editorapp.OutlineEntry
	zed     bool
	// Zed previews the selected item once the query or the selection
	// changes.
	navigating bool
}

fn (mut editor Editor) begin_file_symbol_picker() {
	$if macos {
		editor.begin_zed_outline()
		return
	}
	active := editor.active_tab
	if !editor.tabs[active].document.supports_file_symbols() {
		editor.report('File symbols are available in V and Rust files.')
		return
	}
	symbols := editor.tabs[active].highlights.file_symbols(&editor.tabs[active].document)
	editor.open_file_symbol_picker(symbols)
}

fn (mut editor Editor) go_to_symbol_under_caret() ! {
	active := editor.active_tab
	if !editor.tabs[active].document.supports_file_symbols() {
		editor.report('File symbols are available in V and Rust files.')
		return
	}
	word := editor.word_at_caret()!
	symbols := editor.tabs[active].highlights.file_symbols_matching_word(&editor.tabs[active].document, word)
	if symbols.len == 0 {
		drop_owned(symbols)
		editor.report('No matching declaration in this file.')
		return
	}
	if symbols.len == 1 {
		target := symbols[0].name.start
		drop_owned(symbols)
		editor.jump_to_offset(target)
		return
	}
	editor.open_file_symbol_picker(symbols)
}

fn (mut editor Editor) open_file_symbol_picker(symbols []editorapp.FileSymbol) {
	active := editor.active_tab
	mut candidates := []fuzzymatcher.StringCandidate{cap: symbols.len}
	for id, symbol in symbols {
		name := editor.tabs[active].document.text_range(symbol.name.start, symbol.name.end)
		candidates << fuzzymatcher.string_candidate(id, name)
	}
	editor.file_symbol_picker = FileSymbolPicker{ picker: FuzzyPicker{ candidates: candidates }, symbols: symbols }
	editor.begin_prompt(.file_symbol_picker, ''.to_owned())
	editor.reset_file_symbol_matches()
}

fn (mut editor Editor) reset_file_symbol_matches() {
	query := editor.prompt_text.trim_space()
	defer { drop_owned(query) }
	initial := $if macos { if query.len == 0 && editor.file_symbol_picker.zed { editor.zed_outline_initial() } else { 0 } } $else { 0 }
	if query.len > 0 { editor.file_symbol_picker.navigating = true }
	editor.file_symbol_picker.picker.reset_matches(&query, initial)
	editor.status = ''
}

fn (mut editor Editor) activate_file_symbol(index int) {
	if index >= editor.file_symbol_picker.picker.matches.len { return }
	id := editor.file_symbol_picker.picker.matches[index].id
	target := if editor.file_symbol_picker.zed {
		editor.file_symbol_picker.outline[id].start
	} else {
		editor.file_symbol_picker.symbols[id].name.start
	}
	editor.dismiss_prompt()
	editor.jump_to_offset(target)
}

fn (mut editor Editor) click_file_symbol(x f64, y f64) {
	$if macos {
		if editor.file_symbol_picker.zed {
			editor.click_zed_outline(x, y)
			return
		}
	}
	layout := editor.picker_layout(editor.file_symbol_picker.picker.selected, picker_row_height)
	index := layout.row_at(x, y) or { return }
	editor.activate_file_symbol(index)
}

fn (mut editor Editor) draw_file_symbol_picker() ! {
	$if macos {
		if editor.file_symbol_picker.zed {
			editor.draw_zed_outline()!
			return
		}
	}
	selected := editor.file_symbol_picker.picker.selected
	layout := editor.picker_layout(selected, picker_row_height)
	title := 'Go to Symbol in File'
	editor.draw_picker_header(layout, &title)!
	end := imin(editor.file_symbol_picker.picker.matches.len, layout.first + layout.rows)
	left := layout.left + 20
	active := editor.active_tab
	for index in layout.first .. end {
		y := layout.top + picker_rows_top + (index - layout.first) * picker_row_height
		if index == selected {
			editor.window.fill_rect(editorplatform.Rect{ x: layout.left + 12, y: y,
				width: layout.width - 24, height: picker_row_height }, editor.theme.selection)!
		}
		id := editor.file_symbol_picker.picker.matches[index].id
		symbol := editor.file_symbol_picker.symbols[id]
		kind := editor.tabs[active].document.text_range(symbol.keyword.start, symbol.keyword.end)
		defer { drop_owned(kind) }
		detail := '${kind} · ${symbol.row + 1}'
		defer { drop_owned(detail) }
		metrics := editor.window.measure_ui_text(&detail, 12)!
		right := layout.left + layout.width - 20 - metrics.width
		editor.window.draw_ui_text(&detail, right, y + 4, 12, editor.theme.muted)!
		editor.window.push_clip(editorplatform.Rect{ x: left, y: y, width: fmax(1, right - left - 12), height: picker_row_height })!
		name := &editor.file_symbol_picker.picker.candidates[id].text
		editor.window.draw_ui_text(name, left, y + 3, 13, editor.theme.foreground)!
		editor.window.pop_clip()!
	}
	editor.window.pop_clip()!
	hint := if editor.file_symbol_picker.symbols.len == 0 {
		'No symbols in this file'
	} else if end == 0 {
		'No matching symbols'
	} else {
		'↑ ↓  Select     Enter  Jump     Esc  Close'
	}
	editor.window.draw_ui_text(&hint, left, layout.top + layout.height - 23, 12, editor.theme.muted)!
}
