// SPDX-License-Identifier: GPL-3.0-or-later
module editorui

import modules.application.editorapp
import modules.platform.native.editorplatform
import math

// The label row's line height: GPUI's default 1.618 times the 14-point UI
// text.
const zed_label_line_height = 22.65

// draw_zed_line_prompt draws Zed's GoToLine: an elevation_2 surface with
// the line editor above a border_variant divider and the muted help label.
fn (mut editor Editor) draw_zed_line_prompt(bounds editorplatform.Rect, cursor editorapp.Position, preview ?LinePreview) ! {
	dark := editor.window.prefers_dark_appearance()
	editor.window.draw_elevated_surface(bounds, button_tooltip_radius, editor.theme.panel, editor.theme.border_variant, dark)!
	input := line_prompt_input(bounds)
	editor.window.fill_rect(editorplatform.Rect{ x: bounds.x + 1, y: input.y + input.height, width: bounds.width - 2, height: 1 },
		editor.theme.border_variant)!
	placeholder := '${cursor.row + 1}:${cursor.column + 1}'
	defer { drop_owned(placeholder) }
	text := editor.prompt_text.clone()
	defer { drop_owned(text) }
	editor.window.push_clip(bounds)!
	if editor.prompt_selection_end > 0 {
		before := text[..editor.prompt_selection_start]
		through := text[..editor.prompt_selection_end]
		start := if before.len == 0 { 0.0 } else { editor.window.measure_ui_text(&before, 14)!.width }
		end := editor.window.measure_ui_text(&through, 14)!.width
		editor.window.fill_rect(editorplatform.Rect{ x: input.x + 8 + start, y: input.y + 4,
			width: end - start, height: math.round(zed_label_line_height) }, editor.theme.selection)!
	}
	// GoToLine's editor draws its text in editor.foreground.
	editor.draw_ui_field(&text, &placeholder, input.x + 8, input.y + 4, zed_label_line_height, 0.5, editor.theme.buffer_foreground)!
	help := editor.line_prompt_help(cursor, preview)
	defer { drop_owned(help) }
	metrics := editor.window.measure_ui_text(&help, 14)!
	label_top := input.y + input.height + 1 + 4 + zed_text_offset(zed_label_line_height, metrics.height)
	editor.window.draw_ui_text(&help, input.x + 8, label_top, 14, editor.line_prompt_help_color())!
	editor.window.pop_clip()!
	editor.line_prompt_frame = bounds
}

// draw_ui_field draws a modal's single-line editor, which uses the 14-point
// UI font, with its 2-point caret as tall as the line.
// nudge moves the text down from the line's center, as GPUI's rounded
// baseline does for this line height.
fn (mut editor Editor) draw_ui_field(text &string, placeholder &string, x f64, line_top f64, line_height f64, nudge f64, color editorplatform.Color) ! {
	shown := if text.len == 0 { placeholder } else { text }
	metrics := editor.window.measure_ui_text(shown, 14)!
	top := line_top + (line_height - metrics.height) / 2 + nudge
	if text.len == 0 {
		editor.window.draw_ui_text(placeholder, x, top, 14, editor.theme.text_placeholder)!
	} else {
		editor.window.draw_ui_text(text, x, top, 14, color)!
	}
	before := (*text)[..imin(editor.prompt_cursor, text.len)]
	caret := if before.len == 0 { 0.0 } else { editor.window.measure_ui_text(&before, 14)!.width }
	// GPUI rounds the caret's height to whole points.
	editor.window.fill_rect(editorplatform.Rect{ x: x + caret, y: line_top, width: 2, height: math.round(line_height) },
		editor.theme.accent)!
}

// zed_text_offset places UI text in its line box; it sits half a point
// lower than centering its measured height, as GPUI's baseline does.
fn zed_text_offset(line_height f64, text_height f64) f64 {
	return (line_height - text_height) / 2 + 0.5
}

// press_ui_field puts the caret at the character boundary nearest a click
// in a UI-font field whose text starts at text_x.
fn (mut editor Editor) press_ui_field(text_x f64, x f64) ! {
	text := editor.prompt_text.clone()
	defer { drop_owned(text) }
	mut best := 0
	mut best_distance := math.abs(x - text_x)
	mut offset := 0
	for offset < text.len {
		offset += utf8_char_len(text[offset])
		prefix := text[..offset]
		distance := math.abs(x - text_x - editor.window.measure_ui_text(&prefix, 14)!.width)
		if distance < best_distance {
			best = offset
			best_distance = distance
		}
	}
	editor.prompt_cursor = best
	editor.prompt_selection_end = 0
	editor.needs_redraw = true
}
