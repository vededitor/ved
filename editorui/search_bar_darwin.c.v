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

// SearchBarLayout places the bar's parts; drawing and clicks share it.
struct SearchBarLayout {
	center       f64
	right        f64
	input        editorplatform.Rect
	options_left f64
	modes_left   f64
	divider      f64
}

fn (editor &Editor) search_bar_layout() SearchBarLayout {
	left := f64(editor.editor_left())
	right := f64(editor.editor_right())
	top := editor.toolbar_top() + search_bar_top
	input := editorplatform.Rect{
		x:      left + 8
		y:      top
		width:  fmax(128, right - left - 16 - 8 - search_mode_width)
		height: 32
	}
	modes_left := input.x + input.width + 8
	return SearchBarLayout{
		center: top + 16
		right: right
		input: input
		// The options end at the input's 4-point right padding.
		options_left: input.x + input.width - 1 - 4 - 2 * search_button_pitch - search_button_size
		modes_left: modes_left
		// The match column's left margin and border, after the 4-point gap.
		divider: modes_left + 3 * search_button_pitch + 8
	}
}

fn in_search_button(x f64, y f64, left f64, center f64) bool {
	return x >= left && x < left + search_button_size && y >= center - search_button_size / 2
		&& y < center + search_button_size / 2
}

// press_search_bar handles a click on the bar: the fields take the
// keyboard, and the buttons run their actions.
fn (mut editor Editor) press_search_bar(x f64, y f64) bool {
	layout := editor.search_bar_layout()
	top := layout.input.y
	if y < top - 6 || y >= top + editor.search_bar_extent() - 6 { return false }
	center := layout.center
	active := editor.active_tab
	for index in 0 .. 3 {
		if in_search_button(x, y, layout.options_left + index * search_button_pitch, center) {
			if index < 2 {
				editor.tabs[active].search_options = toggled_search_options(editor.tabs[active].search_options,
					if index == 0 { u64(`c`) } else { u64(`w`) })
				editor.select_closest_search_match()
			}
			editor.needs_redraw = true
			return true
		}
	}
	if contains_point(layout.input, x, y) {
		editor.focus_search_field(false)
		return true
	}
	if in_search_button(x, y, layout.modes_left, center) {
		editor.toggle_search_replace()
		return true
	}
	if in_search_button(x, y, layout.divider + 9, center) || in_search_button(x, y, layout.divider + 9 + search_button_size, center) {
		editor.select_adjacent_search_match(x < layout.divider + 9 + search_button_size)
		return true
	}
	if in_search_button(x, y, layout.right - 8 - search_button_size, center) {
		editor.cancel_prompt()
		return true
	}
	if editor.search_replace {
		replace_center := center + search_replace_height
		if contains_point(editorplatform.Rect{ ...layout.input, y: layout.input.y + search_replace_height }, x, y) {
			editor.focus_search_field(true)
			return true
		}
		for index in 0 .. 2 {
			if in_search_button(x, y, layout.modes_left + index * search_button_pitch, replace_center) {
				editor.replace_search_match(index == 1)
				return true
			}
		}
	}
	return true
}

fn (mut editor Editor) draw_search_bar() ! {
	layout := editor.search_bar_layout()
	right := layout.right
	center := layout.center
	theme := editor.theme
	input := layout.input
	editor.window.stroke_rounded_rect(input, search_input_radius, theme.border)!
	options := editor.tabs[editor.active_tab].search_options
	option_icons := [editorplatform.UiIcon.case_sensitive, .whole_word, .regex]
	toggled := [!options.ignore_case, options.whole_word, false]
	options_left := layout.options_left
	for index, icon in option_icons {
		x := options_left + index * search_button_pitch
		editor.draw_search_button(icon, x, center, toggled[index], true)!
	}
	// The query editor's text starts about 4 points into its column; 3.75
	// matches Zed's glyph positions best in captures.
	query := editor.search_bar_query()
	defer { drop_owned(query) }
	no_matches := query.len > 0 && editor.tabs[editor.active_tab].search_highlights.count() == 0
	editor.draw_search_field(&query, !editor.search_in_replace, 'Search…', if no_matches { theme.error_color } else { theme.foreground },
		input.x + 12.75, center, options_left - input.x - 12.75)!

	mut x := layout.modes_left
	modes := [editorplatform.UiIcon.replace, .quote, .select_all]
	for mode in modes {
		editor.draw_search_button(mode, x, center, mode == .replace && editor.search_replace, true)!
		x += search_button_pitch
	}
	if editor.search_replace {
		// The replace row: its input and Replace Next and Replace All.
		replace_center := center + search_replace_height
		replace_input := editorplatform.Rect{ ...input, y: input.y + search_replace_height }
		editor.window.stroke_rounded_rect(replace_input, search_input_radius, theme.border)!
		replacement := editor.search_bar_replacement()
		defer { drop_owned(replacement) }
		editor.draw_search_field(&replacement, editor.search_in_replace, 'Replace with…', theme.foreground, replace_input.x + 12.75,
			replace_center, replace_input.width - 1 - 4 - 12.75)!
		editor.draw_search_button(.replace_next, input.x + input.width + 8, replace_center, false, true)!
		editor.draw_search_button(.replace_all, input.x + input.width + 8 + search_button_pitch, replace_center, false, true)!
	}
	divider := layout.divider
	editor.window.fill_rect(editorplatform.Rect{ x: divider, y: center - 10, width: 1, height: 20 }, theme.border_variant)!
	index := editor.search_bar_active_index()
	count := editor.tabs[editor.active_tab].search_highlights.count()
	navigation := index >= 0
	editor.draw_search_button(.chevron_left, divider + 9, center, false, navigation)!
	editor.draw_search_button(.chevron_right, divider + 9 + search_button_size, center, false, navigation)!
	label := if query.len > 0 && navigation { '${index + 1}/${count}' } else { '0/0' }
	editor.window.draw_ui_text(&label, divider + 9 + 2 * search_button_size + 8, center - search_count_top,
		search_count_size, if navigation { theme.foreground } else { theme.text_placeholder })!
	editor.draw_search_button(.close, right - 8 - search_button_size, center, false, true)!
}

// The count's text box starts this far above the row's center.
const search_count_top = 8.5

// draw_search_button draws a square icon button whose left edge is x,
// centered on the row. A toggled one's icon uses the accent color.
fn (mut editor Editor) draw_search_button(icon editorplatform.UiIcon, x f64, center f64, toggled bool, enabled bool) ! {
	icon_size := search_icon_size
	inset := (search_button_size - icon_size) / 2
	color := if !enabled {
		editor.theme.text_placeholder
	} else if toggled {
		editor.theme.accent
	} else {
		editor.theme.foreground
	}
	editor.window.draw_ui_icon(icon, x + inset, center - icon_size / 2, icon_size, color)!
}

// draw_search_field draws a field in the buffer font, or its placeholder,
// with the caret and selection when it has the keyboard.
fn (mut editor Editor) draw_search_field(text &string, focused bool, placeholder string, color editorplatform.Color, x f64, center f64, width f64) ! {
	line_top := center - search_query_line_height / 2
	bounds := editorplatform.Rect{ x: x, y: line_top - 2, width: fmax(1, width), height: search_query_line_height + 4 }
	editor.window.push_clip(bounds)!
	caret := if focused { editor.window.caret_x(text, search_query_size, editor.prompt_cursor)! } else { 0.0 }
	scroll := if focused { prompt_input_scroll(width, caret) } else { 0.0 }
	left := x - scroll
	// A prompt's selection runs from its start, as when a query is seeded.
	if focused && editor.prompt_selection_end > 0 {
		end := editor.window.caret_x(text, search_query_size, editor.prompt_selection_end)!
		editor.window.fill_rect(editorplatform.Rect{ x: left, y: line_top, width: end, height: search_query_line_height },
			editor.theme.text_selection)!
	}
	text_top := center - search_query_text_top
	if text.len == 0 {
		editor.window.draw_text(&placeholder, left, text_top, search_query_size, editor.theme.text_placeholder)!
	} else {
		editor.window.draw_text(text, left, text_top, search_query_size, color)!
	}
	if focused {
		editor.window.fill_rect(editorplatform.Rect{ x: left + caret, y: line_top, width: 2, height: search_query_line_height },
			editor.theme.accent)!
	}
	editor.window.pop_clip()!
}

// The query's line box is centered in the row, and GPUI centers the font's
// ascent and descent in it, which fill its 1.3 line height.
const search_query_text_top = search_query_line_height / 2

// search_field_center is the window point at the middle of the query or
// the replacement, for tests.
pub fn (editor &Editor) search_field_center(replace bool) (f64, f64) {
	layout := editor.search_bar_layout()
	y := layout.center + if replace { search_replace_height } else { 0.0 }
	return layout.input.x + layout.input.width / 2, title_bar_band + y
}
