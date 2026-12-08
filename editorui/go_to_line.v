// SPDX-License-Identifier: GPL-3.0-or-later
module editorui

import editorapp
import editorplatform
import gotoline

struct LineQuery implements Copy {
	location editorapp.FileLocation
	relative bool
}

fn (editor &Editor) line_query(cursor editorapp.Position) ?LineQuery {
	if offset := gotoline.relative_line_offset_from_text(&editor.prompt_text) {
		target := i64(cursor.row) + 1 + offset
		last := editor.document().line_count()
		line := if target < 1 { u32(1) } else if target > i64(last) { u32(last) } else { u32(target) }
		return LineQuery{ location: editorapp.FileLocation{ line: line }, relative: true }
	}
	location := editorapp.parse_line_location(&editor.prompt_text) or { return none }
	return LineQuery{ location: location }
}

struct LinePreview implements Copy {
	line     DisplayLine
	last_row int
	scroll_x f64
}

fn (mut editor Editor) line_preview(location editorapp.FileLocation) !LinePreview {
	active := editor.active_tab
	document := &editor.tabs[active].document
	row, last_row := location_rows(&location, document.line_count() - 1)
	column := clamped_location_index(location.column, document.line_end(row) - document.line_start(row))
	offset := document.offset_at(row, column) - document.line_start(row)
	line := editor.display_line(row, offset)!
	if editor.tabs[active].soft_wrap { return LinePreview{ line: line, last_row: last_row } }
	text := editor.display_text(line)
	defer { drop_owned(text) }
	x := editor.window.caret_x(&text, editor.font_size, offset)!
	return LinePreview{ line: line, last_row: last_row, scroll_x: editor.horizontal_offset_to_reveal(x) }
}

fn (editor &Editor) line_prompt_bounds() editorplatform.Rect {
	width := fmin(384, fmax(1, f64(editor.width) - 16))
	y := fmin(80, fmax(1, (editor.height - 64) / 2))
	return editorplatform.Rect{ x: (editor.width - width) / 2, y: y, width: width, height: 62 }
}

fn line_prompt_input(bounds editorplatform.Rect) editorplatform.Rect {
	return editorplatform.Rect{ x: bounds.x + 8, y: bounds.y + 2,
		width: fmax(1, bounds.width - 16), height: 30 }
}

fn (mut editor Editor) press_line_prompt(x f64, y f64) ! {
	bounds := editor.line_prompt_bounds()
	if !contains_point(bounds, x, y) {
		editor.cancel_prompt()
		return
	}
	field := line_prompt_input(bounds)
	if !contains_point(field, x, y) { return }
	text := editor.prompt_text.clone()
	defer { drop_owned(text) }
	caret := editor.window.caret_x(&text, editor.font_size, editor.prompt_cursor)!
	local_x := x - field.x - 2 + prompt_input_scroll(field.width, caret)
	editor.prompt_cursor = editor.window.hit_test(&text, editor.font_size, local_x)!
	editor.prompt_selected = false
	editor.needs_redraw = true
}

fn (editor &Editor) line_prompt_help(cursor editorapp.Position) string {
	if query := editor.line_query(cursor) {
		location := query.location
		if query.relative {
			offset := i64(location.line) - i64(cursor.row) - 1
			sign := if offset >= 0 { '+' } else { '' }
			return 'Go to line ${location.line} (${sign}${offset} from current)'
		}
		if location.end_line != none {
			first, last := location_rows(&location, editor.document().line_count() - 1)
			if first == last { return 'Select line ${first + 1}' }
			return 'Select lines ${first + 1}–${last + 1}'
		}
		if editor.prompt_text.contains(':') {
			return 'Go to line ${location.line}, character ${location.column}'
		}
		return 'Go to line ${location.line}'
	}
	if editor.prompt_text.len > 0 {
		return 'Enter a line, line:column, range, or relative offset.'
	}
	count := editor.tabs[editor.active_tab].document.line_count()
	return 'Current Line: ${cursor.row + 1} of ${count} (column ${cursor.column + 1})'
}

fn (mut editor Editor) draw_line_prompt() ! {
	bounds := editor.line_prompt_bounds()
	editor.window.fill_rect(editorplatform.Rect{ x: bounds.x - 1, y: bounds.y - 1,
		width: bounds.width + 2, height: bounds.height + 2 }, editor.theme.border)!
	editor.window.fill_rect(bounds, editor.theme.panel)!
	editor.window.push_clip(bounds)!
	editor.window.fill_rect(editorplatform.Rect{ x: bounds.x, y: bounds.y + 34,
		width: bounds.width, height: 1 }, editor.theme.border)!
	cursor := editor.document().position(editor.document().cursor)
	placeholder := '${cursor.row + 1}:${cursor.column + 1}'
	defer { drop_owned(placeholder) }
	editor.draw_prompt_input(line_prompt_input(bounds), editor.font_size, &placeholder)!
	help := editor.line_prompt_help(cursor)
	defer { drop_owned(help) }
	editor.window.draw_ui_text(&help, bounds.x + 8, bounds.y + 39, 14, editor.theme.muted)!
	editor.window.pop_clip()!
}
