// SPDX-License-Identifier: GPL-3.0-or-later
// Native file/search prompts. A failed operation preserves the document and
// the pending unsaved-change decision until the user explicitly resolves it.
module editorui

import editorapp
import editorplatform
import os

fn (mut editor Editor) begin_prompt(kind PromptKind, text string) {
	editor.search_input_drag = none
	editor.search_field_scroll = SearchFieldScroll{}
	editor.search_preferred_x = -1
	editor.cancel_paste()
	editor.clear_project_name_feedback()
	editor.prompt = kind
	editor.line_prompt_invalid = false
	editor.line_digit_edit = .none
	if kind == .go_to_line { editor.line_history_cursor = QueryHistoryCursor{} }
	editor.prompt_text = text
	editor.prompt_cursor = editor.prompt_text.len
	editor.prompt_selection_start = 0
	editor.prompt_selection_end = editor.prompt_text.len
	$if macos {
		editor.native_file_confirmation = !editor.window.is_headless() &&
			kind in [.confirm_discard, .confirm_overwrite, .confirm_reload]
	}
	editor.needs_redraw = true
}

fn (mut editor Editor) request_quit() {
	if editor.pending == .quit { return }
	editor.cancel_paste()
	editor.pending = .quit
	editor.next_close_tab = 0
	editor.finish_pending()
}

fn (mut editor Editor) finish_pending() {
	editor.cancel_paste()
	editor.dismiss_prompt()
	match editor.pending {
		.none {}
		.close_tab {
			editor.pending = .none
			editor.remove_tab(editor.active_tab)
		}
		.save_all {
			editor.save_all.saved++
			editor.advance_save_all()
		}
		.close_other_tabs, .close_tabs_to_right, .close_tabs_to_left, .close_all_tabs, .quit { editor.advance_close_tabs() }
	}
}

fn (mut editor Editor) cancel_prompt() {
	// Closing the search bar keeps its query for Find Next and turns off
	// searching within the selection.
	if editor.search_bar_shown() {
		editor.save_search_bar_fields()
		editor.clear_search_selection()
	}
	message := match editor.pending {
		.save_all { 'Save All canceled. ' + editor.save_all.summary() }
		.close_other_tabs { 'Close Other Tabs canceled.'.to_owned() }
		.close_tabs_to_right { 'Close Tabs to the Right canceled.'.to_owned() }
		.close_tabs_to_left { 'Close Tabs to the Left canceled.'.to_owned() }
		.close_all_tabs { 'Close All Tabs canceled.'.to_owned() }
		else { ''.to_owned() }
	}
	editor.dismiss_prompt()
	editor.pending = .none
	editor.pending_save_path = ''
	editor.status = message
	editor.needs_redraw = true
}

fn (mut editor Editor) dismiss_prompt() {
	editor.search_input_drag = none
	editor.search_field_scroll = SearchFieldScroll{}
	editor.clear_project_name_feedback()
	if editor.prompt == .go_to_line {
		editor.line_undo = []LinePromptEdit{}
		editor.line_redo = []LinePromptEdit{}
	}
	if editor.prompt == .command_palette { editor.commands = FuzzyPicker{} }
	if editor.is_tab_picker() { editor.tab_picker = FuzzyPicker{} }
	if editor.prompt == .bookmark_picker { editor.bookmark_picker = BookmarkPicker{} }
	if editor.prompt == .file_symbol_picker { editor.file_symbol_picker = FileSymbolPicker{} }
	if editor.prompt == .language_selector { editor.language_picker = FuzzyPicker{} }
	if editor.prompt == .file_picker { editor.file_picker = FilePicker{} }
	if editor.prompt == .project_search {
		// The search tab keeps its query and results.
		$if macos {
			if editor.search_view_tab() == none { editor.project_search = ProjectTextSearch{} }
		} $else {
			editor.project_search = ProjectTextSearch{}
		}
	}
	editor.prompt = .none
	editor.native_file_confirmation = false
	if editor.project.creation_parent != none {
		editor.project.creation_parent = none
		editor.project.rows_revision = none
		editor.rebuild_project_rows()
		editor.scroll_project(0)
	}
}

fn (mut editor Editor) save_document() {
	$if macos {
		// Saving the search tab saves the files its replacements changed.
		if editor.search_view_active() {
			saved := editor.save_search_buffers() or {
				editor.report(err.msg())
				return
			}
			noun := if saved == 1 { 'file' } else { 'files' }
			editor.report('Saved ${saved} ${noun}.')
			if editor.pending != .none { editor.finish_pending() }
			return
		}
	}
	active := editor.active_tab
	if editor.tabs[active].document.path.len == 0 {
		if editor.begin_save_as() && editor.pending != .none { editor.finish_pending() }
		return
	}
	editor.save_tab(active) or {
		editor.report(err.msg())
		return
	}
	editor.report('Saved ' + editor.tabs[active].document.path)
	if editor.pending != .none { editor.finish_pending() }
}

fn (mut editor Editor) request_reload() {
	active := editor.active_tab
	if !editor.tabs[active].document.has_saved_file() {
		editor.report('This tab has no file to reload.')
		return
	}
	if editor.tabs[active].document.is_dirty() {
		editor.begin_prompt(.confirm_reload, ''.to_owned())
		return
	}
	editor.reload_document()
}

fn (mut editor Editor) reload_document() {
	editor.dismiss_prompt()
	active := editor.active_tab
	top := editor.tabs[active].viewport_offset()
	adjusted := editor.tabs[active].document.reload_tracking(top) or {
		editor.report(err.msg())
		return
	}
	editor.tabs[active].restore_reloaded_view(adjusted)
	editor.recheck_search_tab(active)
	editor.forget_pending_search_save(&editor.tabs[active].document.path)
	editor.refresh_discarded_search_link(&editor.tabs[active].document.path)
	editor.redraw_with_caret()
	editor.report('Reloaded ' + editor.tabs[active].document.path)
}

fn (editor &Editor) prompt_anchor() int {
	if editor.prompt_selection_end == 0 { return editor.prompt_cursor }
	return if editor.prompt_cursor == editor.prompt_selection_start {
		editor.prompt_selection_end
	} else { editor.prompt_selection_start }
}

fn (mut editor Editor) select_prompt_range(anchor int, target int) {
	editor.prompt_cursor = target
	editor.prompt_selection_start = 0
	editor.prompt_selection_end = 0
	if target != anchor {
		editor.prompt_selection_start = imin(anchor, target)
		editor.prompt_selection_end = imax(anchor, target)
	}
	editor.needs_redraw = true
}

fn (mut editor Editor) move_prompt_cursor(key u64, extend bool, by_word bool) ! {
	at := editor.prompt_cursor
	left := key == editorplatform.key_left
	target := if key == editorplatform.key_home {
		(editor.prompt_text[..at].last_index('\n') or { -1 }) + 1
	} else if key == editorplatform.key_end {
		editor.prompt_text.index_after('\n', at) or { editor.prompt_text.len }
	} else if editor.prompt_selection_end > 0 && !extend {
		if left { editor.prompt_selection_start } else { editor.prompt_selection_end }
	} else if by_word {
		motion := if editor.prompt == .go_to_line { WordMotion.address } else { WordMotion.word }
		editor.line_word_target(&editor.prompt_text, at, if left { -1 } else { 1 }, motion)!
	} else {
		editor.window.cluster_boundary(&editor.prompt_text, at, if left { -1 } else { 1 })!
	}
	anchor := if extend { editor.prompt_anchor() } else { target }
	editor.select_prompt_range(anchor, target)
}

fn (mut editor Editor) press_prompt_input(field editorplatform.Rect, size f64, x f64) ! {
	text := editor.prompt_text.clone()
	defer { drop_owned(text) }
	caret := editor.window.caret_x(&text, size, editor.prompt_cursor)!
	local_x := x - field.x - 2 + prompt_input_scroll(field.width, caret)
	editor.prompt_cursor = editor.window.hit_test(&text, size, local_x)!
	editor.prompt_selection_end = 0
	editor.needs_redraw = true
}

fn (mut editor Editor) prompt_insert(text string) {
	editor.insert_prompt_text(text, false)
}

fn (mut editor Editor) insert_prompt_text(text string, join_digits bool) {
	// Keep paths and filters on one line, even when pasting into a search tab.
	multiline := $if macos {
		editor.search_bar_shown()
			|| (editor.prompt == .project_search && editor.project_search.field in [0, 3] && !editor.project_search.results_focused)
	} $else { false }
	if (!multiline && (text.contains('\n') || text.contains('\r'))) || text.contains('\x00') {
		editor.report_project_name_error('This field accepts one line of text.')
		return
	}
	if multiline && text.contains('\r') {
		editor.prompt_insert(text.replace('\r\n', '\n').replace('\r', '\n'))
		return
	}
	start := if editor.prompt_selection_end > 0 { editor.prompt_selection_start } else { editor.prompt_cursor }
	end := if editor.prompt_selection_end > 0 { editor.prompt_selection_end } else { editor.prompt_cursor }
	if editor.prompt == .go_to_line && !join_digits && (start != end || text.len > 0) { editor.record_line_edit() }
	editor.prompt_text = editor.prompt_text[..start] + text + editor.prompt_text[end..]
	editor.prompt_cursor = start + text.len
	editor.prompt_selection_end = 0
	editor.prompt_text_changed()
	editor.needs_redraw = true
}

fn (mut editor Editor) prompt_text_changed() {
	match editor.prompt {
		.command_palette { editor.reset_command_matches() }
		.tab_picker, .closed_tab_picker, .recent_file_picker { editor.reset_tab_matches() }
		.bookmark_picker { editor.reset_bookmark_matches() }
		.file_symbol_picker { editor.reset_file_symbol_matches() }
		.language_selector {
			$if macos { editor.reset_language_matches() }
		}
		.file_picker { editor.reset_file_matches(''.to_owned(), false) }
		.project_search { editor.reset_project_search() }
		.new_project_file, .new_project_folder, .rename_project_entry { editor.update_project_name_feedback() }
		.find {
			if editor.search_bar_shown() && !editor.search_in_replace {
				editor.select_closest_search_match()
				editor.add_search_history()
			}
		}
		.go_to_line {
			editor.line_history_cursor = QueryHistoryCursor{}
			editor.refresh_line_prompt()
		}
		else {}
	}
}

fn (editor &Editor) picker_page_rows() int {
	$if macos {
		if editor.prompt == .file_picker { return editor.zed_finder_layout().page_rows }
	}
	row_height := if editor.prompt == .project_search { project_search_row_height } else { picker_row_height }
	return editor.picker_layout(0, row_height).rows
}

fn (mut editor Editor) move_prompt_result(rows int) {
	// A horizontal scroll must not select a replacement for a missing result.
	if rows == 0 { return }
	match editor.prompt {
		.command_palette { editor.commands.move_selection(rows) }
		.tab_picker, .closed_tab_picker, .recent_file_picker { editor.tab_picker.move_selection(rows) }
		.bookmark_picker { editor.bookmark_picker.picker.move_selection(rows) }
		.file_symbol_picker {
			editor.file_symbol_picker.picker.move_selection(rows)
			editor.file_symbol_picker.navigating = true
		}
		.file_picker { editor.move_file_match(rows) }
		.project_search { editor.move_project_match(rows) }
		.language_selector { editor.language_picker.move_selection(rows) }
		else {}
	}
	editor.needs_redraw = true
}

fn (editor &Editor) is_picker_prompt() bool {
	return editor.is_tab_picker() || editor.prompt in [.command_palette, .file_picker, .project_search, .bookmark_picker, .file_symbol_picker,
		.language_selector]
}

fn (editor &Editor) is_buffer_search_prompt() bool {
	return editor.prompt in [.find, .replace_query, .replace_value]
}

fn toggled_search_options(options editorapp.SearchOptions, key u64) editorapp.SearchOptions {
	mut updated := options
	if key == `c` {
		updated.ignore_case = !updated.ignore_case
	} else if key in [u64(`x`), `g`] {
		updated.regex = !updated.regex
	} else {
		updated.whole_word = !updated.whole_word
	}
	return updated
}

fn (mut editor Editor) prompt_key(event &editorplatform.Event, control bool, shift bool) ! {
	key := lower_key(event.key)
	modifiers := event.modifiers & shortcut_modifier_mask
	// Only consecutive edits of the same kind within a number share an undo step.
	previous := editor.line_digit_edit
	editor.line_digit_edit = .none
	if editor.prompt == .project_search && key == editorplatform.key_f5 && modifiers == 0 {
		editor.restart_project_search(true)
		return
	}
	$if macos {
		// Only another vertical move in the same field carries the column forward.
		preferred_x := editor.search_preferred_x
		editor.search_preferred_x = -1
		project_input := editor.prompt == .project_search && editor.project_search.field in [0, 3]
			&& !editor.project_search.results_focused
		if editor.search_bar_shown() || project_input {
			motion := modifiers & ~editorplatform.mod_shift
			deleting := key in [editorplatform.key_backspace, editorplatform.key_delete]
			if (deleting || key in [editorplatform.key_left, editorplatform.key_right])
				&& motion in [0, editorplatform.mod_alt, editorplatform.mod_super] {
				// Delete the same span Shift+motion would select. An existing
				// selection takes precedence, including across line breaks.
				if !deleting || editor.prompt_selection_end == 0 {
					left := key in [editorplatform.key_left, editorplatform.key_backspace]
					target := if motion == editorplatform.mod_super {
						if left { editorplatform.key_home } else { editorplatform.key_end }
					} else if left { editorplatform.key_left } else { editorplatform.key_right }
					editor.move_prompt_cursor(target, shift || deleting, motion == editorplatform.mod_alt)!
				}
				if deleting && editor.prompt_selection_end > 0 { editor.prompt_insert(''.to_owned()) }
				return
			}
			if motion == 0 && key in [editorplatform.key_home, editorplatform.key_end] {
				editor.move_prompt_cursor(key, shift, false)!
				return
			}
			if motion == 0 && key in [editorplatform.key_page_up, editorplatform.key_page_down] {
				editor.refresh_search_query_rows()
				query := if project_input { editor.project_search.field == 0 } else { !editor.search_in_replace }
				page := if query { editor.search_query_rows } else { editor.search_replacement_rows }
				if page > 1 {
					editor.move_search_query_row(if key == editorplatform.key_page_up { -page } else { page },
						shift, preferred_x)!
					return
				}
			}
			if motion in [0, editorplatform.mod_super] && key in [editorplatform.key_up, editorplatform.key_down] {
				up := key == editorplatform.key_up
				if motion == editorplatform.mod_super {
					target := if up { 0 } else { editor.prompt_text.len }
					editor.select_prompt_range(if shift { editor.prompt_anchor() } else { target }, target)
					return
				}
				query := if project_input { editor.project_search.field == 0 } else { !editor.search_in_replace }
				if !shift && query && editor.search_history_navigates(up) {
					if project_input { editor.step_project_search_history(up) } else { editor.step_search_history(up) }
				} else {
					editor.move_search_query_row(if up { -1 } else { 1 }, shift, preferred_x)!
				}
				return
			}
		}
		if editor.prompt == .project_search && editor.search_view_active() {
			if project_input && key == editorplatform.key_enter && modifiers == editorplatform.mod_control {
				editor.prompt_insert('\n')
				return
			}
			if editor.search_view_key(key, modifiers) { return }
			// The editor's other shortcuts work from the search tab, which
			// keeps its query and results.
			if control && key !in [u64(97), 118, 99, 120, editorplatform.key_left, editorplatform.key_right,
				editorplatform.key_backspace, editorplatform.key_delete, editorplatform.key_home, editorplatform.key_end]
				&& !(shift && key in [`c`, `w`]) {
				editor.park_search_view_focus()
				editor.project_search.forwarding = true
				editor.key_down(event) or {
					editor.project_search.forwarding = false
					return err
				}
				editor.project_search.forwarding = false
				if editor.prompt == .none && !editor.project.focused { editor.sync_search_view_focus() }
				return
			}
		}
	}
	if key == editorplatform.key_escape {
		if editor.prompt == .file_picker && modifiers == editorplatform.mod_shift
			&& editor.file_picker.marked.len > 0 {
			editor.clear_file_marks()
			return
		}
		if editor.prompt == .file_picker && editor.file_picker.reviewing_marks {
			editor.toggle_file_mark_review()
			return
		}
		editor.cancel_prompt()
		return
	}
	if editor.prompt == .line_ending {
		editor.line_ending_key(event, key)
		return
	}
	if editor.is_context_menu() {
		editor.context_menu_key(key)!
		return
	}
	if editor.prompt == .confirm_overwrite {
		match key {
			`y` { editor.resolve_file_confirmation(.primary) }
			`n` { editor.resolve_file_confirmation(.alternate) }
			else {}
		}
		return
	}
	if editor.prompt == .confirm_discard {
		match key {
			`s` { editor.resolve_file_confirmation(.primary) }
			`d` { editor.resolve_file_confirmation(.alternate) }
			`c` { editor.resolve_file_confirmation(.cancel) }
			else {}
		}
		return
	}
	if editor.prompt == .confirm_reload {
		if key == `r` && modifiers == 0 { editor.resolve_file_confirmation(.primary) }
		return
	}
	if editor.prompt == .confirm_clear_navigation_history {
		if key == `y` && modifiers == 0 { editor.clear_navigation_history() }
		return
	}
	if editor.prompt == .file_picker && key == editorplatform.key_f5 && modifiers == 0 {
		editor.refresh_file_picker() or { editor.report(err.msg()) }
		return
	}
	if editor.prompt == .file_picker && key in [u64(`c`), `r`, `l`, `u`, `v`] {
		primary := $if macos { editorplatform.mod_super } $else { editorplatform.mod_control }
		if key == `v` && modifiers == (primary | editorplatform.mod_shift) {
			editor.request_paste(.file_marks)
			return
		}
		if editor.file_picker.reviewing_marks && modifiers == (primary | editorplatform.mod_shift) {
			format := match key {
				`l` { MarkCopyFormat.locations }
				`u` { MarkCopyFormat.links }
				`r` { MarkCopyFormat.relative }
				else { MarkCopyFormat.absolute }
			}
			editor.copy_marked_file_paths(format) or { editor.report(err.msg()) }
			return
		}
		copy_modifiers := primary | editorplatform.mod_alt
		if key == `c` && modifiers in [copy_modifiers, copy_modifiers | editorplatform.mod_shift] {
			editor.copy_file_match_path(shift) or { editor.report(err.msg()) }
			return
		}
	}
	if editor.search_bar_shown() && key == editorplatform.key_tab && modifiers & ~editorplatform.mod_shift == 0 {
		editor.cycle_search_field(shift)
		return
	}
	// Zed toggles Match Case and Whole Word with Alt+Cmd+C and Alt+Cmd+W.
	if editor.search_bar_shown() && modifiers == (editorplatform.mod_super | editorplatform.mod_alt) && key == `l` {
		editor.toggle_search_selection()
		return
	}
	if editor.search_bar_shown() && modifiers == (editorplatform.mod_super | editorplatform.mod_alt) && key in [`c`, `w`, `x`] {
		active := editor.active_tab
		editor.tabs[active].search_options = toggled_search_options(editor.tabs[active].search_options, key)
		editor.select_closest_search_match()
		editor.needs_redraw = true
		return
	}
	if control && shift && key in [`c`, `w`] && (editor.is_buffer_search_prompt() || editor.prompt == .project_search) {
		if editor.prompt == .project_search {
			editor.toggle_project_search_option(key)
		} else {
			active := editor.active_tab
			editor.tabs[active].search_options = toggled_search_options(editor.tabs[active].search_options, key)
			if editor.search_bar_shown() { editor.select_closest_search_match() }
		}
		editor.needs_redraw = true
		return
	}
	// Find returns the keyboard to the query and Replace toggles the
	// replace row. The editor's other shortcuts work while the search bar is
	// open: they close it, keeping its query, and run as usual.
	if editor.search_bar_shown() && control {
		if command := shortcut_command(key, shift) {
			if command == .find_text {
				editor.focus_search_field(false)
				editor.prompt_selection_start = 0
				editor.prompt_selection_end = editor.prompt_text.len
				return
			}
			if command == .replace {
				editor.toggle_search_replace()
				return
			}
		}
	}
	if editor.search_bar_shown() && control && key !in [u64(97), 118, 99, 120, editorplatform.key_enter, editorplatform.key_left, editorplatform.key_right,
		editorplatform.key_backspace, editorplatform.key_delete, editorplatform.key_home, editorplatform.key_end] {
		// Project search takes the query the keyboard was in.
		if !editor.search_in_replace { editor.search_bar_handoff = editor.prompt_text.clone() }
		editor.cancel_prompt()
		editor.key_down(event)!
		editor.search_bar_handoff = ''
		return
	}
	if editor.prompt == .go_to_line {
		if control && key in [`z`, `y`] {
			editor.undo_line_edit(shift || key == `y`)
			return
		}
		plain := modifiers in [0, editorplatform.mod_shift]
		by_word := word_modifier(modifiers)
		if ((plain || by_word) && key in [editorplatform.key_left, editorplatform.key_right])
			|| (plain && key in [editorplatform.key_home, editorplatform.key_end]) {
			editor.move_prompt_cursor(key, shift, by_word)!
			return
		}
		if modifiers == 0 && key in [editorplatform.key_up, editorplatform.key_down] {
			editor.step_line_history(key == editorplatform.key_up)
			return
		}
	}
	if editor.is_picker_prompt() {
		rows := match key {
			editorplatform.key_up { -1 }
			editorplatform.key_down { 1 }
			editorplatform.key_page_up { -editor.picker_page_rows() }
			editorplatform.key_page_down { editor.picker_page_rows() }
			else { 0 }
		}
		if editor.prompt == .file_picker && editor.file_picker.reviewing_marks {
			if key in [editorplatform.key_home, editorplatform.key_end] && modifiers in [0, editorplatform.mod_alt] {
				target := if key == editorplatform.key_home { 0 } else { editor.file_picker.marked.len - 1 }
				if modifiers == editorplatform.mod_alt {
					editor.reorder_file_mark(target)
				} else {
					editor.select_file_match(target)
				}
				return
			}
			if modifiers == editorplatform.mod_alt && rows != 0 {
				target := editor.file_picker.review_selected + rows
				editor.reorder_file_mark(imax(0, imin(target, editor.file_picker.marked.len - 1)))
				return
			}
		}
		if rows != 0 {
			editor.move_prompt_result(rows)
			return
		}
	}
	if control {
		match key {
			97 {
				editor.prompt_selection_start = 0
				editor.prompt_selection_end = editor.prompt_text.len
				editor.needs_redraw = true
				return
			}
			118 {
				editor.request_paste(.text)
				return
			}
			99, 120 {
				if editor.prompt_selection_end > 0 {
					text := editor.prompt_text[editor.prompt_selection_start..editor.prompt_selection_end].clone()
					editor.window.set_clipboard(&text) or {
						editor.report(err.msg())
						return
					}
					if key == 120 {
						editor.prompt_insert(''.to_owned())
					}
				}
				editor.needs_redraw = true
				return
			}
			else {}
		}
	}
	match key {
		editorplatform.key_enter {
			if editor.prompt == .go_to_line {
				editor.submit_line_prompt(modifiers == editorplatform.mod_shift)
			} else if editor.search_bar_shown() && editor.search_in_replace && modifiers == editorplatform.mod_shift {
				editor.prompt_insert('\n')
			} else if editor.search_bar_shown() && editor.search_in_replace {
				// In the replacement, Enter replaces the active match and
				// Cmd+Enter every match.
				editor.replace_search_match(control)
			} else if editor.search_bar_shown() && modifiers == editorplatform.mod_alt {
				editor.select_all_search_matches()
			} else if editor.search_bar_shown() && modifiers == editorplatform.mod_control {
				// Ctrl+Enter starts a new line in the query.
				editor.prompt_insert('\n')
			} else if editor.search_bar_shown() {
				// Enter and Shift+Enter move between matches; the bar stays.
				editor.select_adjacent_search_match(modifiers == editorplatform.mod_shift)
			} else if editor.prompt == .tab_picker && modifiers == editorplatform.mod_shift {
				editor.activate_tab_match(editor.tab_picker.selected, true)
			} else if editor.prompt == .file_picker {
				preview := $if macos { modifiers == editorplatform.mod_alt } $else { false }
				mode := if modifiers == 0 && editor.file_picker.marked.len > 0 {
					FilePickerOpenMode.marked
				} else if preview {
					FilePickerOpenMode.preview
				} else if modifiers == editorplatform.mod_shift {
					FilePickerOpenMode.open_and_continue
				} else {
					FilePickerOpenMode.regular
				}
				editor.open_file_match(mode) or { editor.report(err.msg()) }
			} else {
				editor.submit_prompt(control)
			}
		}
		editorplatform.key_tab {
			if editor.prompt == .file_picker {
				if modifiers == 0 { editor.toggle_file_mark() }
				if modifiers == editorplatform.mod_shift { editor.toggle_file_mark_review() }
			} else if editor.prompt == .go_to_line {
				if modifiers == 0 {
					editor.complete_line_prompt()
				} else if modifiers == editorplatform.mod_shift && editor.prompt_text.len == 0 {
					editor.prompt_insert(editor.document().selected_line_range_label())
				}
			}
		}
		editorplatform.key_home {
			if editor.prompt == .file_picker && modifiers == editorplatform.mod_alt
				&& editor.prompt_text.len == 0 && !editor.file_picker.reviewing_marks {
				if editor.file_picker.files.root != editor.file_picker.default_root {
					editor.switch_file_picker_folder(editor.file_picker.default_root.clone()) or { editor.report(err.msg()) }
				}
				return
			}
			editor.prompt_cursor = 0
			editor.prompt_selection_end = 0
		}
		editorplatform.key_end {
			editor.prompt_cursor = editor.prompt_text.len
			editor.prompt_selection_end = 0
		}
		editorplatform.key_left, editorplatform.key_right {
			left := key == editorplatform.key_left
			if editor.prompt == .file_picker && modifiers == editorplatform.mod_alt
				&& editor.prompt_text.len == 0 && !editor.file_picker.reviewing_marks {
				editor.navigate_file_picker_folder(if left { -1 } else { 1 }) or { editor.report(err.msg()) }
				return
			}
			if editor.is_inline_project_rename() && editor.prompt_selection_end > 0 {
				editor.prompt_cursor = if left { 0 } else { editor.prompt_selection_end }
			} else {
				text := editor.prompt_text.clone()
				editor.prompt_cursor = editor.window.cluster_boundary(&text, editor.prompt_cursor, if left { -1 } else { 1 })!
			}
			editor.prompt_selection_end = 0
		}
		editorplatform.key_backspace, editorplatform.key_delete {
			if editor.prompt == .file_picker && key == editorplatform.key_backspace && editor.prompt_text.len == 0 {
				if modifiers == 0 && editor.can_ascend_file_picker() {
					parent := os.dir(editor.file_picker.files.root.clone())
					editor.switch_file_picker_folder(parent) or { editor.report(err.msg()) }
				}
				return
			}
			if editor.prompt_selection_end > 0 {
				editor.prompt_insert(''.to_owned())
				return
			}
			text := editor.prompt_text.clone()
			direction := if key == editorplatform.key_backspace { -1 } else { 1 }
			other := if editor.prompt == .go_to_line && word_modifier(modifiers) {
				editor.line_word_target(&text, editor.prompt_cursor, direction, .address)!
			} else {
				editor.window.cluster_boundary(&text, editor.prompt_cursor, direction)!
			}
			start := imin(other, editor.prompt_cursor)
			end := imax(other, editor.prompt_cursor)
			if editor.prompt == .go_to_line && start != end {
				if modifiers == 0 && end == start + 1 && text[start].is_digit() {
					editor.line_digit_edit = if direction < 0 { .backspace } else { .delete_forward }
				}
				if editor.line_digit_edit == .none || editor.line_digit_edit != previous {
					editor.record_line_edit()
				}
			}
			editor.prompt_text = text[..start] + text[end..]
			editor.prompt_cursor = start
			editor.prompt_text_changed()
		}
		else {
			if !control && event.text.len > 0 {
				if editor.prompt_selection_end > 0 && editor.prompt_regex_query() && event.text in ['(', '[', '{'] {
					editor.surround_prompt_selection(event.text)
				} else {
					digit := editor.prompt == .go_to_line && event.text.len == 1 && event.text[0].is_digit()
					editor.insert_prompt_text(event.text.clone(), digit && previous == .typing)
					if digit { editor.line_digit_edit = .typing }
				}
			}
		}
	}
	editor.needs_redraw = true
}

fn (mut editor Editor) submit_prompt(all bool) {
	if editor.prompt == .command_palette {
		editor.run_command_match(editor.commands.selected) or { editor.report(err.msg()) }
		return
	}
	if editor.is_tab_picker() {
		editor.activate_tab_match(editor.tab_picker.selected, false)
		return
	}
	if editor.prompt == .bookmark_picker {
		editor.activate_bookmark_match(editor.bookmark_picker.picker.selected)
		return
	}
	if editor.prompt == .file_symbol_picker {
		editor.activate_file_symbol(editor.file_symbol_picker.picker.selected)
		return
	}
	$if macos {
		if editor.prompt == .language_selector {
			editor.confirm_language(editor.language_picker.selected)
			return
		}
	}
	if editor.prompt == .bookmark_label {
		label := editor.prompt_text.trim_space()
		added := editor.tabs[editor.active_tab].document.set_bookmark_label(label)
		editor.dismiss_prompt()
		editor.report(if added { 'Bookmark added.' } else { 'Bookmark label updated.' })
		return
	}
	if editor.prompt == .project_search {
		editor.open_project_match()
		return
	}
	active := editor.active_tab
	text := editor.prompt_text.clone()
	if editor.is_inline_project_name() && project_name_spacing(&text) == .error {
		editor.report_project_name_error('Enter a file or folder name.')
		return
	}
	match editor.prompt {
		.new_project_file, .new_project_folder {
			editor.create_project_entry(&text)
			return
		}
		.rename_project_entry, .move_project_entry {
			editor.move_project_entry(&text, editor.prompt == .move_project_entry) or { editor.report_project_name_error(err.msg()) }
			return
		}
		.open {
			if text.len == 0 {
				editor.report('Enter a file or folder path.')
				return
			}
			editor.open_typed_path(text) or {
				editor.report(err.msg())
				return
			}
			editor.prompt = .none
			editor.status = ''
			editor.needs_redraw = true
			return
		}
		.save_as {
			if text.len == 0 {
				editor.report('Enter a file path.')
				return
			}
			editor.save_as_prompt(text, false)
			return
		}
		.find {
			editor.tabs[active].search_query = text
			editor.prompt = .none
			editor.needs_redraw = true
			if editor.tabs[active].search_query.len > 0 { editor.search(false) }
			return
		}
		.replace_query {
			if text.len == 0 {
				editor.report('Enter text to find.')
				return
			}
			editor.tabs[active].search_query = text
			editor.begin_prompt(.replace_value, editor.tabs[active].replacement.clone())
			return
		}
		.replace_value {
			editor.tabs[active].replacement = text
			query := editor.tabs[active].search_query.clone()
			replacement := editor.tabs[active].replacement.clone()
			options := editor.tabs[active].search_options
			if all {
				revision := editor.document().revision()
				count := editor.tabs[active].document.replace_all(&query, &replacement, options) or {
					editor.report(err.msg())
					return
				}
				editor.report('Replaced ' + count.str() + ' occurrence(s).')
				if editor.document().revision() == revision { return }
			} else {
				replaced := editor.tabs[active].document.replace_next(&query, &replacement, options) or {
					editor.report(err.msg())
					return
				}
				if !replaced {
					editor.report('No matching text.')
					return
				}
				editor.report('Replaced one occurrence. Enter replaces the next.')
			}
		}
		else {}
	}
	editor.tabs[active].preferred_x = -1
	editor.changed()
}

fn (mut editor Editor) save_as_prompt(path string, confirmed bool) {
	if editor.attempt_save_as(path, confirmed) && editor.pending != .none { editor.finish_pending() }
}

fn (mut editor Editor) attempt_save_as(path string, confirmed bool) bool {
	// Only the editor's overwrite prompt has a previous destination snapshot.
	// The native Save panel can return a newly chosen folder alias.
	confirming_overwrite := editor.prompt == .confirm_overwrite
	// Re-enter the path prompt on an error while retaining a pending close
	// decision. Only a successful atomic save may complete that decision.
	editor.prompt = .save_as
	editor.pending_save_path = ''
	resolved := editorapp.document_path(&path) or {
		editor.report(err.msg())
		return false
	}
	if confirming_overwrite && (resolved != path || editorapp.disk_stamp(&path) != editor.pending_save_stamp) {
		editor.begin_prompt(.save_as, path)
		editor.report('The destination changed. Choose where to save again.')
		return false
	}
	if index := editor.tab_for_path(&resolved) {
		if index != editor.active_tab {
			editor.report('This file is already open in another tab.')
			return false
		}
	}
	if editor.unsaved_search_file(&resolved) != none {
		editor.report('This file has unsaved changes in Project Search. Choose another path.')
		return false
	}
	link := os.is_link(path.clone())
	target := if link { os.abs_path(path) } else { resolved.clone() }
	active := editor.active_tab
	if !confirmed && !link && os.exists(target)
		&& (target != editor.tabs[active].document.path || !editor.tabs[active].document.has_saved_file()) {
		editor.pending_save_stamp = editorapp.disk_stamp(&target)
		editor.pending_save_path = target
		editor.begin_prompt(.confirm_overwrite, ''.to_owned())
		return false
	}
	source := editor.tabs[active].document.path.clone()
	defer { drop_owned(source) }
	editor.save_as_target(active, target) or {
		editor.report(err.msg())
		return false
	}
	if source != editor.tabs[active].document.path {
		editor.refresh_search_after_document_change(&source, &editor.tabs[active].document.path)
	}
	editor.remember_recent_file(active)
	editor.reveal_activated_project_file()
	editor.prompt = .none
	editor.report('Saved ' + editor.tabs[editor.active_tab].document.path)
	return true
}

fn (mut editor Editor) save_as_target(active int, target string) ! {
	if target == editor.tabs[active].document.path && editor.tabs[active].document.has_saved_file() {
		editor.save_tab(active)!
		return
	}
	$if macos {
		// An overwrite continues the destination's history. The source file
		// keeps its own identity even though the tab changes paths.
		if editor.project.changes.len > 0 {
			before := editorapp.disk_stamp(&target).identity()
			editor.tabs[active].document.save_as(target)!
			document := &editor.tabs[active].document
			editor.project.track_saved_entry(&document.path, before, document.saved_file_identity())
			return
		}
	}
	editor.tabs[active].document.save_as(target)!
}

// prompt_regex_query reports whether the keyboard is in a regex query,
// which Zed edits with its regex grammar.
fn (editor &Editor) prompt_regex_query() bool {
	$if macos {
		if editor.search_bar_shown() {
			return !editor.search_in_replace && editor.tabs[editor.active_tab].search_options.regex
		}
		if editor.prompt == .project_search {
			return editor.project_search.field == 0 && editor.project_search_options.regex
		}
	}
	return false
}

// surround_prompt_selection wraps the selection in a bracket pair and keeps
// it selected, as Zed's autosurround does with the regex grammar's pairs.
fn (mut editor Editor) surround_prompt_selection(open string) {
	close := match open {
		'(' { ')' }
		'[' { ']' }
		else { '}' }
	}
	start := editor.prompt_selection_start
	end := editor.prompt_selection_end
	editor.prompt_text = editor.prompt_text[..start] + open + editor.prompt_text[start..end] + close + editor.prompt_text[end..]
	editor.prompt_selection_start = start + 1
	editor.prompt_selection_end = end + 1
	editor.prompt_cursor = end + 1
	editor.prompt_text_changed()
	editor.needs_redraw = true
}
