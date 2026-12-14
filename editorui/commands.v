// SPDX-License-Identifier: GPL-3.0-or-later
module editorui

import editorapp
import editorplatform
import textcase

enum EditorCommand {
	open_path
	open_path_text
	open_selected_file
	open_file_at_caret
	open_document_context_menu
	find_file
	find_file_in_folder
	go_to_file_symbol
	go_to_symbol_under_caret
	go_to_next_symbol
	go_to_previous_symbol
	new_tab
	new_project_file
	new_project_folder
	duplicate_project_entry
	trash_project_entry
	copy_project_entry
	cut_project_entry
	paste_project_entry
	rename_project_entry
	move_project_entry
	save
	save_all
	save_as
	save_as_path
	reload
	keep_preview_tab
	close_tab
	close_other_tabs
	close_tabs_to_right
	close_tabs_to_left
	close_all_tabs
	close_clean_tabs
	reopen_tab
	recently_closed_tabs
	recently_opened_files
	switch_tab
	switch_last_active_tab
	first_tab
	last_tab
	next_tab
	previous_tab
	move_tab_left
	move_tab_right
	quit
	undo
	redo
	undo_selection
	redo_selection
	find_text
	use_selection_for_find
	find_next
	find_previous
	find_next_selection_occurrence
	find_previous_selection_occurrence
	find_project
	find_in_folder
	replace
	go_to_line
	go_to_previous_change
	go_to_next_change
	go_back
	go_forward
	save_location
	clear_navigation_history
	toggle_bookmark
	toggle_bookmark_with_label
	fold
	unfold
	toggle_fold
	unfold_all
	// Zed's Fold All (Cmd+K Cmd+0) and Fold at Level 1 to 9 (Cmd+K Cmd+1-9).
	fold_all
	fold_at_level_1
	fold_at_level_2
	fold_at_level_3
	fold_at_level_4
	fold_at_level_5
	fold_at_level_6
	fold_at_level_7
	fold_at_level_8
	fold_at_level_9
	// Zed's Fold Recursive and Unfold Recursive (Cmd+K Cmd+[ and Cmd+]).
	fold_recursive
	unfold_recursive
	edit_bookmark_label
	view_bookmarks
	go_to_next_bookmark
	go_to_previous_bookmark
	scroll_caret_top
	scroll_caret_center
	scroll_caret_bottom
	move_to_previous_subword_start
	move_to_next_subword_end
	select_to_previous_subword_start
	select_to_next_subword_end
	delete_to_previous_subword_start
	delete_to_next_subword_end
	move_to_start_of_paragraph
	move_to_end_of_paragraph
	select_to_start_of_paragraph
	select_to_end_of_paragraph
	line_ending
	toggle_read_only
	toggle_project
	reveal_project_file
	reveal_in_finder
	open_in_default_app
	refresh_project
	expand_project_tree
	collapse_project_tree
	unfold_project_directory
	fold_project_directory
	toggle_wrap
	toggle_line_numbers
	toggle_relative_line_numbers
	toggle_comment
	toggle_block_comment
	// Zed's Rewrap (Cmd+K Q and Cmd+K Cmd+Q).
	rewrap
	newline_above
	newline_below
	insert_uuid_v4
	insert_uuid_v7
	indent_lines
	outdent_lines
	convert_indentation_to_spaces
	convert_indentation_to_tabs
	convert_to_upper_case
	convert_to_lower_case
	convert_to_title_case
	convert_to_sentence_case
	convert_to_opposite_case
	toggle_case
	convert_to_snake_case
	convert_to_kebab_case
	convert_to_camel_case
	convert_to_pascal_case
	convert_to_base64
	convert_from_base64
	delete_lines
	delete_to_beginning_of_line
	delete_to_end_of_line
	transpose_characters
	join_lines
	join_lines_without_spaces
	sort_lines
	sort_lines_case_insensitive
	sort_lines_by_length
	reverse_lines
	remove_duplicate_lines
	remove_duplicate_lines_case_insensitive
	remove_blank_lines
	trim_trailing_whitespace
	ensure_final_newline
	jump_to_bracket
	jump_to_enclosing_bracket
	select_enclosing_brackets
	select_inside_delimiters
	select_around_delimiters
	remove_enclosing_brackets
	remove_enclosing_delimiters
	move_lines_up
	move_lines_down
	duplicate_lines_up
	duplicate_lines_down
	duplicate_selection
	select_line
	select_word
	select_all
	// Zed's Select Next Occurrence (Cmd+D) and Add Cursor Above and Below
	// (Alt+Cmd+Up and Down), for the Selection Controls menu.
	select_next_occurrence
	// Zed's Select Next with replace_newest (Cmd+K Cmd+D).
	select_next_replacing_newest
	add_cursor_above
	add_cursor_below
	toggle_selection_menu
	select_language
	copy
	copy_and_trim
	// A Zed action zed.v doesn't have yet, named by its menu item.
	unavailable_action
	copy_path
	copy_relative_path
	copy_file_location
	copy_caret_location
	copy_local_file_link
	copy_local_caret_link
	copy_file_name
	copy_file_name_without_extension
	cut
	cut_to_end_of_line
	paste
	paste_above_line
	paste_with_matching_indentation
	increase_font
	decrease_font
	reset_font
}

fn shortcut_command(key u64, shift bool) ?EditorCommand {
	return match key {
		`o` { if shift { EditorCommand.go_to_file_symbol } else { EditorCommand.open_path } }
		`p` { .find_file }
		`n` { .new_tab }
		`s` { if shift { EditorCommand.save_as } else { EditorCommand.save } }
		`r` { if shift { ?EditorCommand(.reload) } else { none } }
		`w` { .close_tab }
		`t` { if shift { ?EditorCommand(.reopen_tab) } else { none } }
		`q` { .quit }
		`z` { if shift { EditorCommand.redo } else { EditorCommand.undo } }
		`y` { .redo }
		`f` { if shift { EditorCommand.find_project } else { EditorCommand.find_text } }
		`e` { if !shift { ?EditorCommand(.use_selection_for_find) } else { none } }
		`g` { if shift { EditorCommand.find_previous } else { EditorCommand.find_next } }
		`h` { .replace }
		`l` { if shift { EditorCommand.line_ending } else { EditorCommand.go_to_line } }
		`/` { .toggle_comment }
		editorplatform.key_enter { if shift { EditorCommand.newline_above } else { EditorCommand.newline_below } }
		editorplatform.key_up {
			if shift { EditorCommand.select_to_start_of_paragraph } else { EditorCommand.move_to_start_of_paragraph }
		}
		editorplatform.key_down {
			if shift { EditorCommand.select_to_end_of_paragraph } else { EditorCommand.move_to_end_of_paragraph }
		}
		`]` { .indent_lines }
		`[` { .outdent_lines }
		`k` { if shift { ?EditorCommand(.delete_lines) } else { none } }
		`j` { if shift { EditorCommand.join_lines_without_spaces } else { EditorCommand.join_lines } }
		`\\`, `|` { if shift { ?EditorCommand(.jump_to_bracket) } else { none } }
		`a` { .select_all }
		`i` { if !shift { ?EditorCommand(.select_line) } else { none } }
		`c` { .copy }
		`x` { .cut }
		`v` { .paste }
		`=`, `+` { .increase_font }
		`-` { .decrease_font }
		`0` { if !shift { ?EditorCommand(.reset_font) } else { none } }
		else { none }
	}
}

fn (mut editor Editor) run_command(command EditorCommand) ! {
	active := editor.active_tab
	editor.status = ''
	$if macos {
		if command in commands_at_each_selection && editor.tabs[active].document.has_other_selections()
			&& !editor.project.focused {
			editor.run_command_at_each_selection(command)!
			editor.focus_document()
			editor.tabs[active].preferred_x = -1
			editor.changed()
			return
		}
	}
	match command {
		.open_path {
			editor.open_file_or_folder()
			return
		}
		.open_path_text { editor.begin_prompt(.open, ''.to_owned()) }
		.open_selected_file, .open_file_at_caret {
			editor.open_file_references(command == .open_file_at_caret) or { editor.report(err.msg()) }
			return
		}
		.open_document_context_menu {
			editor.open_document_menu_at_caret()!
			return
		}
		.find_file {
			editor.begin_file_picker()
			return
		}
		.find_file_in_folder {
			editor.begin_folder_file_picker()
			return
		}
		.go_to_file_symbol {
			editor.begin_file_symbol_picker()
			return
		}
		.go_to_symbol_under_caret {
			editor.go_to_symbol_under_caret()!
			return
		}
		.go_to_next_symbol, .go_to_previous_symbol {
			if !editor.tabs[active].document.supports_file_symbols() {
				editor.report('File symbols are available in V and Rust files.')
				return
			}
			forward := command == .go_to_next_symbol
			target := editor.tabs[active].highlights.adjacent_file_symbol(&editor.tabs[active].document, forward) or {
				editor.report(if forward { 'No later symbol in this file.' } else { 'No earlier symbol in this file.' })
				return
			}
			editor.jump_to_offset(target)
			return
		}
		.new_tab {
			editor.add_tab(editorapp.new_untitled())
			return
		}
		.new_project_file, .new_project_folder {
			editor.begin_project_create(command == .new_project_folder, true)
			return
		}
		.duplicate_project_entry {
			editor.duplicate_project_entry() or { editor.report(err.msg()) }
			return
		}
		.trash_project_entry {
			$if macos { editor.trash_project_entry(true) or { editor.report(err.msg()) } }
			return
		}
		.copy_project_entry, .cut_project_entry {
			editor.copy_project_entry(command == .cut_project_entry) or { editor.report(err.msg()) }
			return
		}
		.paste_project_entry {
			editor.paste_project_entry(editor.project.selected) or { editor.report(err.msg()) }
			return
		}
		.rename_project_entry, .move_project_entry {
			editor.begin_project_move(command == .move_project_entry)
			return
		}
		.save {
			editor.save_document()
			return
		}
		.save_all {
			editor.start_save_all()
			return
		}
		.save_as {
			editor.begin_save_as()
			return
		}
		.save_as_path {
			editor.begin_prompt(.save_as, editor.tabs[active].document.path.clone())
			return
		}
		.reload {
			editor.focus_document()
			editor.request_reload()
			return
		}
		.keep_preview_tab {
			editor.promote_preview_tab(active)
			return
		}
		.close_tab {
			editor.close_tab(active)
			return
		}
		.close_other_tabs {
			editor.close_other_tabs(active)
			return
		}
		.close_tabs_to_right {
			editor.close_tabs_to_right(active)
			return
		}
		.close_tabs_to_left {
			editor.close_tabs_to_left(active)
			return
		}
		.close_clean_tabs {
			editor.close_clean_tabs()
			return
		}
		.close_all_tabs {
			editor.begin_close_tabs(.close_all_tabs, -1)
			return
		}
		.reopen_tab {
			editor.reopen_closed_tab() or { editor.report(err.msg()) }
			return
		}
		.recently_closed_tabs {
			editor.begin_tab_picker(.closed_tab_picker)
			return
		}
		.recently_opened_files {
			editor.begin_tab_picker(.recent_file_picker)
			return
		}
		.switch_tab {
			editor.begin_tab_picker(.tab_picker)
			return
		}
		.switch_last_active_tab {
			editor.switch_last_active_tab()
			return
		}
		.first_tab, .last_tab {
			editor.activate_tab_number(if command == .first_tab { 1 } else { 9 })
			return
		}
		.next_tab, .previous_tab {
			editor.focus_document()
			editor.cycle_tab(command == .previous_tab)
			return
		}
		.move_tab_left, .move_tab_right {
			editor.move_tab(active, command == .move_tab_left)
			return
		}
		.quit {
			editor.request_quit()
			return
		}
		.undo, .redo {
			$if macos {
				if editor.project.focused {
					editor.apply_project_history(command == .redo) or { editor.report(err.msg()) }
					return
				}
			}
			if editor.tabs[active].document.read_only {
				editor.report('The document is read-only.')
				return
			}
			top := editor.tabs[active].document.history_view_anchor(command == .redo,
				editor.tabs[active].viewport_offset())
			was_dirty := editor.tabs[active].document.is_dirty()
			applied := if command == .undo {
				editor.tabs[active].document.undo()
			} else {
				editor.tabs[active].document.redo()
			}
			if !applied {
				editor.needs_redraw = true
				return
			}
			if was_dirty != editor.tabs[active].document.is_dirty() {
				editor.refresh_search_link_history(&editor.tabs[active].document.path, !was_dirty)
			}
			if editor.tabs[active].saved_search.tab_id != 0 {
				editor.tabs[active].saved_search.checkpoint.record_history_move(&editor.tabs[active].document,
					command == .redo)
			}
			if anchor := top {
				offset := editor.tabs[active].document.offset_for_anchor(&anchor)
				editor.tabs[active].restore_reloaded_view(offset)
				editor.redraw_with_caret()
				return
			}
		}
		.undo_selection, .redo_selection {
			redo := command == .redo_selection
			applied := if redo {
				editor.tabs[active].document.redo_selection()
			} else {
				editor.tabs[active].document.undo_selection()
			}
			if !applied {
				editor.report(if redo { 'No later selection.' } else { 'No earlier selection.' })
				return
			}
			editor.vertical_goal = none
		}
		.find_text {
			initial := editor.search_seed()
			$if macos {
				editor.open_search_bar(initial, false)
			} $else {
				editor.begin_prompt(.find, initial)
			}
			editor.focus_document()
			return
		}
		.find_next, .find_previous {
			editor.focus_document()
			editor.search(command == .find_previous)
			return
		}
		.find_next_selection_occurrence, .find_previous_selection_occurrence {
			editor.focus_document()
			if !editor.find_selection_occurrence(command == .find_previous_selection_occurrence)! { return }
		}
		.use_selection_for_find {
			editor.focus_document()
			editor.use_selection_for_find()!
			editor.needs_redraw = true
			return
		}
		.find_project {
			editor.begin_project_search(editor.local_search_root(), ''.to_owned())
			return
		}
		.find_in_folder {
			editor.begin_project_folder_search()
			return
		}
		.replace {
			$if macos {
				editor.open_search_bar(editor.search_seed(), true)
			} $else {
				editor.begin_prompt(.replace_query, editor.tabs[active].search_query.clone())
			}
			editor.focus_document()
			return
		}
		.go_to_line {
			editor.line_prompt_frame = none
			editor.begin_prompt(.go_to_line, ''.to_owned())
			return
		}
		.go_to_previous_change, .go_to_next_change {
			backward := command == .go_to_previous_change
			target := editor.tabs[active].document.adjacent_change(backward) or {
				editor.report(if backward { 'No earlier edit location in this file.' } else { 'No later edit location in this file.' })
				return
			}
			editor.jump_to_offset(target)
			return
		}
		.go_back, .go_forward {
			editor.navigate_history(command == .go_back)
			return
		}
		.save_location {
			location := editor.navigation_location()
			push_navigation(mut editor.navigation_back, location)
			editor.report('Location saved to navigation history.')
			return
		}
		.clear_navigation_history {
			editor.request_clear_navigation_history()
			return
		}
		.fold { editor.fold_at_caret() }
		.unfold { editor.unfold_at_caret() }
		.toggle_fold { editor.toggle_fold_at_caret() }
		.fold_all { editor.fold_all() }
		.fold_at_level_1, .fold_at_level_2, .fold_at_level_3, .fold_at_level_4, .fold_at_level_5, .fold_at_level_6,
		.fold_at_level_7, .fold_at_level_8, .fold_at_level_9 {
			editor.fold_at_level(int(command) - int(EditorCommand.fold_at_level_1) + 1)
		}
		.fold_recursive { editor.fold_recursive() }
		.unfold_recursive { editor.unfold_recursive() }
		.unfold_all {
			if !editor.tabs[active].document.unfold_all() { editor.report('Nothing is folded.') }
			editor.needs_redraw = true
		}
		.toggle_bookmark {
			added := editor.tabs[active].document.toggle_bookmark()
			editor.report(if added { 'Bookmark added.' } else { 'Bookmark removed.' })
			return
		}
		.toggle_bookmark_with_label {
			label := editor.tabs[active].document.bookmark_label_at_caret() or {
				editor.begin_prompt(.bookmark_label, ''.to_owned())
				return
			}
			drop_owned(label)
			editor.tabs[active].document.toggle_bookmark()
			editor.report('Bookmark removed.')
			return
		}
		.edit_bookmark_label {
			label := editor.tabs[active].document.bookmark_label_at_caret() or {
				editor.report('No bookmark on this line.')
				return
			}
			editor.begin_prompt(.bookmark_label, label)
			return
		}
		.view_bookmarks {
			editor.begin_bookmark_picker()
			return
		}
		.go_to_next_bookmark, .go_to_previous_bookmark {
			row := editor.tabs[active].document.adjacent_bookmark(command == .go_to_previous_bookmark) or {
				editor.report('No bookmarks in this tab.')
				return
			}
			origin := editor.navigation_location()
			editor.go_to_location(editorapp.FileLocation{ line: u32(row + 1) })
			editor.record_navigation(origin)
			return
		}
		.scroll_caret_top, .scroll_caret_center, .scroll_caret_bottom {
			rows := editor.visible_rows()
			row := match command {
				.scroll_caret_center { rows / 2 }
				.scroll_caret_bottom { rows - 1 }
				else { 0 }
			}
			editor.scroll_caret_to_viewport_row(row)!
			editor.changed()
			return
		}
		.move_to_previous_subword_start, .move_to_next_subword_end, .select_to_previous_subword_start, .select_to_next_subword_end {
			direction := if command in [.move_to_next_subword_end, .select_to_next_subword_end] { 1 } else { -1 }
			extend := command in [.select_to_previous_subword_start, .select_to_next_subword_end]
			editor.move_word(direction, extend, true)!
		}
		.delete_to_previous_subword_start, .delete_to_next_subword_end {
			direction := if command == .delete_to_next_subword_end { 1 } else { -1 }
			editor.delete_word(direction, true)!
		}
		.move_to_start_of_paragraph, .move_to_end_of_paragraph, .select_to_start_of_paragraph, .select_to_end_of_paragraph {
			forward := command in [.move_to_end_of_paragraph, .select_to_end_of_paragraph]
			extend := command in [.select_to_start_of_paragraph, .select_to_end_of_paragraph]
			editor.tabs[active].document.move_paragraph(forward, extend)
		}
		.line_ending {
			editor.open_line_ending_menu()
			return
		}
		.toggle_read_only {
			editor.cancel_paste()
			read_only := editor.tabs[active].document.toggle_read_only()
			editor.report(if read_only { 'Read-only mode on.' } else { 'Read-only mode off.' })
			return
		}
		.toggle_project {
			editor.toggle_project()
			return
		}
		.reveal_project_file {
			editor.reveal_active_file_in_project() or { editor.report(err.msg()) }
			return
		}
		.reveal_in_finder {
			editor.reveal_current_path_in_finder()
			return
		}
		.open_in_default_app {
			editor.open_project_entry_in_default_app() or { editor.report(err.msg()) }
			return
		}
		.refresh_project {
			if editor.project.tree.root.len > 0 {
				editor.refresh_project()
			} else {
				editor.report('Open a folder before refreshing the project.')
			}
			return
		}
		.expand_project_tree, .collapse_project_tree {
			editor.change_project_branch(-1, command == .expand_project_tree)
			return
		}
		.unfold_project_directory, .fold_project_directory {
			editor.change_project_folder_folding(command)
			return
		}
		.toggle_wrap {
			editor.prepare_reflow()!
			editor.toggle_soft_wrap()
			return
		}
		.toggle_line_numbers {
			editor.prepare_reflow()!
			hidden := !editor.tabs[active].hide_line_numbers
			editor.tabs[active].hide_line_numbers = hidden
			editor.tabs[active].caret_at_wrap_end = false
			editor.tabs[active].preferred_x = -1
			editor.redraw_with_caret()
			editor.report(if hidden { 'Line numbers hidden' } else { 'Line numbers shown' })
			return
		}
		.toggle_relative_line_numbers {
			relative := !editor.tabs[active].relative_numbers
			editor.tabs[active].relative_numbers = relative
			editor.report(if relative { 'Relative line numbers on' } else { 'Relative line numbers off' })
			return
		}
		.toggle_comment { editor.tabs[active].document.toggle_line_comment() or { editor.report(err.msg()) } }
		.toggle_block_comment {
			editor.tabs[active].document.toggle_block_comment(mut editor.tabs[active].highlights) or {
				editor.report(err.msg())
			}
		}
		.rewrap {
			editor.tabs[active].document.rewrap(mut editor.tabs[active].highlights) or { editor.report(err.msg()) }
		}
		.newline_above, .newline_below {
			editor.tabs[active].document.insert_adjacent_line_with_highlights(command == .newline_below,
				mut editor.tabs[active].highlights) or { editor.report(err.msg()) }
		}
		.insert_uuid_v4, .insert_uuid_v7 {
			editor.tabs[active].document.insert_uuid(command == .insert_uuid_v7) or { editor.report(err.msg()) }
		}
		.indent_lines { editor.tabs[active].document.indent() or { editor.report(err.msg()) } }
		.outdent_lines { editor.tabs[active].document.outdent() or { editor.report(err.msg()) } }
		.convert_indentation_to_spaces, .convert_indentation_to_tabs {
			use_tabs := command == .convert_indentation_to_tabs
			editor.tabs[active].document.convert_indentation(use_tabs) or { editor.report(err.msg()) }
		}
		.delete_lines { editor.tabs[active].document.delete_lines() or { editor.report(err.msg()) } }
		.delete_to_beginning_of_line, .delete_to_end_of_line, .cut_to_end_of_line {
			editor.remove_to_line_edge(command)!
		}
		.transpose_characters { editor.transpose_characters()! }
		.join_lines {
			editor.tabs[active].document.join_lines_with_highlights(mut editor.tabs[active].highlights) or {
				editor.report(err.msg())
			}
		}
		.join_lines_without_spaces {
			editor.tabs[active].document.join_lines_without_spaces(mut editor.tabs[active].highlights) or {
				editor.report(err.msg())
			}
		}
		.sort_lines { editor.tabs[active].document.sort_lines() or { editor.report(err.msg()) } }
		.sort_lines_case_insensitive {
			editor.tabs[active].document.sort_lines_case_insensitive() or { editor.report(err.msg()) }
		}
		.sort_lines_by_length { editor.tabs[active].document.sort_lines_by_length() or { editor.report(err.msg()) } }
		.reverse_lines { editor.tabs[active].document.reverse_lines() or { editor.report(err.msg()) } }
		.remove_duplicate_lines { editor.tabs[active].document.remove_duplicate_lines() or { editor.report(err.msg()) } }
		.remove_duplicate_lines_case_insensitive {
			editor.tabs[active].document.remove_duplicate_lines_case_insensitive() or { editor.report(err.msg()) }
		}
		.remove_blank_lines { editor.tabs[active].document.remove_blank_lines() or { editor.report(err.msg()) } }
		.trim_trailing_whitespace { editor.tabs[active].document.trim_trailing_whitespace() or { editor.report(err.msg()) } }
		.ensure_final_newline { editor.tabs[active].document.ensure_final_newline() or { editor.report(err.msg()) } }
		.jump_to_bracket {
			if pair := editor.tabs[active].highlights.matching_brackets(&editor.tabs[active].document) {
				origin := editor.navigation_location()
				editor.tabs[active].document.set_cursor(pair.target, false)
				editor.tabs[active].caret_at_wrap_end = false
				editor.record_navigation(origin)
			} else {
				editor.report('No matching bracket at the caret.')
			}
		}
		.jump_to_enclosing_bracket {
			if offset := editor.tabs[active].highlights.enclosing_bracket_at_caret(&editor.tabs[active].document) {
				origin := editor.navigation_location()
				editor.tabs[active].document.set_cursor(offset, false)
				editor.tabs[active].caret_at_wrap_end = false
				editor.record_navigation(origin)
			} else {
				editor.report('No enclosing bracket at the caret.')
			}
		}
		.select_enclosing_brackets, .select_inside_delimiters, .select_around_delimiters {
			candidate := match command {
				.select_inside_delimiters {
					editor.tabs[active].highlights.inside_delimiters(&editor.tabs[active].document)
				}
				.select_around_delimiters {
					editor.tabs[active].highlights.around_delimiters(&editor.tabs[active].document)
				}
				else { editor.tabs[active].highlights.enclosing_brackets(&editor.tabs[active].document) }
			}
			if range := candidate {
				if editor.tabs[active].document.cursor < editor.tabs[active].document.anchor {
					editor.tabs[active].document.select_range(range.end, range.start)
				} else {
					editor.tabs[active].document.select_range(range.start, range.end)
				}
			} else {
				editor.report(if command == .select_enclosing_brackets {
					'No larger enclosing bracket pair.'
				} else {
					'No larger delimiter selection.'
				})
			}
		}
		.remove_enclosing_brackets {
			editor.tabs[active].document.remove_enclosing_brackets(mut editor.tabs[active].highlights) or {
				editor.report(err.msg())
			}
		}
		.remove_enclosing_delimiters {
			editor.tabs[active].document.remove_enclosing_delimiters(mut editor.tabs[active].highlights) or {
				editor.report(err.msg())
			}
		}
		.move_lines_up, .move_lines_down {
			editor.tabs[active].document.move_lines(command == .move_lines_down) or { editor.report(err.msg()) }
		}
		.duplicate_lines_up, .duplicate_lines_down {
			editor.tabs[active].document.duplicate_lines(command == .duplicate_lines_down) or { editor.report(err.msg()) }
		}
		.duplicate_selection { editor.tabs[active].document.duplicate_selection() or { editor.report(err.msg()) } }
		.select_line { editor.tabs[active].document.select_lines() }
		.select_word { editor.select_words()! }
		.convert_to_upper_case { editor.convert_text_case(.uppercase)! }
		.convert_to_lower_case { editor.convert_text_case(.lowercase)! }
		.convert_to_title_case { editor.convert_text_case(.title)! }
		.convert_to_sentence_case { editor.convert_text_case(.sentence)! }
		.convert_to_opposite_case { editor.convert_text_case(.opposite)! }
		.toggle_case { editor.convert_text_case(.toggle)! }
		.convert_to_snake_case { editor.convert_text_case(.snake)! }
		.convert_to_kebab_case { editor.convert_text_case(.kebab)! }
		.convert_to_camel_case { editor.convert_text_case(.lower_camel)! }
		.convert_to_pascal_case { editor.convert_text_case(.upper_camel)! }
		.convert_to_base64, .convert_from_base64 {
			decode := command == .convert_from_base64
			if editor.tabs[active].document.has_other_selections() && !editor.project.focused {
				ranges := editor.conversion_ranges(decode)!
				if ranges.any(it.start == it.end) {
					editor.report(if decode { 'No Base64 text at the caret.' } else { 'No word at the caret.' })
					return
				}
				editor.tabs[active].document.convert_base64_at_selections(&ranges, decode) or {
					editor.report(err.msg())
					return
				}
			} else {
				range := if editor.tabs[active].document.has_selection() {
					editor.tabs[active].document.selection_range()
				} else if decode {
					editor.tabs[active].document.base64_range_at_caret()
				} else {
					editor.word_at_caret()!
				}
				if range.start == range.end {
					editor.report(if decode { 'No Base64 text at the caret.' } else { 'No word at the caret.' })
					return
				}
				editor.tabs[active].document.convert_base64(range, decode) or { editor.report(err.msg()) }
			}
		}
		.select_all { editor.tabs[active].document.select_all() }
		.select_next_occurrence, .select_next_replacing_newest {
			editor.focus_document()
			editor.select_next_occurrence(command == .select_next_replacing_newest)!
			return
		}
		.add_cursor_above, .add_cursor_below {
			editor.focus_document()
			editor.add_selection_vertically(command == .add_cursor_below)!
			editor.needs_redraw = true
			return
		}
		.toggle_selection_menu { editor.selection_menu_hidden = !editor.selection_menu_hidden }
		.select_language {
			$if macos {
				editor.begin_language_selector()
				return
			} $else {
				editor.report('Language selection is not available yet.')
			}
		}
		.copy_path, .copy_relative_path {
			editor.copy_path(command == .copy_relative_path) or { editor.report(err.msg()) }
			return
		}
		.copy_file_location, .copy_caret_location {
			editor.copy_file_location(command == .copy_caret_location) or { editor.report(err.msg()) }
			return
		}
		.copy_local_file_link, .copy_local_caret_link {
			editor.copy_local_file_link(command == .copy_local_caret_link) or { editor.report(err.msg()) }
			return
		}
		.copy_file_name, .copy_file_name_without_extension {
			editor.copy_file_name(command == .copy_file_name_without_extension) or { editor.report(err.msg()) }
			return
		}
		.copy_and_trim {
			text := editor.tabs[active].document.copy_and_trim_text()
			defer { drop_owned(text) }
			if text.len > 0 { editor.window.set_clipboard(&text) or { editor.report(err.msg()) } }
			editor.needs_redraw = true
			return
		}
		.unavailable_action {
			editor.report('This action is not available yet.')
			return
		}
		.copy, .cut {
			if command == .cut && editor.tabs[active].document.read_only {
				editor.report('The document is read-only.')
				return
			}
			// Copy clears the status but leaves the viewport and caret geometry alone.
			if command == .copy { editor.needs_redraw = true }
			// Empty selections copy and cut their entire lines.
			if editor.tabs[active].document.has_other_selections() && !editor.project.focused {
				text := editor.copy_selections()
				defer { drop_owned(text) }
				editor.window.set_clipboard(&text) or {
					editor.report(err.msg())
					return
				}
				if command == .cut {
					ranges := editor.cut_selection_ranges()
					editor.tabs[active].document.break_undo_group()
					editor.tabs[active].document.replace_selections(&ranges, ''.to_owned()) or {
						editor.report(err.msg())
						return
					}
					editor.tabs[active].document.break_undo_group()
					editor.changed()
				}
				return
			}
			has_selection := editor.tabs[active].document.has_selection()
			text := if has_selection {
				editor.tabs[active].document.selected_text()
			} else if editor.project.focused {
				''.to_owned()
			} else {
				document := &editor.tabs[active].document
				row := document.position(document.cursor).row
				document.text_range(document.line_start(row), document.line_start(row + 1))
			}
			defer { drop_owned(text) }
			if text.len > 0 {
				editor.window.set_clipboard(&text) or {
					editor.report(err.msg())
					return
				}
				if command == .cut {
					if has_selection {
						editor.tabs[active].document.insert(''.to_owned()) or { editor.report(err.msg()) }
					} else {
						editor.tabs[active].document.delete_lines() or { editor.report(err.msg()) }
					}
				}
			}
			if command == .copy { return }
		}
		.paste, .paste_above_line, .paste_with_matching_indentation {
			mode := match command {
				.paste_above_line { PasteMode.above_line }
				.paste_with_matching_indentation { PasteMode.match_indentation }
				else { PasteMode.text }
			}
			// The clipboard reply reveals the caret once the edit succeeds.
			editor.request_paste(mode)
			editor.focus_document()
			editor.needs_redraw = true
			return
		}
		.increase_font, .decrease_font, .reset_font {
			size := match command {
				.increase_font { fmin(36, editor.font_size + 1) }
				.decrease_font { fmax(10, editor.font_size - 1) }
				else { default_editor_font_size }
			}
			editor.set_font_size(size)!
			editor.focus_document()
			editor.redraw_with_caret()
			return
		}
	}
	editor.focus_document()
	editor.tabs[editor.active_tab].preferred_x = -1
	editor.tabs[editor.active_tab].caret_at_wrap_end = false
	editor.changed()
}

fn (mut editor Editor) conversion_ranges(decode_base64 bool) ![]editorapp.SelectionRange {
	active := editor.active_tab
	mut ranges := []editorapp.SelectionRange{}
	for selection in editor.tabs[active].document.selections() {
		ranges << if selection.anchor != selection.cursor {
			selection.range()
		} else if decode_base64 {
			editor.tabs[active].document.base64_range_at_offset(selection.cursor)
		} else {
			editor.word_at_offset(selection.cursor)!
		}
	}
	return ranges
}

fn (mut editor Editor) convert_text_case(style textcase.Style) ! {
	active := editor.active_tab
	if editor.tabs[active].document.has_other_selections() && !editor.project.focused {
		ranges := editor.conversion_ranges(false)!
		editor.tabs[active].document.convert_case_at_selections(&ranges, style) or { editor.report(err.msg()) }
		return
	}
	range := if editor.tabs[active].document.has_selection() {
		editor.tabs[active].document.selection_range()
	} else {
		editor.word_at_caret()!
	}
	if range.start == range.end {
		editor.report('No word at the caret.')
		return
	}
	editor.tabs[active].document.convert_text_case(range, style) or { editor.report(err.msg()) }
}

fn subword_move_command(forward bool, extend bool) EditorCommand {
	if forward { return if extend { .select_to_next_subword_end } else { .move_to_next_subword_end } }
	return if extend { .select_to_previous_subword_start } else { .move_to_previous_subword_start }
}
