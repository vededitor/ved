// SPDX-License-Identifier: GPL-3.0-or-later
module editorui

import editorplatform

// Zed 1.31.0's BufferSearchBar: the query input (480 points in a 760-point
// pane, as the mode column keeps its 256-point minimum) with its case,
// whole word and regex options, then Toggle Replace, Toggle Search
// Selection, Select All Matches, a divider, the match navigation, the
// `1/6` count, and Close at the right. Its square icon buttons are 20
// points around 16-point icons, 4 points apart.
const search_icon_size = 16.0
const search_button_size = 20.0
const search_button_pitch = 24.0
const search_mode_width = 256.0
const search_input_radius = 6.0
const search_query_size = 14.0
const search_query_line_height = 18.2
const search_bar_top = 44.0
const search_count_size = 12.0

fn (mut editor Editor) draw_search_bar() ! {
	left := f64(editor.editor_left())
	right := f64(editor.editor_right())
	top := editor.toolbar_top() + search_bar_top
	center := top + 16
	theme := editor.theme
	input := editorplatform.Rect{
		x:      left + 8
		y:      top
		width:  fmax(128, right - left - 16 - 8 - search_mode_width)
		height: 32
	}
	editor.window.stroke_rounded_rect(input, search_input_radius, theme.border)!
	options := editor.tabs[editor.active_tab].search_options
	option_icons := [editorplatform.UiIcon.case_sensitive, .whole_word, .regex]
	toggled := [!options.ignore_case, options.whole_word, false]
	// The options end at the input's 4-point right padding.
	options_left := input.x + input.width - 1 - 4 - 2 * search_button_pitch - search_button_size
	for index, icon in option_icons {
		x := options_left + index * search_button_pitch
		editor.draw_search_button(icon, x, center, toggled[index], true)!
	}
	// The query editor's text starts about 4 points into its column; 3.75
	// matches Zed's glyph positions best in captures.
	editor.draw_search_query(input.x + 12.75, center, options_left - input.x - 12.75)!

	mut x := input.x + input.width + 8
	for icon in [editorplatform.UiIcon.replace, .quote, .select_all] {
		editor.draw_search_button(icon, x, center, false, true)!
		x += search_button_pitch
	}
	// The match column's left margin and border, after the 4-point gap.
	divider := x + 8
	editor.window.fill_rect(editorplatform.Rect{ x: divider, y: center - 10, width: 1, height: 20 }, theme.border_variant)!
	index := editor.search_bar_active_index()
	count := editor.tabs[editor.active_tab].search_highlights.count()
	navigation := index >= 0
	editor.draw_search_button(.chevron_left, divider + 9, center, false, navigation)!
	editor.draw_search_button(.chevron_right, divider + 9 + search_button_size, center, false, navigation)!
	label := if editor.prompt_text.len > 0 && navigation { '${index + 1}/${count}' } else { '0/0' }
	editor.window.draw_ui_text(&label, divider + 9 + 2 * search_button_size + 8, center - search_count_top,
		search_count_size, if navigation { theme.foreground } else { theme.text_placeholder })!
	editor.draw_search_button(.close, right - 8 - search_button_size, center, false, true)!
}

// The count's text box starts this far above the row's center.
const search_count_top = 8.5

// draw_search_button draws a square icon button whose left edge is x,
// centered on the row. A toggled one is tinted with the accent color.
fn (mut editor Editor) draw_search_button(icon editorplatform.UiIcon, x f64, center f64, toggled bool, enabled bool) ! {
	icon_size := search_icon_size
	inset := (search_button_size - icon_size) / 2
	if toggled {
		starts := [x]
		ends := [x + search_button_size]
		editor.window.fill_selection(center - search_button_size / 2, search_button_size, icon_button_radius, &starts, &ends,
			toggled_background(editor.theme.accent))!
	}
	color := if !enabled {
		editor.theme.text_placeholder
	} else if toggled {
		editor.theme.accent
	} else {
		editor.theme.foreground
	}
	editor.window.draw_ui_icon(icon, x + inset, center - icon_size / 2, icon_size, color)!
}

// toggled_background is the accent at a tenth of its opacity, behind a
// toggled button.
fn toggled_background(accent editorplatform.Color) editorplatform.Color {
	return editorplatform.Color{ ...accent, a: 0.1 }
}

// draw_search_query draws the query in the buffer font with its caret, or
// the placeholder.
fn (mut editor Editor) draw_search_query(x f64, center f64, width f64) ! {
	line_top := center - search_query_line_height / 2
	bounds := editorplatform.Rect{ x: x, y: line_top - 2, width: fmax(1, width), height: search_query_line_height + 4 }
	editor.window.push_clip(bounds)!
	text := editor.prompt_text.clone()
	defer { drop_owned(text) }
	caret := editor.window.caret_x(&text, search_query_size, editor.prompt_cursor)!
	scroll := prompt_input_scroll(width, caret)
	left := x - scroll
	// A prompt's selection runs from its start, as when a query is seeded.
	if editor.prompt_selection_end > 0 {
		end := editor.window.caret_x(&text, search_query_size, editor.prompt_selection_end)!
		editor.window.fill_rect(editorplatform.Rect{ x: left, y: line_top, width: end, height: search_query_line_height },
			editor.theme.text_selection)!
	}
	text_top := center - search_query_text_top
	if text.len == 0 {
		placeholder := 'Search…'
		editor.window.draw_text(&placeholder, left, text_top, search_query_size, editor.theme.text_placeholder)!
	} else {
		// A query without matches uses the error color.
		color := if editor.tabs[editor.active_tab].search_highlights.count() == 0 { editor.theme.error_color } else { editor.theme.foreground }
		editor.window.draw_text(&text, left, text_top, search_query_size, color)!
	}
	editor.window.fill_rect(editorplatform.Rect{ x: left + caret, y: line_top, width: 2, height: search_query_line_height },
		editor.theme.accent)!
	editor.window.pop_clip()!
}

// The query's line box is centered in the row, and GPUI centers the font's
// ascent and descent in it, which fill its 1.3 line height.
const search_query_text_top = 8.75
