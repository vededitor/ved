// SPDX-License-Identifier: GPL-3.0-or-later
module editorui

import modules.platform.native.editorplatform
import math
import os

// Zed 1.31.0's file finder: a Picker 34 rems wide in the modal layer, with
// Include Ignored Files and Toggle Multi Select beside the query, sparse
// inset rows of the file's icon, name and muted directory, a history icon
// on recently opened files, and a footer with Preview and Actions.
const zed_finder_width = 546.0
const zed_finder_row_height = 30.5

struct ZedFinderLayout {
	rect     editorplatform.Rect
	list_top f64
	list_h   f64
	first    int
	rows     int
	page_rows int
	footer_y f64
}

fn (editor &Editor) zed_finder_layout() ZedFinderLayout {
	count := editor.file_picker.result_count()
	list_h := fmin(editor.zed_preview_list_max(), 2 * zed_palette_list_padding + count * zed_finder_row_height)
	height := 1 + zed_palette_query_height + 1 + list_h + 1 + zed_palette_footer_height + 1
	width := fmin(zed_finder_width, f64(editor.width) - 16)
	rect := editorplatform.Rect{
		x: math.round((editor.width - width) / 2)
		y: zed_modal_top - title_bar_band
		width: width
		height: height
	}
	list_top := rect.y + 1 + zed_palette_query_height + 1
	whole := imax(1, int((list_h - 2 * zed_palette_list_padding) / zed_finder_row_height))
	selected := editor.file_picker.visible_selection()
	return ZedFinderLayout{
		rect: rect
		list_top: list_top
		list_h: list_h
		page_rows: whole
		first: if selected >= whole { selected - whole + 1 } else { 0 }
		rows: int(math.ceil((list_h - 2 * zed_palette_list_padding) / zed_finder_row_height))
		footer_y: list_top + list_h
	}
}

fn (mut editor Editor) click_zed_file_picker(x f64, y f64) {
	layout := editor.zed_finder_layout()
	if y < layout.list_top + zed_palette_list_padding || y >= layout.footer_y || x < layout.rect.x
		|| x >= layout.rect.x + layout.rect.width {
		return
	}
	index := layout.first + int((y - layout.list_top - zed_palette_list_padding) / zed_finder_row_height)
	if index < editor.file_picker.result_count() {
		editor.select_file_match(index)
		if !editor.file_picker.reviewing_marks {
			editor.open_file_match(.regular) or { editor.report(err.msg()) }
		}
	}
}

fn (mut editor Editor) draw_zed_file_picker() ! {
	layout := editor.zed_finder_layout()
	rect := layout.rect
	theme := editor.theme
	dark := editor.window.prefers_dark_appearance()
	editor.window.draw_modal_surface(rect, button_tooltip_radius, theme.panel, theme.border_variant, dark)!
	editor.window.push_clip(rect)!
	query := editor.prompt_text.clone()
	defer { drop_owned(query) }
	placeholder := if editor.file_picker.folder_label.len > 0 {
		'Search in ${editor.file_picker.folder_label}...'
	} else {
		'Search project files...'.to_owned()
	}
	defer { drop_owned(placeholder) }
	editor.draw_ui_field(&query, &placeholder, rect.x + 1 + 10,
		rect.y + 1 + (zed_palette_query_height - zed_palette_query_line_height) / 2, zed_palette_query_line_height, 0,
		theme.foreground)!
	// Include Ignored Files and Toggle Multi Select: 20-point buttons around
	// 14-point icons, 4 points apart, inside the row's 10-point padding.
	query_center := rect.y + 1 + zed_palette_query_height / 2
	multi_x := rect.x + rect.width - 1 - 10 - search_button_size
	// Captures put the icons 23 points apart.
	editor.window.draw_ui_icon(.file_ignored, multi_x - 20, query_center - 7, 14, theme.foreground)!
	editor.window.draw_ui_icon(.file_multiple, multi_x + 2, query_center - 7, 14, theme.foreground)!
	editor.window.fill_rect(editorplatform.Rect{ x: rect.x + 1, y: layout.list_top - 1, width: rect.width - 2, height: 1 },
		theme.border_variant)!
	editor.window.push_clip(editorplatform.Rect{ x: rect.x + 1, y: layout.list_top, width: rect.width - 2, height: layout.list_h })!
	count := editor.file_picker.result_count()
	row_left := rect.x + 5.5
	// Zed's overlay scrollbar takes no room.
	row_right := rect.x + rect.width - 5.5
	selected := editor.file_picker.visible_selection()
	reviewing := editor.file_picker.reviewing_marks
	end := imin(count, layout.first + layout.rows)
	for index in layout.first .. end {
		y := layout.list_top + zed_palette_list_padding + (index - layout.first) * zed_finder_row_height
		if index == selected {
			starts := [row_left]
			ends := [row_right]
			editor.window.fill_selection(y, zed_finder_row_height, 4, &starts, &ends, theme.selection)!
		}
		// Zed's Create File row: a 14-point plus and the query's path.
		if editor.file_picker.create_row() && index == editor.file_picker.matches.len {
			x := row_left + 5.5
			editor.window.draw_ui_icon(.plus, x, y + (zed_finder_row_height - 14) / 2, 14, theme.foreground)!
			label := 'Create File: ${editor.file_picker.create_label}'
			editor.draw_zed_row_label(&label, x + 14 + 6, y, zed_palette_text_size, theme.foreground)!
			drop_owned(label)
			continue
		}
		path := if reviewing {
			editor.marked_file_label(index)
		} else if editor.file_picker.direct_query {
			editor.file_picker.direct_target.path.clone()
		} else {
			editor.file_picker.files.relative_path(editor.file_picker.matches[index].id)
		}
		recent := !reviewing && !editor.file_picker.direct_query
			&& editor.file_picker.files.is_recent(editor.file_picker.matches[index].id)
		mut x := row_left + 5.5
		if editor.file_picker.marked.len > 0 && editor.picker_row_marked(&path) {
			editor.window.draw_ui_icon(.check, x, y + (zed_finder_row_height - 14) / 2, 14, theme.accent)!
			x += 14 + 6
		}
		x = editor.draw_file_row_label(index, &path, x, y, zed_finder_row_height)!
		folder := !reviewing && editor.file_picker.direct_target.directory
		name := if folder && path == '/' { path.clone() } else { os.file_name(path.clone()) }
		editor.window.draw_project_icon(&name, folder, false, x, y + (zed_finder_row_height - 16) / 2, theme.muted)!
		x += 16 + 6
		// The query's matched characters, split between the name and the
		// directory, whose label adds the worktree's name.
		positions := if !reviewing && !editor.file_picker.direct_query {
			editor.file_picker.search.positions(&editor.file_picker.files, editor.file_picker.matches[index].id)
		} else {
			[]int{}
		}
		name_start := path.len - name.len
		mut name_positions := []int{}
		mut directory_positions := []int{}
		root_offset := os.file_name(editor.file_picker.files.root).len + 1
		for position in positions {
			if position >= name_start {
				name_positions << position - name_start
			} else {
				directory_positions << position + root_offset
			}
		}
		editor.draw_highlighted_row_label(&name, &name_positions, x, y, zed_palette_text_size, theme.foreground)!
		x += layout_width(editor.window.measure_ui_text(&name, zed_palette_text_size)!.width) + 6
		directory := zed_finder_directory(&editor.file_picker.files.root, &path)
		// Captures put Zed's start-truncated directory half a point higher.
		editor.draw_highlighted_row_label(&directory, &directory_positions, x, y - 0.5, 12, theme.muted)!
		drop_owned(positions)
		drop_owned(name_positions)
		drop_owned(directory_positions)
		if recent {
			editor.window.draw_ui_icon(.history_rerun, row_right - 5.5 - 14, y + (zed_finder_row_height - 14) / 2, 14, theme.muted)!
		}
		drop_owned(name)
		drop_owned(directory)
		drop_owned(path)
	}
	editor.window.pop_clip()!
	// The footer: Preview at the start and Actions at the end.
	editor.window.fill_rect(editorplatform.Rect{ x: rect.x + 1, y: layout.footer_y, width: rect.width - 2, height: 1 },
		theme.border_variant)!
	center := layout.footer_y + 1 + zed_palette_footer_height / 2
	editor.draw_zed_footer_button('Actions…', 'Cmd+Shift+A', rect.x + rect.width - 11, center)!
	search_folder := !reviewing && editor.file_picker.direct_target.directory
	ascend := editor.can_ascend_file_picker()
	reorder := reviewing && count > 1
	action := if reorder {
		'Move'
	} else if selected < 0 && !editor.file_picker.scanning() {
		if count == 0 { 'No matching files' } else { 'Selection unavailable' }
	} else if selected < 0 {
		'Restoring selection…'
	} else if ascend {
		'Parent Folder'
	} else if search_folder {
		'Search Folder'
	} else {
		'Preview'
	}
	shortcut := if reorder {
		'Alt+Up'
	} else if selected < 0 && count == 0 {
		'F5'
	} else if selected < 0 {
		'Down'
	} else if ascend {
		'Backspace'
	} else if !search_folder {
		'Alt+Cmd+P'
	} else if editor.file_picker.marked.len > 0 {
		'Shift+Enter'
	} else {
		'Enter'
	}
	metrics := editor.window.measure_ui_text(&action, zed_palette_text_size)!
	action_x := rect.x + 11
	editor.window.draw_ui_text(&action, action_x, center - metrics.height / 2, zed_palette_text_size, theme.foreground)!
	key_size := zed_palette_footer_key_size
	right := action_x + layout_width(metrics.width) + 6 + zed_keybinding_span(shortcut, key_size)
	editor.draw_zed_keybinding(shortcut, right, center, key_size, theme.muted)!
	if reorder {
		editor.draw_zed_keybinding('Alt+Down', right + 6 + zed_keybinding_span('Alt+Down', key_size), center,
			key_size, theme.muted)!
	}
	editor.window.pop_clip()!
}

// zed_keybinding_span is a keybinding's width when every key is one square.
fn zed_keybinding_span(shortcut string, size f64) f64 {
	return shortcut.split('+').len * size
}

// draw_zed_row_label draws a single-line label centered in a picker row.
fn (mut editor Editor) draw_zed_row_label(text &string, x f64, row_y f64, size f64, color editorplatform.Color) ! {
	metrics := editor.window.measure_ui_text(text, size)!
	editor.window.draw_ui_text(text, x, row_y + zed_text_offset(zed_finder_row_height, metrics.height), size, color)!
}

// zed_finder_directory is the muted path after a file's name: the
// worktree's name and the file's folders, ending in a slash.
fn zed_finder_directory(root &string, relative &string) string {
	if os.is_abs_path(*relative) { return os.dir(*relative).trim_right('/') + '/' }
	folder := os.dir(*relative)
	base := os.file_name(*root)
	return if folder == '.' || folder.len == 0 { '${base}/' } else { '${base}/${folder}/' }
}

// draw_highlighted_row_label draws a row's label with the characters at
// the byte positions in the accent color.
fn (mut editor Editor) draw_highlighted_row_label(text &string, positions &[]int, x f64, row_y f64, size f64, color editorplatform.Color) ! {
	if positions.len == 0 {
		editor.draw_zed_row_label(text, x, row_y, size, color)!
		return
	}
	metrics := editor.window.measure_ui_text(text, size)!
	top := row_y + zed_text_offset(zed_finder_row_height, metrics.height)
	mut start := 0
	for start < text.len {
		highlighted := start in *positions
		mut end := start + utf8_char_len((*text)[start])
		for end < text.len && (end in *positions) == highlighted { end += utf8_char_len((*text)[end]) }
		prefix := (*text)[..start]
		piece := (*text)[start..end]
		offset := if prefix.len == 0 { 0.0 } else { editor.window.measure_ui_text(&prefix, size)!.width }
		editor.window.draw_ui_text(&piece, x + offset, top, size, if highlighted { editor.theme.accent } else { color })!
		start = end
	}
}
