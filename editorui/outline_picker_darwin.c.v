// SPDX-License-Identifier: GPL-3.0-or-later
module editorui

import editorplatform
import fuzzymatcher
import math

// Zed 1.31.0's outline view: a Picker 34 rems wide with the buffer's outline
// items in sparse inset rows, each in the buffer font with its syntax colors
// and indented a rem per level. Matched characters get the accent color at
// 30% behind them, and the footer offers Preview.

// zed_outline_preview highlights the selected item's rows and centers them,
// as Zed's outline view does while navigating.
fn (editor &Editor) zed_outline_previewing() bool {
	picker := &editor.file_symbol_picker
	return picker.zed && picker.navigating && picker.picker.selected < picker.picker.matches.len
}

fn (mut editor Editor) zed_outline_preview() !LinePreview {
	picker := &editor.file_symbol_picker
	entry := &picker.outline[picker.picker.matches[picker.picker.selected].id]
	document := &editor.tabs[editor.active_tab].document
	row := document.position(entry.start).row
	last_row := document.position(imax(entry.start, entry.end - 1)).row
	line := editor.display_line(row, entry.start - document.line_start(row))!
	return LinePreview{
		line: line
		last_row: last_row
		offset: entry.start
		scroll_x: editor.tabs[editor.active_tab].scroll_x
		selects_range: true
	}
}

// begin_zed_outline opens the outline view for the active buffer.
fn (mut editor Editor) begin_zed_outline() {
	active := editor.active_tab
	outline := editor.tabs[active].highlights.outline_entries(&editor.tabs[active].document)
	mut candidates := []fuzzymatcher.StringCandidate{cap: outline.len}
	for id, entry in outline {
		candidates << fuzzymatcher.string_candidate(id, entry.symbol.text.clone())
	}
	editor.file_symbol_picker = FileSymbolPicker{
		picker: FuzzyPicker{ candidates: candidates }
		outline: outline
		zed: true
	}
	editor.begin_prompt(.file_symbol_picker, ''.to_owned())
	editor.reset_file_symbol_matches()
}

// zed_outline_initial is the row an empty query selects: the deepest item
// around the cursor, the first of equals, or the first item.
fn (editor &Editor) zed_outline_initial() int {
	cursor := editor.tabs[editor.active_tab].document.cursor
	mut best := 0
	mut best_depth := -1
	for index, entry in editor.file_symbol_picker.outline {
		if cursor >= entry.start && cursor < entry.end && entry.depth > best_depth {
			best = index
			best_depth = entry.depth
		}
	}
	return best
}

struct ZedOutlineLayout {
	rect     editorplatform.Rect
	list_top f64
	list_h   f64
	first    int
	rows     int
	footer_y f64
}

fn (editor &Editor) zed_outline_layout() ZedOutlineLayout {
	count := editor.file_symbol_picker.picker.matches.len
	list_h := fmin(zed_palette_list_max, 2 * zed_palette_list_padding + count * zed_palette_row_height)
	height := 1 + zed_palette_query_height + 1 + list_h + 1 + zed_palette_footer_height + 1
	width := fmin(zed_finder_width, f64(editor.width) - 16)
	rect := editorplatform.Rect{
		x: math.round((editor.width - width) / 2)
		y: zed_modal_top - title_bar_band
		width: width
		height: height
	}
	list_top := rect.y + 1 + zed_palette_query_height + 1
	whole := int((list_h - 2 * zed_palette_list_padding) / zed_palette_row_height)
	selected := editor.file_symbol_picker.picker.selected
	return ZedOutlineLayout{
		rect: rect
		list_top: list_top
		list_h: list_h
		first: if selected >= whole { selected - whole + 1 } else { 0 }
		rows: int(math.ceil((list_h - 2 * zed_palette_list_padding) / zed_palette_row_height))
		footer_y: list_top + list_h
	}
}

fn (mut editor Editor) click_zed_outline(x f64, y f64) {
	layout := editor.zed_outline_layout()
	if !contains_point(layout.rect, x, y) {
		editor.cancel_prompt()
		return
	}
	if y < layout.list_top + zed_palette_list_padding || y >= layout.footer_y { return }
	index := layout.first + int((y - layout.list_top - zed_palette_list_padding) / zed_palette_row_height)
	if index < editor.file_symbol_picker.picker.matches.len { editor.activate_file_symbol(index) }
}

fn (mut editor Editor) draw_zed_outline() ! {
	layout := editor.zed_outline_layout()
	rect := layout.rect
	theme := editor.theme
	editor.window.draw_modal_surface(rect, button_tooltip_radius, theme.panel, theme.border_variant,
		editor.window.prefers_dark_appearance())!
	editor.window.push_clip(rect)!
	query := editor.prompt_text.clone()
	defer { drop_owned(query) }
	placeholder := 'Search buffer symbols...'
	editor.draw_ui_field(&query, &placeholder, rect.x + 1 + 10,
		rect.y + 1 + (zed_palette_query_height - zed_palette_query_line_height) / 2, zed_palette_query_line_height, 0,
		theme.foreground)!
	editor.window.fill_rect(editorplatform.Rect{ x: rect.x + 1, y: layout.list_top - 1, width: rect.width - 2, height: 1 },
		theme.border_variant)!
	editor.window.push_clip(editorplatform.Rect{ x: rect.x + 1, y: layout.list_top, width: rect.width - 2, height: layout.list_h })!
	picker := &editor.file_symbol_picker.picker
	count := picker.matches.len
	overflow := 2 * zed_palette_list_padding + count * zed_palette_row_height > layout.list_h
	row_left := rect.x + 1 + 4
	row_right := rect.x + rect.width - if overflow { 11.0 } else { 5.0 }
	end := imin(count, layout.first + layout.rows)
	scale := editor.window.scale()
	for index in layout.first .. end {
		y := layout.list_top + zed_palette_list_padding + (index - layout.first) * zed_palette_row_height
		if index == picker.selected {
			starts := [row_left]
			ends := [row_right]
			editor.window.fill_selection(y, zed_palette_row_height, 4, &starts, &ends, theme.selection)!
		}
		id := picker.matches[index].id
		entry := &editor.file_symbol_picker.outline[id]
		x := row_left + 6 + entry.depth * 16
		// The buffer font's 1.618 line, centered in the row, with its ascent
		// and descent centered in it and the baseline rounded to a device
		// pixel, as GPUI places glyphs.
		line_height := 1.618 * editor.font_size
		line_top := y + (zed_palette_row_height - line_height) / 2
		descent := editor.line_height - editor.text_top_padding * 2 - editor.text_ascent
		baseline := line_top + (line_height - editor.text_ascent - descent) / 2 + editor.text_ascent
		text_top := if scale > 0 && editor.text_ascent > 0 {
			math.round((baseline + title_bar_band) * scale) / scale - title_bar_band - editor.text_ascent
		} else {
			baseline - editor.text_ascent
		}
		if index < picker.positions.len && picker.positions[index].len > 0 {
			editor.draw_outline_match_backgrounds(&entry.symbol.text, &picker.positions[index], x, line_top, line_height)!
		}
		colors := entry.symbol.highlights.map(editorplatform.TextColor{
			start: it.start
			end:   it.end
			rgb:   if it.kind == .plain { color_rgb(theme.buffer_foreground) } else { theme.syntax_color(it.kind) }
			bold:  it.kind == .strong
			italic: it.kind == .link_text
		})
		editor.window.draw_colored_text(&entry.symbol.text, x, text_top, editor.font_size, theme.buffer_foreground,
			&colors)!
		drop_owned(colors)
	}
	editor.window.pop_clip()!
	// The footer: Preview at the start.
	editor.window.fill_rect(editorplatform.Rect{ x: rect.x + 1, y: layout.footer_y, width: rect.width - 2, height: 1 },
		theme.border_variant)!
	center := layout.footer_y + 1 + zed_palette_footer_height / 2
	preview := 'Preview'
	metrics := editor.window.measure_ui_text(&preview, zed_palette_text_size)!
	preview_x := rect.x + 11
	editor.window.draw_ui_text(&preview, preview_x, center - metrics.height / 2, zed_palette_text_size, theme.foreground)!
	editor.draw_zed_keybinding('Alt+Cmd+P', preview_x + layout_width(metrics.width) + 6 + zed_keybinding_span('Alt+Cmd+P',
		zed_palette_footer_key_size), center, zed_palette_footer_key_size, theme.muted)!
	editor.window.pop_clip()!
}

// draw_outline_match_backgrounds fills the matched characters' line box
// with the accent color at 30%, as Zed's render_item highlights them.
fn (mut editor Editor) draw_outline_match_backgrounds(text &string, positions &[]int, x f64, line_top f64, line_height f64) ! {
	runes := text.runes()
	defer { drop_owned(runes) }
	accent := editorplatform.Color{ r: editor.theme.accent.r, g: editor.theme.accent.g, b: editor.theme.accent.b, a: 0.3 }
	mut start := 0
	for start < runes.len {
		if start !in *positions {
			start++
			continue
		}
		mut end := start + 1
		for end < runes.len && end in *positions { end++ }
		prefix := runes[..start].string()
		piece := runes[..end].string()
		left := if prefix.len == 0 { 0.0 } else { editor.window.measure_text(&prefix, editor.font_size)!.width }
		right := editor.window.measure_text(&piece, editor.font_size)!.width
		editor.window.fill_rect(editorplatform.Rect{ x: x + left, y: line_top, width: right - left, height: line_height },
			accent)!
		drop_owned(prefix)
		drop_owned(piece)
		start = end
	}
}
