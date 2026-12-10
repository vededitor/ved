// SPDX-License-Identifier: GPL-3.0-or-later
module editorui

import editorplatform
import math
import time

// Zed's tooltips (ui::Tooltip in tooltip_container) appear 500 ms after the
// pointer settles on a button: an elevated surface beside the pointer, with 8-point corners, padding of 8 by 4 points
// and the title in the 14-point UI font. Key bindings are not shown.
const button_tooltip_delay_ms = 500
const button_tooltip_text_size = 14.0
// GPUI's default 1.618 line height.
const button_tooltip_line_height = 22.65
const button_tooltip_radius = 8.0
// Tooltip text wraps at max_w_72.
const button_tooltip_max_width = 288.0
// LabelSize::Small in the 1.618 line height.
const button_tooltip_meta_size = 12.0
const button_tooltip_meta_line_height = 19.42

fn (editor &Editor) button_tooltip_title(x f64, y f64) string {
	pane_width := f64(editor.editor_right() - editor.editor_left())
	pane_x := x - editor.editor_left()
	if y >= 0 && y < tab_bar_height && pane_x >= 0 && pane_x < pane_width {
		if editor.pointer_in_icon_button(f64(editor.editor_left()) + tab_bar_icon_inset, tab_bar_icon_top, tab_bar_icon_size) {
			return 'Go Back'
		}
		if editor.pointer_in_icon_button(f64(editor.editor_left()) + tab_bar_icon_inset + tab_bar_button_pitch,
			tab_bar_icon_top, tab_bar_icon_size) {
			return 'Go Forward'
		}
		end := f64(editor.editor_right() - editor.tab_bar_end_width())
		titles := ['New…', 'Split Pane', if editor.pane_zoomed { 'Zoom Out' } else { 'Zoom In' }]
		for slot, title in titles {
			if editor.pointer_in_icon_button(end + 1 + tab_bar_icon_inset + slot * tab_bar_button_pitch, tab_bar_icon_top,
				tab_bar_icon_size) {
				return title
			}
		}
		// A tab's tooltip is its file's path.
		if index := editor.tab_at(editor.tab_layout(), pane_x) {
			path := &editor.tabs[index].document.path
			if path.len > 0 { return project_tooltip_path(path) }
		}
		return ''
	}
	// A project entry's tooltip is its path.
	if hit := editor.hoverable_project_row(x, y) {
		if hit.index >= 0 && hit.index < editor.project.rows.len {
			return project_tooltip_path(&editor.project.tree.entries[editor.project.rows[hit.index].last].path)
		}
	}
	if button := editor.toolbar_button_at(x, y) {
		return match button {
			.markdown_preview { 'Preview Markdown' }
			.search { 'Buffer Search' }
			.inline_assist { 'Inline Assist' }
			.selections { 'Selection Controls' }
			.settings { 'Editor Controls' }
		}
	}
	top := f64(editor.height - status_bar_height)
	if y < top || y >= editor.height { return '' }
	for icon in zed_status_icons {
		if !editor.pointer_in_icon_button(editor.zed_status_icon_x(icon), top + zed_status_icon_top, tab_bar_icon_size) {
			continue
		}
		return match icon.button {
			.threads { 'Open Threads Sidebar' }
			.agent { 'Agent Panel' }
			.search { 'Project Search' }
			.diagnostics { 'Project Diagnostics' }
			.edit_prediction { 'Edit Predictions' }
			.terminal { 'Terminal Panel' }
			.debug { 'Debug Panel' }
			.outline { 'Outline Panel' }
			.collaboration { 'Collab Panel' }
			.git { 'Git Panel' }
			// An open panel's button closes its dock.
			.project { if editor.project.visible { 'Close Right Dock' } else { 'Project Panel' } }
		}
	}
	return ''
}

// track_button_tooltip restarts the delay when the pointer reaches another
// button.
fn (mut editor Editor) track_button_tooltip() {
	title := editor.button_tooltip_title(editor.pointer_x, editor.pointer_y)
	if title == editor.button_tooltip {
		drop_owned(title)
		return
	}
	if editor.button_tooltip_shown { editor.needs_redraw = true }
	editor.button_tooltip = title
	editor.button_tooltip_since = time.sys_mono_now() / 1_000_000
	editor.button_tooltip_shown = false
}

fn (mut editor Editor) hide_button_tooltip() {
	if editor.button_tooltip_shown { editor.needs_redraw = true }
	editor.button_tooltip = ''
	editor.button_tooltip_shown = false
}

fn (mut editor Editor) advance_button_tooltip(now i64) {
	if editor.button_tooltip.len == 0 || editor.button_tooltip_shown { return }
	if now - editor.button_tooltip_since < button_tooltip_delay_ms { return }
	editor.button_tooltip_shown = true
	editor.needs_redraw = true
}

// button_tooltip_shortcut is the key binding Zed's tooltip shows for a
// button's action, where captures confirmed it.
fn button_tooltip_shortcut(title &string) string {
	return match *title {
		'Buffer Search' { 'Cmd+F' }
		'Open Threads Sidebar' { 'Alt+Cmd+J' }
		'Agent Panel' { 'Cmd+?' }
		'Project Search' { 'Cmd+Shift+F' }
		'Project Diagnostics' { 'Cmd+Shift+M' }
		'Terminal Panel' { 'Ctrl+`' }
		'Debug Panel' { 'Cmd+Shift+D' }
		'Outline Panel' { 'Cmd+Shift+B' }
		'Collab Panel' { 'Cmd+Shift+C' }
		'Git Panel' { 'Ctrl+Shift+G' }
		'Close Right Dock' { 'Cmd+R' }
		'Inline Assist' { 'Ctrl+Enter' }
		'Go Back' { 'Ctrl+-' }
		'Go Forward' { 'Ctrl+Shift+-' }
		'Zoom In', 'Zoom Out' { 'Shift+Escape' }
		else { '' }
	}
}

// button_tooltip_meta is the muted second line of a tooltip.
fn button_tooltip_meta(title &string) string {
	return if *title == 'Edit Predictions' { 'Configure a Provider' } else { '' }
}

fn (mut editor Editor) draw_button_tooltip() ! {
	if !editor.button_tooltip_shown || editor.button_tooltip.len == 0 { return }
	title := editor.button_tooltip.clone()
	defer { drop_owned(title) }
	shortcut := button_tooltip_shortcut(&title)
	metrics := editor.window.measure_ui_text(&title, button_tooltip_text_size)!
	// Zed's tooltip text wraps at 18 rems, as long paths do.
	starts := editor.window.wrap_ui_starts(&title, button_tooltip_text_size, button_tooltip_max_width)!
	defer { drop_owned(starts) }
	mut lines := []string{cap: starts.len}
	defer { drop_owned(lines) }
	mut text_width := 0.0
	for index in 0 .. starts.len {
		end := if index + 1 < starts.len { int(starts[index + 1]) } else { title.len }
		line := title[int(starts[index])..end]
		text_width = fmax(text_width, layout_width(editor.window.measure_ui_text(&line, button_tooltip_text_size)!.width))
		lines << line
	}
	if lines.len == 0 { lines << title.clone() }
	// The title and the key binding sit 16 points apart.
	key_width := if shortcut.len > 0 { 16 + editor.zed_keybinding_width(shortcut, button_tooltip_text_size)! } else { 0.0 }
	// A meta line in the small muted label sits under the title.
	meta := button_tooltip_meta(&title)
	meta_width := if meta.len > 0 { layout_width(editor.window.measure_ui_text(&meta, button_tooltip_meta_size)!.width) } else { 0.0 }
	width := fmax(fmax(text_width, layout_width(fmin(metrics.width, button_tooltip_max_width))) + key_width, meta_width) + 16 + 2
	height := lines.len * button_tooltip_line_height + (if meta.len > 0 { button_tooltip_meta_line_height } else { 0.0 }) + 8 + 2
	// GPUI anchors a tooltip at the pointer plus a point, flipping it to
	// the left or above when it would leave the window, and the container
	// pads the box by 8 and 10 points.
	mouse_x := editor.pointer_x
	mouse_y := editor.pointer_y + f64(title_bar_band)
	outer_width := width + 8
	outer_height := height + 10
	window_height := f64(editor.height) + f64(title_bar_band)
	mut origin_x := mouse_x + 1
	if origin_x + outer_width > f64(editor.width) {
		flipped := mouse_x - outer_width - 1
		origin_x = if flipped >= 0 { flipped } else { fmax(0, f64(editor.width) - outer_width) }
	}
	mut origin_y := mouse_y + 1
	if origin_y + outer_height > window_height {
		flipped := mouse_y - outer_height - 1
		origin_y = if flipped >= 0 { flipped } else { fmax(0, window_height - outer_height) }
	}
	left := origin_x + 8
	top := origin_y + 10 - f64(title_bar_band)
	// GPUI snaps the box's edges to device pixels; the contents keep their
	// positions.
	scale := editor.window.scale()
	snapped_left := gpui_snap(left, scale)
	snapped_top := gpui_snap(top + f64(title_bar_band), scale) - f64(title_bar_band)
	rect := editorplatform.Rect{
		x: snapped_left
		y: snapped_top
		width: gpui_snap(left + width, scale) - snapped_left
		height: gpui_snap(top + f64(title_bar_band) + height, scale) - f64(title_bar_band) - snapped_top
	}
	dark := editor.window.prefers_dark_appearance()
	editor.window.draw_elevated_surface(rect, button_tooltip_radius, editor.theme.panel, editor.theme.border_variant, dark)!
	text_top := top + 1 + 4 + zed_text_offset(button_tooltip_line_height, metrics.height)
	for index, line in lines {
		// GPUI places each wrapped line a line height further down, rounded
		// down to a device pixel.
		offset := math.floor(index * button_tooltip_line_height * scale) / scale
		editor.window.draw_ui_text(&line, left + 1 + 8, text_top + offset, button_tooltip_text_size, editor.theme.foreground)!
	}
	if meta.len > 0 {
		meta_metrics := editor.window.measure_ui_text(&meta, button_tooltip_meta_size)!
		meta_top := top + 1 + 4 + button_tooltip_line_height + zed_text_offset(button_tooltip_meta_line_height, meta_metrics.height)
		editor.window.draw_ui_text(&meta, left + 1 + 8, meta_top, button_tooltip_meta_size, editor.theme.muted)!
	}
	if shortcut.len > 0 {
		editor.draw_zed_keybinding(shortcut, left + width - 1 - 8, top + 1 + 4 + button_tooltip_line_height / 2,
			button_tooltip_text_size, editor.theme.muted)!
	}
}
