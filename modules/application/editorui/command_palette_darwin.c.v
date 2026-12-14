// SPDX-License-Identifier: GPL-3.0-or-later
module editorui

import modules.platform.native.editorplatform
import math

// Zed 1.31.0's command palette: a Picker 38 rems wide in the modal layer,
// with the query above a list of sparse inset rows and a footer with Change
// Keybinding and Run. Rows are 32.5 points tall, the selected one filled
// with ghost_element.selected; names show their matched characters in the
// accent color and keybindings use the platform's modifier icons.
// 38 rems inside its 1-point border.
const zed_palette_width = 610.0
// The picker's editor sets its UI text in a 1.2 line height.
const zed_palette_query_line_height = 16.8
const zed_palette_query_height = 36.0
const zed_palette_row_height = 32.5
const zed_palette_list_padding = 4.0
const zed_palette_list_max = 384.0

// zed_preview_list_max is the list height a picker with a preview, such as
// the file finder or the outline view, may grow to: 95% of the window less
// the 10 rems GPUI keeps clear above and below.
fn (editor &Editor) zed_preview_list_max() f64 {
	return (f64(editor.height) + title_bar_band - 160) * 0.95
}
const zed_palette_footer_height = 34.0
const zed_palette_text_size = 14.0
const zed_palette_key_size = 14.0
const zed_palette_footer_key_size = 12.0

// zed_command_name is a command's name in Zed's `namespace: action` form.
// Commands Zed shares keep its names; the others keep zed.v's words.
fn zed_command_name(spec &CommandSpec) string {
	exact := match spec.command {
		.save { 'workspace: save' }
		.save_as { 'workspace: save as' }
		.save_all { 'workspace: save all' }
		.quit { 'zed: quit' }
		.open_document_context_menu { 'editor: open context menu' }
		.select_language { 'language selector: toggle' }
		else { '' }
	}
	if exact.len > 0 { return exact }
	label := spec.label
	namespace := if label.contains('Project') {
		'project panel'
	} else if label.contains('Tab') {
		'pane'
	} else if label.contains('Font Size') {
		'zed'
	} else if label.starts_with('Save') || label.starts_with('Open') || label.starts_with('New')
		|| label.starts_with('Reload') {
		'workspace'
	} else {
		'editor'
	}
	return '${namespace}: ${label.to_lower()}'
}

struct ZedPaletteLayout {
	rect      editorplatform.Rect
	list_top  f64
	list_h    f64
	first     int
	rows      int
	footer_y  f64
}

fn (editor &Editor) zed_palette_layout() ZedPaletteLayout {
	count := editor.commands.matches.len
	list_h := fmin(zed_palette_list_max, 2 * zed_palette_list_padding + count * zed_palette_row_height)
	height := 1 + zed_palette_query_height + 1 + list_h + 1 + zed_palette_footer_height + 1
	// A narrow window keeps the palette 8 points from its sides.
	width := fmin(zed_palette_width, f64(editor.width) - 16)
	rect := editorplatform.Rect{
		x: math.round((editor.width - width) / 2)
		y: zed_modal_top - title_bar_band
		width: width
		height: height
	}
	list_top := rect.y + 1 + zed_palette_query_height + 1
	visible := int(math.ceil((list_h - 2 * zed_palette_list_padding) / zed_palette_row_height))
	whole := int((list_h - 2 * zed_palette_list_padding) / zed_palette_row_height)
	selected := editor.commands.selected
	first := if selected >= whole { selected - whole + 1 } else { 0 }
	return ZedPaletteLayout{
		rect: rect
		list_top: list_top
		list_h: list_h
		first: first
		rows: visible
		footer_y: list_top + list_h
	}
}

fn (mut editor Editor) click_zed_command_match(x f64, y f64) ! {
	layout := editor.zed_palette_layout()
	if !contains_point(layout.rect, x, y) {
		editor.cancel_prompt()
		return
	}
	if y < layout.list_top + zed_palette_list_padding || y >= layout.footer_y { return }
	index := layout.first + int((y - layout.list_top - zed_palette_list_padding) / zed_palette_row_height)
	if index < editor.commands.matches.len { editor.run_command_match(index)! }
}

fn (mut editor Editor) draw_zed_command_palette() ! {
	layout := editor.zed_palette_layout()
	rect := layout.rect
	theme := editor.theme
	dark := editor.window.prefers_dark_appearance()
	editor.window.draw_modal_surface(rect, button_tooltip_radius, theme.panel, theme.border_variant, dark)!
	editor.window.push_clip(rect)!
	// The query.
	query := editor.prompt_text.clone()
	defer { drop_owned(query) }
	placeholder := 'Execute a command...'
	editor.draw_ui_field(&query, &placeholder, rect.x + 1 + 10,
		rect.y + 1 + (zed_palette_query_height - zed_palette_query_line_height) / 2, zed_palette_query_line_height, 0,
		theme.foreground)!
	editor.window.fill_rect(editorplatform.Rect{ x: rect.x + 1, y: layout.list_top - 1, width: rect.width - 2, height: 1 },
		theme.border_variant)!
	// The rows.
	list_clip := editorplatform.Rect{ x: rect.x + 1, y: layout.list_top, width: rect.width - 2, height: layout.list_h }
	editor.window.push_clip(list_clip)!
	// The rows are inset 4 points; the scrollbar thumb overlays them.
	row_left := rect.x + 1 + 4
	row_right := rect.x + rect.width - 5
	end := imin(editor.commands.matches.len, layout.first + layout.rows)
	for index in layout.first .. end {
		y := layout.list_top + zed_palette_list_padding + (index - layout.first) * zed_palette_row_height
		if index == editor.commands.selected {
			starts := [row_left]
			ends := [row_right]
			editor.window.fill_selection(y, zed_palette_row_height, 4, &starts, &ends, theme.selection)!
		}
		spec := &command_specs[editor.commands.matches[index].id]
		name := zed_command_name(spec)
		positions := if index < editor.commands.positions.len { editor.commands.positions[index].clone() } else { []int{} }
		editor.draw_highlighted_ui_text(&name, &positions, row_left + 6, y, zed_palette_row_height)!
		drop_owned(name)
		drop_owned(positions)
		editor.draw_zed_keybinding(command_shortcut(spec), row_right - 6, y + zed_palette_row_height / 2, zed_palette_key_size,
			theme.muted)!
	}
	editor.window.pop_clip()!
	// The palette's list shows its scrollbar thumb over the rows' right end.
	total := 2 * zed_palette_list_padding + editor.commands.matches.len * zed_palette_row_height
	if total > layout.list_h {
		track := layout.list_h
		thumb := fmax(25, track * layout.list_h / total)
		top := layout.list_top + zed_palette_list_padding + (track - 2 * zed_palette_list_padding - thumb) * f64(layout.first) / fmax(1,
			f64(editor.commands.matches.len - (layout.rows - 1)))
		editor.window.fill_rect(editorplatform.Rect{ x: rect.x + rect.width - 11, y: top, width: 6, height: thumb },
			theme.scrollbar)!
	}
	// The footer.
	editor.window.fill_rect(editorplatform.Rect{ x: rect.x + 1, y: layout.footer_y, width: rect.width - 2, height: 1 },
		theme.border_variant)!
	if editor.commands.selected < editor.commands.matches.len {
		spec := &command_specs[editor.commands.matches[editor.commands.selected].id]
		center := layout.footer_y + 1 + zed_palette_footer_height / 2
		// Run's keybinding ends at the scrollbar's edge; Change Keybinding's
		// 12 points before Run's label.
		run_left := editor.draw_zed_footer_button('Run', 'Enter', rect.x + rect.width - 11, center)!
		change := if spec.shortcut.len > 0 { 'Change Keybinding…' } else { 'Add Keybinding…' }
		editor.draw_zed_footer_button(change, 'Cmd+Enter', run_left - 12, center)!
	}
	editor.window.pop_clip()!
}

// draw_zed_footer_button draws a footer button's label and its keybinding,
// which ends at right, 6 points after the label, and returns where the
// label starts.
fn (mut editor Editor) draw_zed_footer_button(label string, shortcut string, right f64, center f64) !f64 {
	key_left := editor.draw_zed_keybinding(shortcut, right, center, zed_palette_footer_key_size, editor.theme.muted)!
	metrics := editor.window.measure_ui_text(&label, zed_palette_text_size)!
	text_left := key_left - 6 - layout_width(metrics.width)
	editor.window.draw_ui_text(&label, text_left, center - metrics.height / 2, zed_palette_text_size, editor.theme.foreground)!
	return text_left
}

// draw_highlighted_ui_text draws a row's name in the UI font, with the
// characters at positions in the accent color.
fn (mut editor Editor) draw_highlighted_ui_text(text &string, positions &[]int, x f64, row_y f64, row_height f64) ! {
	metrics := editor.window.measure_ui_text(text, zed_palette_text_size)!
	top := row_y + (row_height - zed_label_line_height) / 2 + zed_text_offset(zed_label_line_height, metrics.height)
	runes := text.runes()
	defer { drop_owned(runes) }
	mut start := 0
	for start < runes.len {
		highlighted := start in *positions
		mut end := start + 1
		for end < runes.len && (end in *positions) == highlighted { end++ }
		prefix := runes[..start].string()
		piece := runes[start..end].string()
		offset := if prefix.len == 0 { 0.0 } else { editor.window.measure_ui_text(&prefix, zed_palette_text_size)!.width }
		editor.window.draw_ui_text(&piece, x + offset, top, zed_palette_text_size, if highlighted {
			editor.theme.accent
		} else {
			editor.theme.foreground
		})!
		drop_owned(prefix)
		drop_owned(piece)
		start = end
	}
}

// draw_zed_keybinding draws a shortcut like `Cmd+Shift+S` as Zed's
// KeyBinding does on macOS, ending at right: modifier icons and keys in
// size-point squares, keystrokes 4 points apart. It returns its left edge.
fn (mut editor Editor) draw_zed_keybinding(shortcut string, right f64, center f64, size f64, color editorplatform.Color) !f64 {
	if shortcut.len == 0 { return right }
	parts := shortcut.split('+')
	defer { drop_owned(parts) }
	mut control := false
	mut alt := false
	mut command := false
	mut shift := false
	mut key := ''
	for part in parts {
		match part {
			'Ctrl' { control = true }
			'Alt', 'Option' { alt = true }
			'Cmd' { command = true }
			'Shift' { shift = true }
			else { key = part }
		}
	}
	mut icons := []editorplatform.UiIcon{}
	if control { icons << .control }
	if alt { icons << .option }
	if command { icons << .command }
	if shift { icons << .shift }
	// Zed's KeyBinding draws these keys as icons.
	key_icon := key in ['Enter', 'Escape', 'Backspace', 'Delete', 'Left', 'Right', 'Up', 'Down']
	key_glyph := match key {
		'Enter' { editorplatform.UiIcon.return_key }
		'Backspace' { .backspace }
		'Delete' { .delete_forward }
		'Left' { .arrow_left }
		'Right' { .arrow_right }
		'Up' { .arrow_up }
		'Down' { .arrow_down }
		else { .escape }
	}
	glyph := match key {
		'Plus' { '+' }
		'Minus' { '-' }
		else { key }
	}
	single := glyph.runes().len == 1
	key_width := if key_icon || single { size } else { layout_width(editor.window.measure_ui_text(&glyph, size)!.width) + 4 }
	left := right - key_width - icons.len * size
	top := center - size / 2
	mut x := left
	for icon in icons {
		editor.window.draw_ui_icon(icon, x, top, size, color)!
		x += size
	}
	if key_icon {
		editor.window.draw_ui_icon(key_glyph, x, top, size, color)!
	} else if glyph.len > 0 {
		metrics := editor.window.measure_ui_text(&glyph, size)!
		// A one-character key centers it in its square and a longer one
		// starts 2 points in, both with the text's width rounded up.
		text_x := if single { x + (key_width - layout_width(metrics.width)) / 2 } else { x + 2 }
		editor.window.draw_ui_text(&glyph, text_x, top + (size - metrics.height) / 2, size, color)!
	}
	drop_owned(icons)
	return left
}

// zed_keybinding_width is the width draw_zed_keybinding gives a shortcut.
fn (mut editor Editor) zed_keybinding_width(shortcut string, size f64) !f64 {
	parts := shortcut.split('+')
	defer { drop_owned(parts) }
	mut width := 0.0
	for part in parts {
		if part in ['Ctrl', 'Alt', 'Option', 'Cmd', 'Shift', 'Enter', 'Escape', 'Backspace', 'Delete', 'Left', 'Right', 'Up', 'Down'] {
			width += size
			continue
		}
		glyph := match part {
			'Plus' { '+' }
			'Minus' { '-' }
			else { part }
		}
		width += if glyph.runes().len == 1 { size } else { layout_width(editor.window.measure_ui_text(&glyph, size)!.width) + 4 }
	}
	return width
}
