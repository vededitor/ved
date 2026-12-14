// SPDX-License-Identifier: GPL-3.0-or-later
module editorui

import modules.ui.commandpalette
import modules.platform.native.editorplatform
import modules.search.fuzzymatcher
import modules.search.fuzzynucleo
import sync.arc

struct CommandSpec {
	command  EditorCommand
	label    string
	shortcut string
}

const command_specs = [
	CommandSpec{ .open_path, 'Open File or Folder', 'Ctrl+O' },
	CommandSpec{ .find_file, 'Find File', 'Ctrl+P' },
	CommandSpec{ .find_file_in_folder, 'Find File in Folder', '' },
	CommandSpec{ .open_path_text, 'Open or Create by Path', '' },
	CommandSpec{ .open_selected_file, 'Open Selected File', '' },
	CommandSpec{ .open_file_at_caret, 'Open File at Caret', '' },
	CommandSpec{ .open_document_context_menu, 'Open Editor Context Menu', 'Ctrl+Shift+F10' },
	CommandSpec{ .go_to_file_symbol, 'Go to Symbol in File', 'Ctrl+Shift+O' },
	CommandSpec{ .go_to_symbol_under_caret, 'Go to Symbol Under Caret', '' },
	CommandSpec{ .go_to_next_symbol, 'Go to Next Symbol', '' },
	CommandSpec{ .go_to_previous_symbol, 'Go to Previous Symbol', '' },
	CommandSpec{ .new_tab, 'New Tab', 'Ctrl+N' },
	CommandSpec{ .new_project_file, 'New File in Project', '' },
	CommandSpec{ .new_project_folder, 'New Folder in Project', '' },
	CommandSpec{ .duplicate_project_entry, 'Duplicate Project Entry', '' },
	CommandSpec{ .copy_project_entry, 'Copy Project Entry', 'Ctrl+C' },
	CommandSpec{ .cut_project_entry, 'Cut Project Entry', 'Ctrl+X' },
	CommandSpec{ .paste_project_entry, 'Paste Project Entry', 'Ctrl+V' },
	CommandSpec{ .rename_project_entry, 'Rename Project Entry', 'F2' },
	CommandSpec{ .move_project_entry, 'Move Project Entry', '' },
	CommandSpec{ .trash_project_entry, 'Trash Project Entry', 'Backspace' },
	CommandSpec{ .save, 'Save File', 'Ctrl+S' },
	CommandSpec{ .save_all, 'Save All', 'Ctrl+Alt+S' },
	CommandSpec{ .save_as, 'Save As', 'Ctrl+Shift+S' },
	CommandSpec{ .save_as_path, 'Save to a Path', '' },
	CommandSpec{ .reload, 'Reload File', 'Ctrl+Shift+R' },
	CommandSpec{ .keep_preview_tab, 'Keep Preview Tab', '' },
	CommandSpec{ .close_tab, 'Close Tab', 'Ctrl+W' },
	CommandSpec{ .close_other_tabs, 'Close Other Tabs', '' },
	CommandSpec{ .close_tabs_to_right, 'Close Tabs to the Right', '' },
	CommandSpec{ .close_tabs_to_left, 'Close Tabs to the Left', '' },
	CommandSpec{ .close_all_tabs, 'Close All Tabs', '' },
	CommandSpec{ .close_clean_tabs, 'Close Clean Tabs', '' },
	CommandSpec{ .reopen_tab, 'Reopen Closed Tab', 'Ctrl+Shift+T' },
	CommandSpec{ .recently_closed_tabs, 'Recently Closed Tabs', '' },
	CommandSpec{ .recently_opened_files, 'Recently Opened Files', '' },
	CommandSpec{ .switch_tab, 'Switch Tab', '' },
	CommandSpec{ .switch_last_active_tab, 'Switch to Last Active Tab', 'Ctrl+Alt+P' },
	CommandSpec{ .first_tab, 'Switch to First Tab', 'Ctrl+1' },
	CommandSpec{ .last_tab, 'Switch to Last Tab', 'Ctrl+9' },
	CommandSpec{ .next_tab, 'Next Tab', 'Ctrl+Tab' },
	CommandSpec{ .previous_tab, 'Previous Tab', 'Ctrl+Shift+Tab' },
	CommandSpec{ .move_tab_left, 'Move Tab Left', '' },
	CommandSpec{ .move_tab_right, 'Move Tab Right', '' },
	CommandSpec{ .quit, 'Quit Editor', 'Ctrl+Q' },
	CommandSpec{ .undo, 'Undo', 'Ctrl+Z' },
	CommandSpec{ .redo, 'Redo', 'Ctrl+Shift+Z' },
	CommandSpec{ .undo_selection, 'Undo Selection', '' },
	CommandSpec{ .redo_selection, 'Redo Selection', '' },
	CommandSpec{ .find_text, 'Find Text', 'Ctrl+F' },
	CommandSpec{ .use_selection_for_find, 'Use Selection for Find', 'Ctrl+E' },
	CommandSpec{ .find_next, 'Find Next Match', 'Ctrl+G' },
	CommandSpec{ .find_previous, 'Find Previous Match', 'Ctrl+Shift+G' },
	CommandSpec{ .find_next_selection_occurrence, 'Find Next Occurrence of Selection', 'Ctrl+Alt+G' },
	CommandSpec{ .find_previous_selection_occurrence, 'Find Previous Occurrence of Selection', 'Ctrl+Alt+Shift+G' },
	CommandSpec{ .find_project, 'Find in Project', 'Ctrl+Shift+F' },
	CommandSpec{ .find_in_folder, 'Find in Folder', '' },
	CommandSpec{ .replace, 'Replace Text', 'Ctrl+H' },
	CommandSpec{ .go_to_line, 'Go to Line', 'Ctrl+L' },
	CommandSpec{ .go_to_previous_change, 'Go to Previous Change', '' },
	CommandSpec{ .go_to_next_change, 'Go to Next Change', '' },
	CommandSpec{ .go_back, 'Go Back', 'Ctrl+Alt+[' },
	CommandSpec{ .go_forward, 'Go Forward', 'Ctrl+Alt+]' },
	CommandSpec{ .save_location, 'Save Location', '' },
	CommandSpec{ .clear_navigation_history, 'Clear Navigation History', '' },
	CommandSpec{ .fold, 'Fold', '' },
	CommandSpec{ .unfold, 'Unfold', '' },
	CommandSpec{ .toggle_fold, 'Toggle Fold', '' },
	CommandSpec{ .unfold_all, 'Unfold All', '' },
	CommandSpec{ .fold_all, 'Fold All', '' },
	CommandSpec{ .fold_at_level_1, 'Fold at Level 1', '' },
	CommandSpec{ .fold_at_level_2, 'Fold at Level 2', '' },
	CommandSpec{ .fold_at_level_3, 'Fold at Level 3', '' },
	CommandSpec{ .fold_at_level_4, 'Fold at Level 4', '' },
	CommandSpec{ .fold_at_level_5, 'Fold at Level 5', '' },
	CommandSpec{ .fold_at_level_6, 'Fold at Level 6', '' },
	CommandSpec{ .fold_at_level_7, 'Fold at Level 7', '' },
	CommandSpec{ .fold_at_level_8, 'Fold at Level 8', '' },
	CommandSpec{ .fold_at_level_9, 'Fold at Level 9', '' },
	CommandSpec{ .fold_recursive, 'Fold Recursive', '' },
	CommandSpec{ .unfold_recursive, 'Unfold Recursive', '' },
	CommandSpec{ .toggle_bookmark, 'Toggle Bookmark', '' },
	CommandSpec{ .toggle_bookmark_with_label, 'Toggle Bookmark With Label', '' },
	CommandSpec{ .edit_bookmark_label, 'Edit Bookmark Label', '' },
	CommandSpec{ .view_bookmarks, 'View Bookmarks', '' },
	CommandSpec{ .go_to_next_bookmark, 'Go to Next Bookmark', '' },
	CommandSpec{ .go_to_previous_bookmark, 'Go to Previous Bookmark', '' },
	CommandSpec{ .scroll_caret_top, 'Scroll Caret to Top', '' },
	CommandSpec{ .scroll_caret_center, 'Scroll Caret to Center', '' },
	CommandSpec{ .scroll_caret_bottom, 'Scroll Caret to Bottom', '' },
	CommandSpec{ .move_to_previous_subword_start, 'Move to Previous Subword Start', 'Ctrl+Alt+Left' },
	CommandSpec{ .move_to_next_subword_end, 'Move to Next Subword End', 'Ctrl+Alt+Right' },
	CommandSpec{ .select_to_previous_subword_start, 'Select to Previous Subword Start', 'Ctrl+Alt+Shift+Left' },
	CommandSpec{ .select_to_next_subword_end, 'Select to Next Subword End', 'Ctrl+Alt+Shift+Right' },
	CommandSpec{ .delete_to_previous_subword_start, 'Delete to Previous Subword Start', '' },
	CommandSpec{ .delete_to_next_subword_end, 'Delete to Next Subword End', '' },
	CommandSpec{ .move_to_start_of_paragraph, 'Move to Start of Paragraph', 'Ctrl+Up' },
	CommandSpec{ .move_to_end_of_paragraph, 'Move to End of Paragraph', 'Ctrl+Down' },
	CommandSpec{ .select_to_start_of_paragraph, 'Select to Start of Paragraph', 'Ctrl+Shift+Up' },
	CommandSpec{ .select_to_end_of_paragraph, 'Select to End of Paragraph', 'Ctrl+Shift+Down' },
	CommandSpec{ .line_ending, 'Change Line Endings', 'Ctrl+Shift+L' },
	CommandSpec{ .toggle_read_only, 'Toggle Read-Only Mode', '' },
	CommandSpec{ .toggle_project, 'Toggle Project Sidebar', 'Ctrl+Shift+E' },
	CommandSpec{ .reveal_project_file, 'Reveal Active File in Project', '' },
	CommandSpec{ .reveal_in_finder, 'Reveal in Finder', '' },
	CommandSpec{ .open_in_default_app, 'Open in Default App', 'Control+Shift+Return' },
	CommandSpec{ .refresh_project, 'Refresh Project Tree', 'F5' },
	CommandSpec{ .expand_project_tree, 'Expand All Project Folders', '' },
	CommandSpec{ .collapse_project_tree, 'Collapse All Project Folders', '' },
	CommandSpec{ .unfold_project_directory, 'Unfold Directory', '' },
	CommandSpec{ .fold_project_directory, 'Fold Directory', '' },
	CommandSpec{ .toggle_wrap, 'Toggle Soft Wrap', 'Ctrl+Alt+Z' },
	CommandSpec{ .toggle_line_numbers, 'Toggle Line Numbers', '' },
	CommandSpec{ .toggle_relative_line_numbers, 'Toggle Relative Line Numbers', '' },
	CommandSpec{ .toggle_comment, 'Toggle Line Comment', 'Ctrl+/' },
	CommandSpec{ .toggle_block_comment, 'Toggle Block Comment', '' },
	CommandSpec{ .rewrap, 'Rewrap', '' },
	CommandSpec{ .newline_above, 'Newline Above', 'Ctrl+Shift+Enter' },
	CommandSpec{ .newline_below, 'Newline Below', 'Ctrl+Enter' },
	CommandSpec{ .insert_uuid_v4, 'Insert UUID v4', '' },
	CommandSpec{ .insert_uuid_v7, 'Insert UUID v7', '' },
	CommandSpec{ .indent_lines, 'Indent Lines', 'Ctrl+]' },
	CommandSpec{ .outdent_lines, 'Outdent Lines', 'Ctrl+[' },
	CommandSpec{ .convert_indentation_to_spaces, 'Convert Indentation to Spaces', '' },
	CommandSpec{ .convert_indentation_to_tabs, 'Convert Indentation to Tabs', '' },
	CommandSpec{ .convert_to_upper_case, 'Convert to Uppercase', '' },
	CommandSpec{ .convert_to_lower_case, 'Convert to Lowercase', '' },
	CommandSpec{ .convert_to_title_case, 'Convert to Title Case', '' },
	CommandSpec{ .convert_to_sentence_case, 'Convert to Sentence Case', '' },
	CommandSpec{ .convert_to_opposite_case, 'Convert to Opposite Case', '' },
	CommandSpec{ .toggle_case, 'Toggle Case', '' },
	CommandSpec{ .convert_to_snake_case, 'Convert to Snake Case', '' },
	CommandSpec{ .convert_to_kebab_case, 'Convert to Kebab Case', '' },
	CommandSpec{ .convert_to_camel_case, 'Convert to Camel Case', '' },
	CommandSpec{ .convert_to_pascal_case, 'Convert to Pascal Case', '' },
	CommandSpec{ .convert_to_base64, 'Convert to Base64', '' },
	CommandSpec{ .convert_from_base64, 'Convert from Base64', '' },
	CommandSpec{ .delete_lines, 'Delete Line', 'Ctrl+Shift+K' },
	CommandSpec{ .delete_to_beginning_of_line, 'Delete to Beginning of Line', '' },
	CommandSpec{ .delete_to_end_of_line, 'Delete to End of Line', '' },
	CommandSpec{ .transpose_characters, 'Transpose Characters', '' },
	CommandSpec{ .join_lines, 'Join Lines', 'Ctrl+J' },
	CommandSpec{ .join_lines_without_spaces, 'Join Lines Without Spaces', 'Ctrl+Shift+J' },
	CommandSpec{ .sort_lines, 'Sort Lines', '' },
	CommandSpec{ .sort_lines_case_insensitive, 'Sort Lines (Ignore Case)', '' },
	CommandSpec{ .sort_lines_by_length, 'Sort Lines by Length', '' },
	CommandSpec{ .reverse_lines, 'Reverse Lines', '' },
	CommandSpec{ .remove_duplicate_lines, 'Remove Duplicate Lines', '' },
	CommandSpec{ .remove_duplicate_lines_case_insensitive, 'Remove Duplicate Lines (Ignore Case)', '' },
	CommandSpec{ .remove_blank_lines, 'Remove Blank Lines', '' },
	CommandSpec{ .trim_trailing_whitespace, 'Trim Trailing Whitespace', '' },
	CommandSpec{ .ensure_final_newline, 'Ensure Final Newline', '' },
	CommandSpec{ .jump_to_bracket, 'Jump to Matching Bracket', 'Ctrl+Shift+\\' },
	CommandSpec{ .jump_to_enclosing_bracket, 'Jump to Enclosing Bracket', '' },
	CommandSpec{ .select_enclosing_brackets, 'Select Enclosing Brackets', '' },
	CommandSpec{ .select_inside_delimiters, 'Select Inside Delimiters', '' },
	CommandSpec{ .select_around_delimiters, 'Select Around Delimiters', '' },
	CommandSpec{ .remove_enclosing_brackets, 'Remove Enclosing Brackets', '' },
	CommandSpec{ .remove_enclosing_delimiters, 'Remove Enclosing Delimiters', '' },
	CommandSpec{ .move_lines_up, 'Move Lines Up', 'Alt+Up' },
	CommandSpec{ .move_lines_down, 'Move Lines Down', 'Alt+Down' },
	CommandSpec{ .duplicate_lines_up, 'Duplicate Lines Up', 'Alt+Shift+Up' },
	CommandSpec{ .duplicate_lines_down, 'Duplicate Lines Down', 'Alt+Shift+Down' },
	CommandSpec{ .duplicate_selection, 'Duplicate Selection', '' },
	CommandSpec{ .select_line, 'Select Line', 'Ctrl+I' },
	CommandSpec{ .select_word, 'Select Word', '' },
	CommandSpec{ .select_all, 'Select All', 'Ctrl+A' },
	CommandSpec{ .select_language, 'Toggle Language Selector', '' },
	CommandSpec{ .copy, 'Copy', 'Ctrl+C' },
	CommandSpec{ .copy_and_trim, 'Copy and Trim', '' },
	CommandSpec{ .copy_path, 'Copy Path', '' },
	CommandSpec{ .copy_relative_path, 'Copy Relative Path', '' },
	CommandSpec{ .copy_file_location, 'Copy File Location', '' },
	CommandSpec{ .copy_caret_location, 'Copy Caret Location', '' },
	CommandSpec{ .copy_local_file_link, 'Copy Local File Link', '' },
	CommandSpec{ .copy_local_caret_link, 'Copy Local Link to Caret', '' },
	CommandSpec{ .copy_file_name, 'Copy File Name', '' },
	CommandSpec{ .copy_file_name_without_extension, 'Copy File Name Without Extension', '' },
	CommandSpec{ .cut, 'Cut', 'Ctrl+X' },
	CommandSpec{ .cut_to_end_of_line, 'Cut to End of Line', '' },
	CommandSpec{ .paste, 'Paste', 'Ctrl+V' },
	CommandSpec{ .paste_above_line, 'Paste Above Line', 'Ctrl+Alt+V' },
	CommandSpec{ .paste_with_matching_indentation, 'Paste with Matching Indentation', '' },
	CommandSpec{ .increase_font, 'Increase Font Size', 'Ctrl+Plus' },
	CommandSpec{ .decrease_font, 'Decrease Font Size', 'Ctrl+Minus' },
	CommandSpec{ .reset_font, 'Reset Font Size', 'Ctrl+0' },
]

struct PickerMatch implements Copy {
	id    int
	score f64
}

struct FuzzyPicker implements Owned {
mut:
	candidates []fuzzymatcher.StringCandidate
	matches    []PickerMatch
	// Each match's character positions in its candidate, for highlights.
	positions [][]int
	selected   int
	// Whether the picker ranks with nucleo, as Zed 1.31.0's command palette,
	// tab switcher and outline do through fuzzy_nucleo; the others keep
	// Zed's older fuzzy matcher.
	nucleo     bool
	// The list's scroll in points, for pickers that scroll by points; -1
	// scrolls to the selection.
	scroll     f64
}

struct PositionedMatch {
	id        int
	score     f64
	positions []int
}

fn (mut editor Editor) begin_command_palette() {
	mut candidates := []fuzzymatcher.StringCandidate{cap: command_specs.len}
	for id in 0 .. command_specs.len {
		spec := &command_specs[id]
		$if !macos {
			if spec.command in [.reveal_in_finder, .open_in_default_app, .trash_project_entry] { continue }
		}
		if spec.command in [.open_in_default_app, .find_in_folder, .find_file_in_folder] && !editor.project.focused { continue }
		if spec.command == .trash_project_entry && (!editor.project.focused
			|| editor.project.selected >= editor.project.tree.entries.len) { continue }
		if spec.command in [.copy_project_entry, .cut_project_entry, .paste_project_entry] && !editor.project.focused { continue }
		if spec.command == .paste_project_entry && editor.project_copy_source.entry.path.len == 0 { continue }
		if spec.command in [.unfold_project_directory, .fold_project_directory] {
			if !editor.project.focused { continue }
			folding := editor.project_folder_folding_command(editor.project.selected) or { continue }
			if spec.command != folding { continue }
		}
		if spec.command == .keep_preview_tab && !editor.tabs[editor.active_tab].preview { continue }
		// Zed lists its actions by their humanized names.
		label := $if macos { zed_command_name(spec) } $else { spec.label.clone() }
		candidates << fuzzymatcher.string_candidate(id, label)
	}
	// Zed lists every action alphabetically before a query narrows them.
	$if macos {
		candidates.sort_with_compare(fn (a &fuzzymatcher.StringCandidate, b &fuzzymatcher.StringCandidate) int {
			return if a.text < b.text { -1 } else if a.text > b.text { 1 } else { 0 }
		})
	}
	editor.commands = FuzzyPicker{ candidates: candidates, nucleo: true }
	editor.status = ''
	editor.begin_prompt(.command_palette, ''.to_owned())
	editor.reset_command_matches()
}

fn (mut editor Editor) reset_command_matches() {
	query := commandpalette.normalize_action_query(&editor.prompt_text)
	defer { drop_owned(query) }
	editor.commands.reset_matches(&query, 0)
}

fn (mut picker FuzzyPicker) reset_matches(query &string, initial int) {
	picker.matches.clear()
	picker.positions.clear()
	picker.selected = 0
	if query.len == 0 {
		for candidate in picker.candidates {
			picker.matches << PickerMatch{ id: candidate.id }
			picker.positions << []int{}
		}
		picker.selected = initial
		return
	}
	if picker.nucleo {
		// Smart case with the length penalty, at most 10,000 matches, as
		// Zed's pickers ask fuzzy_nucleo for.
		found := fuzzynucleo.match_strings(&picker.candidates, query, .smart, true, 10_000)
		for index in 0 .. found.len {
			picker.matches << PickerMatch{ id: found[index].candidate_id, score: found[index].score }
			picker.positions << found[index].char_positions.clone()
		}
		drop_owned(found)
		return
	}
	mut matcher := fuzzymatcher.from_query(query, false, true)
	defer { drop_owned(matcher) }
	empty := []rune{}
	defer { drop_owned(empty) }
	cancel := arc.new_atomic(false)
	defer { drop_owned(cancel) }
	mut found := []PositionedMatch{}
	matcher.match_candidates[fuzzymatcher.StringCandidate, PositionedMatch](&empty, &empty,
		&picker.candidates, mut found, &cancel,
		fn (candidate &fuzzymatcher.StringCandidate, score f64, positions &[]int) PositionedMatch {
			return PositionedMatch{ id: candidate.id, score: score, positions: positions.clone() }
		})
	found.sort_with_compare(fn (a &PositionedMatch, b &PositionedMatch) int {
		if a.score != b.score { return if a.score > b.score { -1 } else { 1 } }
		return a.id - b.id
	})
	for item in found {
		picker.matches << PickerMatch{ id: item.id, score: item.score }
		picker.positions << item.positions.clone()
	}
	drop_owned(found)
}

fn (mut picker FuzzyPicker) move_selection(rows int) {
	picker.selected = imax(0, imin(picker.matches.len - 1, picker.selected + rows))
}

fn (mut editor Editor) run_command_match(index int) ! {
	if index >= editor.commands.matches.len { return }
	command := command_specs[editor.commands.matches[index].id].command
	editor.dismiss_prompt()
	editor.needs_redraw = true
	editor.run_command(command)!
}

fn (mut editor Editor) click_command_match(x f64, y f64) ! {
	$if macos {
		editor.click_zed_command_match(x, y)!
		return
	}
	layout := editor.picker_layout(editor.commands.selected, picker_row_height)
	index := layout.row_at(x, y) or { return }
	editor.run_command_match(index)!
}

fn command_shortcut(spec &CommandSpec) string {
	$if macos {
		if spec.command == .go_to_line { return 'Ctrl+G' }
		// Zed's Ctrl+Tab opens the tab switcher; Cmd+} and Cmd+{ cycle.
		if spec.command == .next_tab { return 'Cmd+}' }
		if spec.command == .previous_tab { return 'Cmd+{' }
		return spec.shortcut.replace_each(['Ctrl+', 'Cmd+', 'Alt+', 'Option+'])
	}
	return spec.shortcut.clone()
}

fn (mut editor Editor) draw_command_palette() ! {
	$if macos {
		editor.draw_zed_command_palette()!
		return
	}
	layout := editor.picker_layout(editor.commands.selected, picker_row_height)
	title := 'Command Palette'
	editor.draw_picker_header(layout, &title)!
	end := imin(editor.commands.matches.len, layout.first + layout.rows)
	for index in layout.first .. end {
		y := layout.top + picker_rows_top + (index - layout.first) * picker_row_height
		if index == editor.commands.selected {
			editor.window.fill_rect(editorplatform.Rect{ x: layout.left + 12, y: y, width: layout.width - 24, height: picker_row_height }, editor.theme.selection)!
		}
		spec := &command_specs[editor.commands.matches[index].id]
		mut right := layout.left + layout.width - 20
		if layout.width >= 360 && spec.shortcut.len > 0 {
			shortcut := command_shortcut(spec)
			defer { unsafe { shortcut.free() } }
			metrics := editor.window.measure_ui_text(&shortcut, 12)!
			right -= metrics.width
			editor.window.draw_ui_text(&shortcut, right, y + 4, 12, editor.theme.muted)!
			right -= 12
		}
		left := layout.left + 20
		editor.window.push_clip(editorplatform.Rect{ x: left, y: y, width: fmax(1, right - left), height: picker_row_height })!
		editor.window.draw_ui_text(&spec.label, left, y + 3, 13, editor.theme.foreground)!
		editor.window.pop_clip()!
	}
	editor.window.pop_clip()!
	hint := if end == 0 { 'No matching commands' } else { '↑ ↓  Select     Enter  Run     Esc  Close' }
	editor.window.draw_ui_text(&hint, layout.left + 20, layout.top + layout.height - 23, 12, editor.theme.muted)!
}
