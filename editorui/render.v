// SPDX-License-Identifier: GPL-3.0-or-later
// The native layout supplies text, cursor geometry and mouse hit testing.
module editorui

import editorapp
import editorplatform

const background = editorplatform.Color{ r: 0.075, g: 0.085, b: 0.11 }
const panel = editorplatform.Color{ r: 0.115, g: 0.13, b: 0.165 }
const foreground = editorplatform.Color{ r: 0.88, g: 0.9, b: 0.94 }
const muted = editorplatform.Color{ r: 0.53, g: 0.59, b: 0.68 }
const accent = editorplatform.Color{ r: 0.34, g: 0.76, b: 0.9 }
const selection = editorplatform.Color{ r: 0.19, g: 0.34, b: 0.53 }
const matched = editorplatform.Color{ r: 0.36, g: 0.29, b: 0.12 }
const bracket_highlight = editorplatform.Color{ r: 0.23, g: 0.39, b: 0.44 }
const disk_warning_color = editorplatform.Color{ r: 0.93, g: 0.68, b: 0.35 }

pub fn (mut editor Editor) frame() ! {
	if editor.follow_cursor { editor.ensure_visible()! }
	editor.window.begin_frame(background)!
	active := editor.active_tab
	title := editor.tab_title(active) + (if editor.tabs[active].document.is_dirty() { ' *' } else { '' })
	window_title := 'Zed V — ' + title
	if !editor.window.is_headless() { editor.window.set_title(&window_title)! }
	editor.draw_tabs()!
	editor.draw_project()!
	viewport := editorplatform.Rect{
		x: editor.text_view_left()
		y: text_view_top
		width: editor.text_view_width()
		height: editor.text_view_height()
	}
	lines := editor.visible_display_lines()!
	defer { drop_owned(lines) }
	editor.window.push_clip(viewport)!
	query := if editor.prompt in [.find, .replace_query] {
		editor.prompt_text.clone()
	} else {
		editor.tabs[active].search_query.clone()
	}
	defer { drop_owned(query) }
	editor.tabs[active].search_highlights.prepare(&editor.tabs[active].document, &query, editor.tabs[active].search_options)
	selected := editor.tabs[active].document.selection_range()
	first := lines[0]
	last := lines.last()
	first_offset := editor.tabs[active].document.line_start(first.row) + first.start
	last_offset := editor.tabs[active].document.line_start(last.row) + last.end
	matches := editor.tabs[active].search_highlights.visible_ranges(first_offset, last_offset)
	defer { drop_owned(matches) }
	editor.tabs[active].highlights.prepare(&editor.tabs[active].document, last.row + 1)
	brackets := if editor.focused && !editor.project.focused && editor.prompt == .none {
		editor.tabs[active].highlights.matching_brackets(&editor.tabs[active].document)
	} else {
		?editorapp.BracketMatch(none)
	}
	cursor := editor.tabs[active].document.position(editor.tabs[active].document.cursor)
	caret := if editor.focused && !editor.project.focused && editor.caret_visible && editor.prompt == .none
		&& !editor.text_drag.moved && cursor.row >= first.row && cursor.row <= last.row {
		?DisplayLine(editor.caret_display_line()!)
	} else {
		?DisplayLine(none)
	}
	for index, line in lines {
		y := viewport.y + f64(index) * editor.line_height
		text := editor.display_text(line)
		defer { drop_owned(text) }
		start := editor.tabs[active].document.line_start(line.row) + line.start
		end := start + text.len
		for found in matches {
			if found.end > start && found.start < end {
				editor.draw_range(&text, imax(start, found.start) - start, imin(end, found.end) - start, y, matched, false)!
			}
		}
		newline := line.end == line.line_end && selected.end > end
		if selected.end > start && (selected.start < end || (selected.start == end && newline))
			&& selected.end > selected.start {
			editor.draw_range(&text, imax(start, selected.start) - start, imin(end, selected.end) - start, y, selection, newline)!
		}
		if pair := brackets {
			for offset in [pair.source, pair.target] {
				if offset >= start && offset < end {
					editor.draw_range(&text, offset - start, offset - start + 1, y, bracket_highlight, false)!
				}
			}
		}
		spans := editor.tabs[active].highlights.visible_spans(line.row, line.start, line.end)
		defer { drop_owned(spans) }
		colors := spans.map(editorplatform.TextColor{
			start: imax(line.start, it.start) - line.start
			end:   imin(line.end, it.end) - line.start
			rgb:   syntax_color(it.kind)
		})
		defer { drop_owned(colors) }
		editor.window.draw_colored_text(&text, viewport.x - editor.tabs[active].scroll_x, y, editor.font_size, foreground, &colors)!
		if caret_line := caret {
			if caret_line == line {
				x := editor.display_caret_x(&text, editor.tabs[active].document.cursor - start)!
				editor.window.fill_rect(editorplatform.Rect{ x: x, y: y, width: 2, height: editor.line_height - 3 }, accent)!
			}
		}
		if target := editor.text_drag.target {
			if target.line == line {
				x := editor.display_caret_x(&text, target.range.start - start)!
				editor.window.fill_rect(editorplatform.Rect{ x: x, y: y, width: 2, height: editor.line_height - 3 }, accent)!
			}
		}
	}
	editor.window.pop_clip()!
	editor.draw_gutter(&lines, cursor.row, viewport)!
	vertical_scrollbar := editor.document_scrollbar_layout(first)
	editor.draw_scrollbar(vertical_scrollbar.bar, .vertical)!
	horizontal_limit := editor.horizontal_scrollbar_limit(&lines)!
	editor.draw_scrollbar(editor.horizontal_scrollbar_layout(horizontal_limit), .horizontal)!
	control := editor.line_ending_control()
	editor.window.fill_rect(editorplatform.Rect{ x: 0, y: control.y, width: editor.width, height: control.height }, panel)!
	disk_status := editor.tabs[active].document.disk_status()
	status := if editor.status.len > 0 {
		editor.status.clone()
	} else if disk_status != .current {
		disk_status_message(disk_status)
	} else {
		'UTF-8    Ln ' + (cursor.row + 1).str() +
			', Col ' + (cursor.column + 1).str() + (if editor.tabs[active].document.read_only {
			'    Read-only'
		} else {
			''
		})
	}
	editor.window.push_clip(editorplatform.Rect{ x: 0, y: control.y, width: fmax(1, control.x), height: control.height })!
	editor.window.draw_text(&status, 16, control.y + 6, 12, muted)!
	editor.window.pop_clip()!
	editor.draw_line_ending_control(control)!
	if editor.prompt != .none { editor.draw_prompt()! }
	editor.window.present()!
	editor.needs_redraw = false
}

fn (mut editor Editor) draw_gutter(lines &[]DisplayLine, cursor_row int, viewport editorplatform.Rect) ! {
	active := editor.active_tab
	hidden := editor.tabs[active].hide_line_numbers
	bookmarks := editor.tabs[active].document.bookmark_rows()
	defer { drop_owned(bookmarks) }
	if hidden && bookmarks.len == 0 { return }
	left := editor.project_width()
	width := fmin(57, viewport.x - left)
	editor.window.push_clip(editorplatform.Rect{ x: left, y: viewport.y, width: width, height: viewport.height })!
	relative := editor.tabs[active].relative_numbers
	for index, line in lines {
		if line.start > 0 { continue }
		y := viewport.y + f64(index) * editor.line_height
		if line.row in bookmarks {
			editor.window.fill_rect(editorplatform.Rect{ x: left + 4, y: y + 4, width: 4, height: editor.line_height - 8 }, accent)!
		}
		if hidden { continue }
		row_number := if relative && line.row != cursor_row {
			imax(line.row - cursor_row, cursor_row - line.row)
		} else {
			line.row + 1
		}
		number := row_number.str()
		metrics := editor.window.measure_text(&number, 12)!
		editor.window.draw_text(&number, left + 48 - metrics.width, y + 2, 12, muted)!
	}
	editor.window.pop_clip()!
}

fn syntax_color(kind editorapp.SyntaxKind) u32 {
	return match kind {
		.keyword { u32(0xc7a5fa) }
		.comment { u32(0x8297a9) }
		.string_literal { u32(0xa9cc93) }
		.number { u32(0xe6b37b) }
		.plain { u32(0xe0e6ef) }
	}
}

fn (mut editor Editor) draw_range(text &string, start int, end int, y f64, color editorplatform.Color, newline bool) ! {
	if end < start { return }
	a := editor.window.caret_x(text, editor.font_size, start)!
	b := editor.window.caret_x(text, editor.font_size, end)!
	width := fmax(if newline { editor.line_break_selection_width() } else { 0 }, (if a > b {
		a - b
	} else {
		b - a
	}))
	editor.window.fill_rect(editorplatform.Rect{
		x:      editor.text_view_left() + fmin(a, b) - editor.tabs[editor.active_tab].scroll_x
		y:      y
		width:  width
		height: editor.line_height
	}, color)!
}

fn (mut editor Editor) draw_prompt() ! {
	if editor.is_context_menu() {
		editor.draw_context_menu()!
		return
	}
	if editor.prompt == .command_palette {
		editor.draw_command_palette()!
		return
	}
	if editor.is_tab_picker() {
		editor.draw_tab_picker()!
		return
	}
	if editor.prompt == .bookmark_picker {
		editor.draw_bookmark_picker()!
		return
	}
	if editor.prompt == .file_symbol_picker {
		editor.draw_file_symbol_picker()!
		return
	}
	if editor.prompt == .line_ending {
		editor.draw_line_ending_menu()!
		return
	}
	if editor.prompt == .file_picker {
		editor.draw_file_picker()!
		return
	}
	if editor.prompt == .project_search {
		editor.draw_project_search()!
		return
	}
	width := fmin(680, fmax(220, f64(editor.width) - 48))
	left := (f64(editor.width) - width) / 2
	top := fmax(48, f64(editor.height) * 0.25)
	search_prompt := editor.is_buffer_search_prompt()
	height := if search_prompt { 179 } else { 161 }
	editor.window.fill_rect(editorplatform.Rect{ x: left - 1, y: top - 1, width: width + 2, height: height + 2 }, accent)!
	editor.window.fill_rect(editorplatform.Rect{ x: left, y: top, width: width, height: height }, panel)!
	title := match editor.prompt {
		.open { 'Open file or folder' }
		.new_project_file { 'New File in Project' }
		.new_project_folder { 'New Folder in Project' }
		.rename_project_entry { 'Rename Project Entry' }
		.move_project_entry { 'Move Project Entry' }
		.save_as { 'Save as' }
		.find { 'Find text' }
		.go_to_line { 'Go to Line' }
		.bookmark_label { 'Bookmark Label' }
		.replace_query { 'Replace — find text' }
		.replace_value { 'Replace — new text' }
		.confirm_discard { 'Save your changes?' }
		.confirm_overwrite { 'Replace the existing file?' }
		.confirm_reload { 'Discard changes and reload?' }
		.confirm_clear_navigation_history { 'Clear history?' }
		else { '' }
	}
	editor.window.draw_text(&title, left + 20, top + 16, 17, foreground)!
	if editor.prompt == .confirm_clear_navigation_history {
		lines := ['Back and Forward locations', 'Recently opened files', 'Recently closed tabs']!
		for index in 0 .. lines.len {
			editor.window.draw_text(&lines[index], left + 20, top + 48 + 18 * index, 12, muted)!
		}
		choices := 'Y  Clear history     Esc  Cancel'
		editor.window.draw_text(&choices, left + 20, top + 115, 13, foreground)!
		return
	}
	if editor.prompt in [.confirm_discard, .confirm_reload] {
		message := editor.tab_title(editor.active_tab)
		choices := if editor.prompt == .confirm_reload {
			'R  Reload       Esc  Cancel'
		} else {
			'S  Save       D  Discard       Esc  Cancel'
		}
		editor.window.push_clip(editorplatform.Rect{ x: left + 20, y: top + 52, width: width - 40, height: 36 })!
		editor.window.draw_text(&message, left + 20, top + 56, 14, muted)!
		editor.window.pop_clip()!
		editor.window.draw_text(&choices, left + 20, top + 106, 14, foreground)!
		return
	}
	if editor.prompt == .confirm_overwrite {
		message := editor.pending_save_path.clone()
		choices := 'Y  Replace       N  Choose another path       Esc  Cancel'
		editor.window.push_clip(editorplatform.Rect{ x: left + 20, y: top + 52, width: width - 40, height: 36 })!
		editor.window.draw_text(&message, left + 20, top + 56, 14, muted)!
		editor.window.pop_clip()!
		editor.window.draw_text(&choices, left + 20, top + 106, 13, foreground)!
		return
	}
	editor.draw_prompt_field(left, top, width)!
	modifier := editorplatform.shortcut_modifier()
	hint := if editor.prompt == .replace_value {
		'Enter  Replace next     ${modifier}+Enter  Replace all     Esc  Close'
	} else if editor.prompt == .go_to_line {
		'Line or line:column     Enter  Go     Esc  Cancel'
	} else if editor.prompt in [.new_project_file, .new_project_folder] {
		'Project-relative path     Enter  Create     Esc  Cancel'
	} else if editor.prompt == .rename_project_entry {
		'New name     Enter  Rename     Esc  Cancel'
	} else if editor.prompt == .move_project_entry {
		'Project-relative destination     Enter  Move     Esc  Cancel'
	} else {
		'Enter  Confirm     Esc  Cancel     ${modifier}+V  Paste'
	}
	editor.window.draw_text(&hint, left + 20, top + 108, 12, muted)!
	if search_prompt {
		active := editor.active_tab
		count := editor.tabs[active].search_highlights.count()
		noun := if count == 1 { 'match' } else { 'matches' }
		whole_word, case_hint := search_option_labels(editor.tabs[active].search_options, modifier)
		word_hint := '${count} ${noun}   ·   ${whole_word}'
		editor.window.push_clip(editorplatform.Rect{ x: left + 20, y: top + 132, width: width - 40, height: 44 })!
		editor.window.draw_text(&word_hint, left + 20, top + 132, 12, muted)!
		editor.window.draw_text(&case_hint, left + 20, top + 151, 12, muted)!
		editor.window.pop_clip()!
	}
}

fn search_option_labels(options editorapp.SearchOptions, modifier string) (string, string) {
	word_state := if options.whole_word { 'on' } else { 'off' }
	case_state := if options.ignore_case { 'off' } else { 'on' }
	return 'Whole word ${word_state}   ${modifier}+Shift+W', 'Match case ${case_state}   ${modifier}+Shift+C'
}

fn (mut editor Editor) draw_prompt_field(left f64, top f64, width f64) ! {
	editor.window.fill_rect(editorplatform.Rect{ x: left + 16, y: top + 51, width: width - 32, height: 39 }, background)!
	editor.window.push_clip(editorplatform.Rect{ x: left + 20, y: top + 54, width: width - 40, height: 33 })!
	text := editor.prompt_text.clone()
	caret := editor.window.caret_x(&text, 16, editor.prompt_cursor)!
	scroll := fmax(0, caret - width + 70)
	if editor.prompt_selected {
		metrics := editor.window.measure_text(&text, 16)!
		editor.window.fill_rect(editorplatform.Rect{ x: left + 22 - scroll, y: top + 55, width: metrics.width, height: 27 }, selection)!
	}
	editor.window.draw_text(&text, left + 22 - scroll, top + 57, 16, foreground)!
	editor.window.fill_rect(editorplatform.Rect{ x: left + 22 + caret - scroll, y: top + 57, width: 2, height: 25 }, accent)!
	editor.window.pop_clip()!
}
