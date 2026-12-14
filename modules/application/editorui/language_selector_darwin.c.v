// SPDX-License-Identifier: GPL-3.0-or-later
module editorui

import modules.application.editorapp
import modules.platform.native.editorplatform
import modules.search.fuzzymatcher
import math

// Zed 1.31.0's language selector (Cmd+K M, or the status bar's language):
// a Picker 34 rems wide listing the languages that aren't hidden, each in
// a sparse inset row after its file icon in the muted color, with the
// buffer's own marked `(current)` and selected while the query is empty.
// The list is at most 24 rems tall and scrolls to keep the selection in
// view. Confirming sets the buffer's language.
const language_row_height = 30.5
const language_icon_left = 6.0
const language_icon_size = 16.0
const language_label_gap = 6.0

// tab_language is the active buffer's language name: one chosen in the
// selector, or the one its path gives.
fn (editor &Editor) tab_language(index int) string {
	if editor.tabs[index].language_name.len > 0 { return editor.tabs[index].language_name.clone() }
	return zed_language_name(&editor.tabs[index].document.path)
}

// language_current is the active buffer's language's place in the list.
fn (editor &Editor) language_current() int {
	name := editor.tab_language(editor.active_tab)
	defer { drop_owned(name) }
	for index, language in editorapp.zed_languages {
		if language.name == name { return index }
	}
	return -1
}

fn (mut editor Editor) begin_language_selector() {
	if editor.search_view_active() { return }
	mut candidates := []fuzzymatcher.StringCandidate{}
	for index, language in editorapp.zed_languages {
		candidates << fuzzymatcher.string_candidate(index, language.name)
	}
	editor.language_picker = FuzzyPicker{ candidates: candidates }
	editor.begin_prompt(.language_selector, ''.to_owned())
	editor.reset_language_matches()
}

// reset_language_matches matches the query; an empty one lists every
// language with the buffer's selected.
fn (mut editor Editor) reset_language_matches() {
	query := editor.prompt_text.clone()
	defer { drop_owned(query) }
	editor.language_picker.reset_matches(&query, 0)
	if query.len == 0 {
		current := editor.language_current()
		if current >= 0 { editor.language_picker.selected = current }
	}
	editor.language_picker.scroll = -1
}

// confirm_language sets the buffer's language, which its highlighting and
// the status bar then follow.
fn (mut editor Editor) confirm_language(index int) {
	if index < 0 || index >= editor.language_picker.matches.len {
		editor.dismiss_prompt()
		return
	}
	language := editorapp.zed_languages[editor.language_picker.matches[index].id]
	active := editor.active_tab
	editor.tabs[active].language_name = language.name.clone()
	editor.tabs[active].highlights.force_language(language.name)
	editor.dismiss_prompt()
	editor.changed()
}

struct LanguageSelectorLayout {
	rect     editorplatform.Rect
	list_top f64
	list_h   f64
	scroll   f64
}

// language_selector_layout places the picker; its list scrolls by points
// so the selected row ends inside its bottom padding, as a uniform list
// scrolled to it does.
fn (mut editor Editor) language_selector_layout() LanguageSelectorLayout {
	count := editor.language_picker.matches.len
	content := 2 * zed_palette_list_padding + count * language_row_height
	list_h := fmin(zed_palette_list_max, content)
	height := 1 + zed_palette_query_height + 1 + list_h + 1
	width := fmin(zed_finder_width, f64(editor.width) - 16)
	rect := editorplatform.Rect{
		x: math.round((editor.width - width) / 2)
		y: zed_modal_top - title_bar_band
		width: width
		height: height
	}
	selected := editor.language_picker.selected
	mut scroll := fmax(0, editor.language_picker.scroll)
	if count > 0 {
		row_top := zed_palette_list_padding + selected * language_row_height
		row_bottom := row_top + language_row_height
		if editor.language_picker.scroll < 0 || row_bottom > scroll + list_h - zed_palette_list_padding {
			scroll = fmax(0, row_bottom + zed_palette_list_padding - list_h)
		}
		if row_top - zed_palette_list_padding < scroll { scroll = row_top - zed_palette_list_padding }
	}
	scroll = fmax(0, fmin(scroll, content - list_h))
	editor.language_picker.scroll = scroll
	return LanguageSelectorLayout{
		rect: rect
		list_top: rect.y + 1 + zed_palette_query_height + 1
		list_h: list_h
		scroll: scroll
	}
}

fn (mut editor Editor) click_language_selector(x f64, y f64) {
	layout := editor.language_selector_layout()
	if !contains_point(layout.rect, x, y) {
		editor.cancel_prompt()
		return
	}
	if y < layout.list_top || y >= layout.list_top + layout.list_h { return }
	index := int(math.floor((y - layout.list_top + layout.scroll - zed_palette_list_padding) / language_row_height))
	if index >= 0 && index < editor.language_picker.matches.len { editor.confirm_language(index) }
}

fn (mut editor Editor) draw_language_selector() ! {
	layout := editor.language_selector_layout()
	rect := layout.rect
	theme := editor.theme
	editor.window.draw_modal_surface(rect, button_tooltip_radius, theme.panel, theme.border_variant,
		editor.window.prefers_dark_appearance())!
	editor.window.push_clip(rect)!
	query := editor.prompt_text.clone()
	defer { drop_owned(query) }
	placeholder := 'Select a language…'
	editor.draw_ui_field(&query, &placeholder, rect.x + 1 + 10,
		rect.y + 1 + (zed_palette_query_height - zed_palette_query_line_height) / 2, zed_palette_query_line_height, 0,
		theme.foreground)!
	editor.window.fill_rect(editorplatform.Rect{ x: rect.x + 1, y: layout.list_top - 1, width: rect.width - 2, height: 1 },
		theme.border_variant)!
	editor.window.push_clip(editorplatform.Rect{ x: rect.x + 1, y: layout.list_top, width: rect.width - 2, height: layout.list_h })!
	row_left := rect.x + 1 + 4
	row_right := rect.x + rect.width - 5.0
	current := editor.tab_language(editor.active_tab)
	defer { drop_owned(current) }
	count := editor.language_picker.matches.len
	for index in 0 .. count {
		y := layout.list_top + zed_palette_list_padding + index * language_row_height - layout.scroll
		if y + language_row_height < layout.list_top || y > layout.list_top + layout.list_h { continue }
		if index == editor.language_picker.selected {
			starts := [row_left]
			ends := [row_right]
			editor.window.fill_selection(y, language_row_height, 4, &starts, &ends, theme.selection)!
		}
		language := editorapp.zed_languages[editor.language_picker.matches[index].id]
		icon_x := row_left + language_icon_left
		editor.window.draw_project_icon(&language.suffix, false, false, icon_x, y + (language_row_height - language_icon_size) / 2,
			theme.muted)!
		label := if language.name == current { '${language.name} (current)' } else { language.name.clone() }
		positions := if index < editor.language_picker.positions.len { editor.language_picker.positions[index].clone() } else { []int{} }
		editor.draw_highlighted_ui_text(&label, &positions, icon_x + language_icon_size + language_label_gap, y, language_row_height)!
		drop_owned(label)
		drop_owned(positions)
	}
	editor.window.pop_clip()!
	editor.window.pop_clip()!
}

// status_language_point is the window point at the middle of the status
// bar's language, and the language, for tests.
pub fn (mut editor Editor) status_language_point() !(f64, f64, string) {
	document := &editor.tabs[editor.active_tab].document
	_, bounds := editor.zed_status_labels(document.position(document.cursor))!
	return bounds.x + bounds.width / 2, title_bar_band + f64(editor.height) - status_bar_height / 2, editor.zed_status_language()
}
