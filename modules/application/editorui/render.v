// SPDX-License-Identifier: GPL-3.0-or-later
// The native layout supplies text, cursor geometry and mouse hit testing.
module editorui

import modules.application.editorapp
import math
import modules.platform.native.editorplatform

pub fn (mut editor Editor) frame() ! {
	$if macos {
		editor.refresh_search_query_rows()
		editor.sync_search_view_focus()
		editor.refresh_selection_occurrences()
	}
	editor.reveal_folded_caret()
	if editor.follow_cursor { editor.ensure_visible()! }
	$if macos {
		editor.theme = macos_editor_theme(editor.window.prefers_dark_appearance())
	}
	editor.window.begin_frame(editor.theme.background)!
	editor.draw_title_bar()!
	scale := editor.window.scale()
	// The workspace keeps its coordinates below the title bar.
	editor.window.push_origin(0, title_bar_band)!
	active := editor.active_tab
	title := editor.tab_title(active) + (if editor.tab_dirty(active) { ' *' } else { '' })
	window_title := 'Zed V — ' + title
	if !editor.window.is_headless() { editor.window.set_title(&window_title)! }
	editor.draw_tabs()!
	$if macos {
		if editor.search_view_active() {
			editor.draw_search_view_frame()!
			return
		}
	}
	editor.draw_toolbar()!
	editor.window.fill_rect(editorplatform.Rect{ x: editor.editor_left(), y: editor.text_view_top() - 1,
		width: editor.editor_right() - editor.editor_left(), height: 1 }, editor.theme.border_variant)!
	editor.draw_project()!
	viewport := editorplatform.Rect{
		x: editor.text_view_left()
		y: editor.text_view_top()
		width: editor.text_view_width()
		height: editor.text_view_height()
	}
	cursor := editor.tabs[active].document.position(editor.tabs[active].document.cursor)
	mut other_targets := map[int]int{}
	preview := if editor.prompt == .go_to_line {
		if query := editor.line_query(cursor) { ?LinePreview(editor.line_preview(&query, mut other_targets)!) } else { none }
	} else if editor.prompt == .file_symbol_picker {
		$if macos {
			if editor.zed_outline_previewing() { ?LinePreview(editor.zed_outline_preview()!) } else { none }
		} $else {
			?LinePreview(none)
		}
	} else {
		?LinePreview(none)
	}
	scroll_x := if target := preview { target.scroll_x } else { editor.tabs[active].scroll_x }
	lines := if target := preview {
		range_end := if target.selects_range { ?int(target.last_row) } else { none }
		mut top := editor.navigation_top(target.line, range_end)!
		if other_targets.len > 0 {
			mut first_target := target.offset
			mut last_target := target.offset
			for _, offset in other_targets {
				first_target = imin(first_target, offset)
				last_target = imax(last_target, offset)
			}
			top = editor.fit_caret_rows(top, first_target, last_target)!
		}
		editor.display_lines_from(top)!
	} else {
		editor.visible_display_lines()!
	}
	defer { drop_owned(lines) }
	query := if editor.prompt == .find {
		editor.search_bar_query()
	} else if editor.prompt == .replace_query {
		editor.prompt_text.clone()
	} else {
		// Zed clears the matches when its search bar closes.
		$if macos { ''.to_owned() } $else { editor.tabs[active].search_query.clone() }
	}
	defer { drop_owned(query) }
	editor.tabs[active].search_highlights.prepare(&editor.tabs[active].document, &query, editor.tabs[active].search_options)
	selected := editor.tabs[active].document.selection_range()
	first := lines[0]
	last := lines.last()
	first_offset := editor.tabs[active].document.line_start(first.row) + first.start
	last_offset := editor.tabs[active].document.line_start(last.row) + last.end
	matches := editor.tabs[active].search_highlights.visible_ranges(first_offset, last_offset)
	defer { drop_owned(matches) }
	// The search bar's active match has its own background.
	active_index := if editor.search_bar_shown() { editor.tabs[active].search_highlights.active_index(editor.tabs[active].document.cursor) } else { -1 }
	active_match := if active_index >= 0 {
		editor.tabs[active].search_highlights.range(active_index)
	} else {
		editorapp.SelectionRange{ start: -1, end: -1 }
	}
	editor.tabs[active].highlights.prepare(&editor.tabs[active].document, last.row + 1)
	if !editor.tabs[active].brackets_ready {
		current := editor.tabs[active].document.selection_range()
		if opened := editor.tabs[active].first_selection {
			if opened != current { editor.tabs[active].brackets_ready = true }
		} else {
			editor.tabs[active].first_selection = current
			editor.tabs[active].opened_revision = editor.tabs[active].document.revision()
			// Opening at a location selects it, as Zed's open does.
			if current.start != 0 || current.end != 0 { editor.tabs[active].brackets_ready = true }
		}
	}
	if !editor.tabs[active].symbols_ready {
		if opened := editor.tabs[active].first_selection {
			if opened != editor.tabs[active].document.selection_range()
				|| editor.tabs[active].document.revision() != editor.tabs[active].opened_revision {
				editor.tabs[active].symbols_ready = true
			}
		}
	}
	brackets := if editor.tabs[active].brackets_ready && editor.focused && !editor.project.focused && editor.prompt == .none {
		$if macos {
			editor.tabs[active].highlights.enclosing_bracket_highlight(&editor.tabs[active].document)
		} $else {
			editor.tabs[active].highlights.matching_brackets(&editor.tabs[active].document)
		}
	} else {
		?editorapp.BracketMatch(none)
	}
	active_rows := editor.active_line_rows()
	defer { drop_owned(active_rows) }
	show_active_line := editor.theme.active_line.a > 0 && active_rows.len > 0
	if preview != none || show_active_line {
		for index, line in lines {
			is_preview := if target := preview {
				(line.row >= target.line.row && line.row <= target.last_row) || line.row in other_targets
			} else { false }
			if !is_preview && (!show_active_line || line.row !in active_rows) { continue }
			y := viewport.y + f64(index) * editor.line_height
			editor.window.fill_rect(editorplatform.Rect{
				x: editor.editor_left()
				y: y
				// Zed's highlight continues under the scrollbar.
				width: $if macos { f64(editor.editor_right() - editor.editor_left()) } $else { viewport.x + viewport.width - editor.editor_left() }
				height: fmax(0, fmin(editor.line_height, viewport.y + viewport.height - y))
			}, if is_preview { editor.theme.panel } else { editor.theme.active_line })!
		}
	}
	// Zed paints text across its text hitbox, under the overlaid scrollbar;
	// only the wrap width and visible columns leave the scrollbar's room.
	text_clip := $if macos {
		editorplatform.Rect{ x: viewport.x, y: viewport.y, width: fmax(1, f64(editor.editor_right()) - viewport.x), height: viewport.height }
	} $else {
		viewport
	}
	editor.window.push_clip(text_clip)!
	$if macos {
		editor.draw_indent_guides(&lines, viewport, scroll_x, cursor.row, scale)!
	}
	caret := if target := preview {
		// Zed's editor shows no caret while the modal has the keyboard.
		if target.selects_range || $if macos { true } $else { false } { ?DisplayLine(none) } else { ?DisplayLine(target.line) }
	} else if editor.focused && !editor.project.focused && editor.caret_visible && editor.prompt == .none
		&& !editor.text_drag.moved && cursor.row >= first.row && cursor.row <= last.row {
		?DisplayLine(editor.caret_display_line()!)
	} else {
		?DisplayLine(none)
	}
	caret_offset := if target := preview { target.offset } else { editor.tabs[active].document.cursor }
	// Zed marks the other occurrences of a single selection's text.
	occurrence := if preview == none { editor.selection_occurrence_query() } else { ''.to_owned() }
	defer { drop_owned(occurrence) }
	mut preview_caret := ?editorplatform.Rect(none)
	mut preview_carets := []editorplatform.Rect{}
	// Toggle Search Selection's ranges, under the matches.
	within := if editor.search_bar_shown() { editor.tabs[active].search_highlights.within() } else { []editorapp.SelectionRange{} }
	defer { drop_owned(within) }
	$if macos {
		// Zed paints the highlights, then the selections, then the text.
		for index, line in lines {
			y := viewport.y + f64(index) * editor.line_height
			text := editor.display_text(line)
			start := editor.tabs[active].document.line_start(line.row) + line.start
			occurrences := occurrences_in(&text, start, &occurrence, selected)
			editor.draw_line_backgrounds(&text, line, start, y, scroll_x, &within, &matches, active_match, &occurrences, brackets)!
			drop_owned(occurrences)
			drop_owned(text)
		}
		if preview == none && selected.end > selected.start {
			editor.draw_zed_selection(&lines, viewport, scroll_x, selected)!
		}
		if preview == none { editor.draw_other_selections(&lines, viewport, scroll_x, true, false)! }
	}
	for index, line in lines {
		y := viewport.y + f64(index) * editor.line_height
		text := editor.display_text(line)
		defer { drop_owned(text) }
		start := editor.tabs[active].document.line_start(line.row) + line.start
		end := start + text.len
		occurrences := occurrences_in(&text, start, &occurrence, selected)
		defer { drop_owned(occurrences) }
		$if !macos {
			editor.draw_line_backgrounds(&text, line, start, y, scroll_x, &within, &matches, active_match, &occurrences, brackets)!
			newline := line.end == line.line_end && selected.end > end
			if selected.end > start && (selected.start < end || (selected.start == end && newline))
				&& selected.end > selected.start {
				editor.draw_range(&text, imax(start, selected.start) - start, imin(end, selected.end) - start, y, scroll_x, editor.theme.text_selection, newline)!
			}
		}
		spans := editor.tabs[active].highlights.visible_spans(line.row, line.start, line.end)
		defer { drop_owned(spans) }
		colors := spans.map(editorplatform.TextColor{
			start: imax(line.start, it.start) - line.start
			end:   imin(line.end, it.end) - line.start
			rgb:   editor.theme.syntax_color(it.kind)
			// One's `emphasis.strong` is bold and its `link_text` italic.
			bold:   it.kind == .strong
			italic: it.kind == .link_text
		})
		defer { drop_owned(colors) }
		$if macos {
			mut backgrounds := editor.highlight_backgrounds(&matches, active_match, selected, preview == none, start, end)
			defer { drop_owned(backgrounds) }
			for found in occurrences {
				backgrounds << HighlightBackground{ start: found.start - start, end: found.end - start, color: editor.theme.occurrence }
			}
			if backgrounds.len > 0 {
				adjusted := contrast_spans(text.len, &colors, color_rgb(editor.theme.buffer_foreground),
					&backgrounds, editor.theme.background)
				defer { drop_owned(adjusted) }
				editor.window.draw_colored_text(&text, viewport.x - scroll_x,
					y + editor.text_baseline_padding(scale), editor.font_size, editor.theme.buffer_foreground, &adjusted)!
			} else {
				editor.window.draw_colored_text(&text, viewport.x - scroll_x,
					y + editor.text_baseline_padding(scale), editor.font_size, editor.theme.buffer_foreground, &colors)!
			}
		} $else {
			editor.window.draw_colored_text(&text, viewport.x - scroll_x,
				y + editor.text_baseline_padding(scale), editor.font_size, editor.theme.buffer_foreground, &colors)!
		}
		$if macos {
			if preview == none && selected.end > selected.start {
				editor.draw_selected_whitespace(&text, start, selected, viewport.x - scroll_x, y)!
			}
		}
		editor.draw_fold_placeholder(line, y, scroll_x)!
		caret_height := $if macos { editor.line_height } $else { editor.line_height - 3 }
		if caret_line := caret {
			if caret_line == line {
				x := editor.display_caret_x(&text, caret_offset - start, scroll_x)!
				rect := editorplatform.Rect{ x: x, y: y, width: 2, height: caret_height }
				editor.window.fill_rect(rect, editor.theme.accent)!
				if preview != none {
					preview_caret = rect
					if other_targets.len > 0 { preview_carets << rect }
				}
			} else if offset := other_targets[line.row] {
				if offset >= start && (offset < end || (offset == end && line.end == line.line_end)) {
					x := editor.display_caret_x(&text, offset - start, scroll_x)!
					rect := editorplatform.Rect{ x: x, y: y, width: 2, height: caret_height }
					editor.window.fill_rect(rect, editor.theme.accent)!
					preview_carets << rect
				}
			}
		}
		if target := editor.text_drag.target {
			if target.line == line {
				x := editor.display_caret_x(&text, target.range.start - start, scroll_x)!
				editor.window.fill_rect(editorplatform.Rect{ x: x, y: y, width: 2, height: caret_height }, editor.theme.accent)!
			}
		}
	}
	if preview == none && editor.focused && !editor.project.focused && editor.caret_visible && editor.prompt == .none
		&& !editor.text_drag.moved {
		editor.draw_other_selections(&lines, viewport, scroll_x, false, true)!
	}
	editor.window.pop_clip()!
	editor.draw_gutter(&lines, cursor.row, viewport)!
	editor.draw_runnables(&lines, viewport)!
	editor.draw_fold_toggles(&lines, viewport)!
	vertical_scrollbar := editor.document_scrollbar_layout(first)
	carets_in_view := cursor.row >= first.row && cursor.row <= last.row && editor.carets_in_view(first.row, last.row)
	if editor.scrollbar_visible(carets_in_view) {
		editor.draw_vertical_scrollbar(vertical_scrollbar, cursor.row)!
	}
	horizontal_limit := editor.horizontal_scrollbar_limit(&lines, scroll_x)!
	// Zed shows its horizontal scrollbar with the vertical one.
	if $if macos { editor.scrollbar_visible(carets_in_view) } $else { true } {
		editor.draw_scrollbar(editor.horizontal_scrollbar_layout(horizontal_limit, scroll_x), .horizontal)!
	}
	editor.draw_status_bar(cursor)!
	if editor.prompt == .go_to_line {
		preferred := editor.line_prompt_bounds(preview_caret)
		editor.draw_line_prompt(cursor, preview, editor.clear_line_prompt_bounds(preferred, &preview_carets))!
	} else if editor.prompt != .none && !editor.native_file_confirmation && !editor.is_inline_project_name() {
		editor.draw_prompt()!
	}
	editor.tabs[active].drawn = true
	// macOS shows Zed's tooltip for project entries too.
	$if macos { editor.draw_button_tooltip()! } $else { editor.draw_project_tooltip()! }
	editor.draw_project_copy_error()!
	editor.window.pop_clip()!
	editor.window.present()!
	editor.needs_redraw = false
}

// is_active_row follows Zed's active rows: on macOS every row from the
// selection's first row to its last, inclusive; elsewhere the caret's row.
fn (editor &Editor) is_active_row(row int, cursor_row int) bool {
	$if macos {
		document := editor.document()
		// Every selection's rows are active.
		for selection in document.selections() {
			selected := selection.range()
			if row >= document.position(selected.start).row && row <= document.position(selected.end).row {
				return true
			}
		}
		return false
	}
	return row == cursor_row
}

fn (mut editor Editor) draw_gutter(lines &[]DisplayLine, cursor_row int, viewport editorplatform.Rect) ! {
	active := editor.active_tab
	hidden := editor.tabs[active].hide_line_numbers
	bookmarks := editor.tabs[active].document.bookmark_rows()
	defer { drop_owned(bookmarks) }
	if hidden && bookmarks.len == 0 { return }
	left := editor.editor_left()
	// Zed's gutter runs to the text, so line number glyphs are not cut at
	// their right edge.
	width := $if macos { viewport.x - left } $else { fmin(57, viewport.x - left) }
	editor.window.push_clip(editorplatform.Rect{ x: left, y: viewport.y, width: width, height: viewport.height })!
	relative := editor.tabs[active].relative_numbers
	for index, line in lines {
		if line.start > 0 { continue }
		y := viewport.y + f64(index) * editor.line_height
		if line.row in bookmarks {
			editor.window.fill_rect(editorplatform.Rect{ x: left + 4, y: y + 4, width: 4, height: editor.line_height - 8 }, editor.theme.accent)!
		}
		if hidden { continue }
		row_number := if relative && line.row != cursor_row {
			imax(line.row - cursor_row, cursor_row - line.row)
		} else {
			line.row + 1
		}
		number := row_number.str()
		size := $if macos { editor.font_size } $else { 12.0 }
		top := $if macos { editor.text_baseline_padding(editor.window.scale()) } $else { 2.0 }
		color := if editor.is_active_row(line.row, cursor_row) { editor.theme.active_line_number } else { editor.theme.line_number }
		metrics := editor.window.measure_text(&number, size)!
		editor.window.draw_text(&number, editor.line_numbers_right() - metrics.width, y + top, size, color)!
	}
	editor.window.pop_clip()!
}

// GPUI places glyphs at device-pixel origins, so Zed's baseline is the
// centered baseline rounded down to the backing scale.
fn (editor &Editor) text_baseline_padding(scale f64) f64 {
	$if macos {
		if scale > 0 && editor.text_ascent > 0 {
			return math.floor((editor.text_top_padding + editor.text_ascent) * scale) / scale - editor.text_ascent
		}
	}
	return editor.text_top_padding
}

fn (mut editor Editor) draw_range(text &string, start int, end int, y f64, scroll_x f64, color editorplatform.Color, newline bool) ! {
	if end < start { return }
	a := editor.window.caret_x(text, editor.font_size, start)!
	b := editor.window.caret_x(text, editor.font_size, end)!
	width := fmax(if newline { editor.line_break_selection_width() } else { 0 }, (if a > b {
		a - b
	} else {
		b - a
	}))
	editor.window.fill_rect(editorplatform.Rect{
		x:      editor.text_view_left() + fmin(a, b) - scroll_x
		y:      y
		width:  width
		height: editor.line_height
	}, color)!
}

fn (mut editor Editor) draw_prompt() ! {
	if editor.search_bar_shown() { return }
	if editor.is_context_menu() {
		editor.draw_context_menu()!
		return
	}
	if editor.prompt == .command_palette {
		editor.draw_command_palette()!
		return
	}
	if editor.is_tab_picker() {
		editor.draw_tab_picker()!
		return
	}
	if editor.prompt == .bookmark_picker {
		editor.draw_bookmark_picker()!
		return
	}
	if editor.prompt == .file_symbol_picker {
		editor.draw_file_symbol_picker()!
		return
	}
	$if macos {
		if editor.prompt == .language_selector {
			editor.draw_language_selector()!
			return
		}
	}
	$if macos {
		if editor.prompt == .tab_switcher {
			editor.draw_tab_switcher()!
			return
		}
	}
	if editor.prompt == .line_ending {
		editor.draw_line_ending_menu()!
		return
	}
	if editor.prompt == .file_picker {
		editor.draw_file_picker()!
		return
	}
	if editor.prompt == .project_search {
		editor.draw_project_search()!
		return
	}
	width := fmin(680, fmax(220, f64(editor.width) - 48))
	left := (f64(editor.width) - width) / 2
	top := fmax(48, f64(editor.height) * 0.25)
	search_prompt := editor.is_buffer_search_prompt()
	height := if search_prompt { 179 } else { 161 }
	editor.window.fill_rect(editorplatform.Rect{ x: left - 1, y: top - 1, width: width + 2, height: height + 2 }, editor.theme.accent)!
	editor.window.fill_rect(editorplatform.Rect{ x: left, y: top, width: width, height: height }, editor.theme.panel)!
	title := match editor.prompt {
		.open { 'Open file or folder' }
		.new_project_file { 'New File in Project' }
		.new_project_folder { 'New Folder in Project' }
		.rename_project_entry { 'Rename Project Entry' }
		.move_project_entry { 'Move Project Entry' }
		.save_as { 'Save as' }
		.find { 'Find text' }
		.bookmark_label { 'Bookmark Label' }
		.replace_query { 'Replace — find text' }
		.replace_value { 'Replace — new text' }
		.confirm_discard { 'Save your changes?' }
		.confirm_overwrite { 'Replace the existing file?' }
		.confirm_reload { 'Discard changes and reload?' }
		.confirm_clear_navigation_history { 'Clear history?' }
		else { '' }
	}
	editor.window.draw_ui_text(&title, left + 20, top + 16, 17, editor.theme.foreground)!
	if editor.prompt == .confirm_clear_navigation_history {
		lines := ['Back and Forward locations', 'Recently opened files', 'Recently closed tabs']!
		for index in 0 .. lines.len {
			editor.window.draw_ui_text(&lines[index], left + 20, top + 48 + 18 * index, 12, editor.theme.muted)!
		}
		choices := 'Y  Clear history     Esc  Cancel'
		editor.window.draw_ui_text(&choices, left + 20, top + 115, 13, editor.theme.foreground)!
		return
	}
	if editor.prompt in [.confirm_discard, .confirm_reload] {
		message := editor.tab_title(editor.active_tab)
		choices := if editor.prompt == .confirm_reload {
			'R  Reload       Esc  Cancel'
		} else {
			'S  Save       D  Discard       Esc  Cancel'
		}
		editor.window.push_clip(editorplatform.Rect{ x: left + 20, y: top + 52, width: width - 40, height: 36 })!
		editor.window.draw_ui_text(&message, left + 20, top + 56, 14, editor.theme.muted)!
		editor.window.pop_clip()!
		editor.window.draw_ui_text(&choices, left + 20, top + 106, 14, editor.theme.foreground)!
		return
	}
	if editor.prompt == .confirm_overwrite {
		message := editor.pending_save_path.clone()
		choices := 'Y  Replace       N  Choose another path       Esc  Cancel'
		editor.window.push_clip(editorplatform.Rect{ x: left + 20, y: top + 52, width: width - 40, height: 36 })!
		editor.window.draw_ui_text(&message, left + 20, top + 56, 14, editor.theme.muted)!
		editor.window.pop_clip()!
		editor.window.draw_ui_text(&choices, left + 20, top + 106, 13, editor.theme.foreground)!
		return
	}
	editor.draw_prompt_field(left, top, width)!
	modifier := editorplatform.shortcut_modifier()
	hint := if editor.prompt == .replace_value {
		'Enter  Replace next     ${modifier}+Enter  Replace all     Esc  Close'
	} else if editor.prompt in [.new_project_file, .new_project_folder] {
		'Project-relative path     Enter  Create     Esc  Cancel'
	} else if editor.prompt == .rename_project_entry {
		'New name     Enter  Rename     Esc  Cancel'
	} else if editor.prompt == .move_project_entry {
		'Project-relative destination     Enter  Move     Esc  Cancel'
	} else {
		'Enter  Confirm     Esc  Cancel     ${modifier}+V  Paste'
	}
	editor.window.draw_ui_text(&hint, left + 20, top + 108, 12, editor.theme.muted)!
	if search_prompt {
		active := editor.active_tab
		count := editor.tabs[active].search_highlights.count()
		noun := if count == 1 { 'match' } else { 'matches' }
		whole_word, case_hint := search_option_labels(editor.tabs[active].search_options, modifier)
		word_hint := '${count} ${noun}   ·   ${whole_word}'
		editor.window.push_clip(editorplatform.Rect{ x: left + 20, y: top + 132, width: width - 40, height: 44 })!
		editor.window.draw_ui_text(&word_hint, left + 20, top + 132, 12, editor.theme.muted)!
		editor.window.draw_ui_text(&case_hint, left + 20, top + 151, 12, editor.theme.muted)!
		editor.window.pop_clip()!
	}
}

fn search_option_labels(options editorapp.SearchOptions, modifier string) (string, string) {
	word_state := if options.whole_word { 'on' } else { 'off' }
	case_state := if options.ignore_case { 'off' } else { 'on' }
	return 'Whole word ${word_state}   ${modifier}+Shift+W', 'Match case ${case_state}   ${modifier}+Shift+C'
}

fn (mut editor Editor) draw_prompt_field(left f64, top f64, width f64) ! {
	editor.window.fill_rect(editorplatform.Rect{ x: left + 16, y: top + 51, width: width - 32, height: 39 }, editor.theme.background)!
	empty := ''
	editor.draw_prompt_input(editorplatform.Rect{ x: left + 20, y: top + 54, width: width - 40, height: 33 },
		16, &empty)!
}

fn (mut editor Editor) draw_prompt_input(bounds editorplatform.Rect, size f64, placeholder &string) ! {
	editor.window.push_clip(bounds)!
	text := editor.prompt_text.clone()
	defer { drop_owned(text) }
	caret := editor.window.caret_x(&text, size, editor.prompt_cursor)!
	scroll := prompt_input_scroll(bounds.width, caret)
	x := bounds.x + 2 - scroll
	if editor.prompt_selection_end > 0 {
		start := editor.window.caret_x(&text, size, editor.prompt_selection_start)!
		end := if editor.prompt_selection_end == text.len {
			editor.window.measure_text(&text, size)!.width
		} else {
			editor.window.caret_x(&text, size, editor.prompt_selection_end)!
		}
		editor.window.fill_rect(editorplatform.Rect{ x: x + fmin(start, end), y: bounds.y + 1,
			width: fmax(start, end) - fmin(start, end), height: bounds.height - 6 }, editor.theme.selection)!
	}
	if text.len == 0 && placeholder.len > 0 {
		editor.window.draw_text(placeholder, x, bounds.y + 3, size, editor.theme.muted)!
	} else {
		editor.window.draw_text(&text, x, bounds.y + 3, size, editor.theme.foreground)!
	}
	editor.window.fill_rect(editorplatform.Rect{ x: x + caret, y: bounds.y + 3, width: 2, height: bounds.height - 8 }, editor.theme.accent)!
	editor.window.pop_clip()!
}

fn prompt_input_scroll(width f64, caret f64) f64 {
	return fmax(0, caret - fmax(1, width - 30))
}

// draw_zed_selection fills the selection as Zed does: one shape with corners
// of 0.15 line heights, where a row that continues past its end extends by
// twice that (EditorElement::paint_highlighted_range).
fn (mut editor Editor) draw_zed_selection(lines &[]DisplayLine, viewport editorplatform.Rect, scroll_x f64, selected editorapp.SelectionRange) ! {
	$if macos {
		radius := 0.15 * editor.line_height
		left := editor.text_view_left() - scroll_x
		mut starts := []f64{}
		mut ends := []f64{}
		mut first_index := -1
		for index, line in *lines {
			text := editor.display_text(line)
			defer { drop_owned(text) }
			start := editor.document().line_start(line.row) + line.start
			end := start + text.len
			continues := selected.end > end
			// A selection that ends at a row's start does not cover that row.
			if selected.end <= start || selected.start > end || (selected.start == end && !continues) {
				if first_index >= 0 { break }
				continue
			}
			if first_index < 0 { first_index = index }
			a := editor.window.caret_x(&text, editor.font_size, imax(start, selected.start) - start)!
			b := if continues {
				editor.window.caret_x(&text, editor.font_size, text.len)! + 2 * radius
			} else {
				editor.window.caret_x(&text, editor.font_size, selected.end - start)!
			}
			starts << left + a
			ends << left + b
		}
		if first_index >= 0 {
			// Zed halves the selection's opacity while the editor is not focused.
			mut color := editor.theme.text_selection
			if !editor.focused || editor.project.focused || editor.prompt != .none { color = editorplatform.Color{ ...color, a: color.a * 0.5 } }
			editor.window.fill_selection(viewport.y + f64(first_index) * editor.line_height, editor.line_height, radius,
				&starts, &ends, color)!
		}
	}
}

// Zed's default whitespace_map symbols for spaces and tabs.
const zed_space_symbol = '•'
const zed_tab_symbol = '→'

// draw_selected_whitespace marks the spaces and tabs inside the selection, as
// Zed's default show_whitespaces "selection" does: the symbol at half the
// buffer font size in editor.invisible, centered on its character and laid
// out in the row like GPUI's shaped lines.
fn (mut editor Editor) draw_selected_whitespace(text &string, line_start int, selected editorapp.SelectionRange, x f64, y f64) ! {
	size := editor.font_size / 2
	mut index := 0
	for index < text.len {
		ch := (*text)[index]
		offset := line_start + index
		if (ch == ` ` || ch == `\t`) && offset >= selected.start && offset < selected.end {
			symbol := if ch == ` ` { zed_space_symbol } else { zed_tab_symbol }
			metrics := editor.window.measure_text(&symbol, size)!
			left := editor.window.caret_x(text, editor.font_size, index)!
			right := editor.window.caret_x(text, editor.font_size, index + 1)!
			inset := fmax(0, (right - left - metrics.width) / 2)
			padding := (editor.line_height - metrics.height) / 2
			editor.window.draw_text(&symbol, x + left + inset, y + padding, size, editor.theme.invisible)!
		}
		index++
	}
}

// draw_line_backgrounds paints a display line's highlights: Toggle Search
// Selection's ranges, the search matches, the selection's other
// occurrences and the bracket pair.
fn (mut editor Editor) draw_line_backgrounds(text &string, line DisplayLine, start int, y f64, scroll_x f64, within &[]editorapp.SelectionRange, matches &[]editorapp.SelectionRange, active_match editorapp.SelectionRange, occurrences &[]editorapp.SelectionRange, brackets ?editorapp.BracketMatch) ! {
	end := start + text.len
	for index in 0 .. within.len {
		range := within[index]
		newline := line.end == line.line_end && range.end > end
		if range.end > start && (range.start < end || (range.start == end && newline)) && range.end > range.start {
			editor.draw_range(text, imax(start, range.start) - start, imin(end, range.end) - start, y, scroll_x,
				editor.theme.occurrence, newline)!
		}
	}
	for index in 0 .. matches.len {
		found := matches[index]
		if found.end > start && found.start < end {
			color := if found == active_match { editor.theme.active_match } else { editor.theme.matched }
			editor.draw_range(text, imax(start, found.start) - start, imin(end, found.end) - start, y, scroll_x, color, false)!
		}
	}
	for index in 0 .. occurrences.len {
		found := occurrences[index]
		editor.draw_range(text, found.start - start, found.end - start, y, scroll_x, editor.theme.occurrence, false)!
	}
	if pair := brackets {
		for offset in [pair.source, pair.target] {
			if offset >= start && offset < end {
				editor.draw_range(text, offset - start, offset - start + 1, y, scroll_x, editor.theme.bracket_highlight, false)!
			}
		}
	}
}

// highlight_backgrounds lists the backgrounds under a display line in Zed's
// order: search matches, then the selection on top.
fn (editor &Editor) highlight_backgrounds(matches &[]editorapp.SelectionRange, active_match editorapp.SelectionRange, selected editorapp.SelectionRange, with_selection bool, start int, end int) []HighlightBackground {
	mut backgrounds := []HighlightBackground{}
	for found in matches {
		if found.end > start && found.start < end {
			color := if found == active_match { editor.theme.active_match } else { editor.theme.matched }
			backgrounds << HighlightBackground{ start: imax(start, found.start) - start, end: imin(end, found.end) - start, color: color }
		}
	}
	if with_selection && selected.end > selected.start && selected.end > start && selected.start < end {
		backgrounds << HighlightBackground{ start: imax(start, selected.start) - start, end: imin(end, selected.end) - start, color: editor.theme.text_selection }
	}
	return backgrounds
}
