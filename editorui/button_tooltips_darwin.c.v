// SPDX-License-Identifier: GPL-3.0-or-later
module editorui

import editorplatform
import time

// Zed's tooltips (ui::Tooltip in tooltip_container) appear 500 ms after the
// pointer settles on a button: an elevated surface 8 points right of and 10
// points below the pointer, with 8-point corners, padding of 8 by 4 points
// and the title in the 16-point UI font. Key bindings are not shown.
const button_tooltip_delay_ms = 500
const button_tooltip_text_size = 16.0
const button_tooltip_line_height = 26.0
const button_tooltip_radius = 8.0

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
		return ''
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
			.project { 'Project Panel' }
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

fn (mut editor Editor) draw_button_tooltip() ! {
	if !editor.button_tooltip_shown || editor.button_tooltip.len == 0 { return }
	title := editor.button_tooltip.clone()
	defer { drop_owned(title) }
	metrics := editor.window.measure_ui_text(&title, button_tooltip_text_size)!
	width := metrics.width + 16 + 2
	height := button_tooltip_line_height + 8 + 2
	// GPUI keeps tooltips 8 points inside the window.
	left := fmax(8, fmin(editor.pointer_x + 8, f64(editor.width) - 8 - width))
	top := fmax(8 - f64(title_bar_band), fmin(editor.pointer_y + 10, f64(editor.height) - 8 - height))
	rect := editorplatform.Rect{ x: left, y: top, width: width, height: height }
	dark := editor.window.prefers_dark_appearance()
	editor.window.draw_elevated_surface(rect, button_tooltip_radius, editor.theme.panel, editor.theme.border_variant, dark)!
	text_top := top + 1 + 4 + (button_tooltip_line_height - metrics.height) / 2
	editor.window.draw_ui_text(&title, left + 1 + 8, text_top, button_tooltip_text_size, editor.theme.foreground)!
}
