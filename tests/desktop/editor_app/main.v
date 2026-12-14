// SPDX-License-Identifier: GPL-3.0-or-later
module main

import modules.application.editorapp
import modules.platform.native.editorplatform as platform
import modules.application.editorui
import os

fn send(mut editor editorui.Editor, key u64, modifiers u32, text string) {
	event := platform.Event{ kind: .key_down, key: key, modifiers: modifiers, text: text }
	editor.handle_event(&event) or { panic(err) }
}

// A crashed run can leave files behind until its PID is reused. Only clean
// up a directory that this process created exclusively.
fn new_integration_root() !string {
	build := os.join_path(os.getwd(), 'build')
	os.mkdir_all(build)!
	base := os.join_path(build, 'editor-integration-' + os.getpid().str())
	for attempt in 0 .. 100 {
		path := if attempt == 0 { base.clone() } else { base + '-' + attempt.str() }
		os.mkdir(path) or {
			if os.exists(path) { continue }
			return err
		}
		return path
	}
	return error('No free editor integration directory under ' + build)
}

fn main() {
	$if !ownership ? {
		$compile_error('Editor integration regressions require -ownership')
	}
	root := new_integration_root() or { panic(err) }
	defer { os.rmdir_all(root) or { panic(err) } }
	// --macos-only runs just the checks that drive a real AppKit window.
	$if macos {
		if '--macos-only' in os.args {
			check_live_suite(&root)
			return
		}
	}
	path := os.join_path(root, 'roundtrip.txt')
	png := os.join_path(root, 'editor-integration.png')
	document := editorapp.new_untitled()
	window := platform.headless(1000, 739) or { panic(err) }
	mut editor := editorui.new_editor(document, window, 1000, 739) or { panic(err) }

	// These go through the same event/action route as native keyboard delivery.
	// The native backend shapes and rasterizes the resulting document.
	send(mut editor, 0, 0, 'Hello, V!\nПривет мир\nCafe\u0301 👩‍💻\n'.to_owned())
	expected := editor.document().text()
	assert expected.contains('Привет')
	assert editor.document().is_dirty()
	send(mut editor, 115, platform.mod_control | platform.mod_shift, ''.to_owned())
	assert editor.prompt == .save_as
	send(mut editor, 0, 0, path.clone())
	send(mut editor, platform.key_enter, 0, ''.to_owned())
	assert editor.prompt == .none, editor.status
	assert os.read_file(path) or { panic(err) } == expected
	assert !editor.document().is_dirty()

	send(mut editor, 0, 0, 'tail'.to_owned())
	send(mut editor, 122, platform.mod_control, ''.to_owned())
	assert editor.document().text() == expected
	assert !editor.document().is_dirty()
	send(mut editor, 122, platform.mod_control | platform.mod_shift, ''.to_owned())
	assert editor.document().text().ends_with('tail')
	assert editor.document().is_dirty()

	send(mut editor, 102, platform.mod_control, ''.to_owned())
	send(mut editor, 0, 0, 'Привет'.to_owned())
	send(mut editor, platform.key_enter, 0, ''.to_owned())
	assert editor.document().selected_text() == 'Привет'
	send(mut editor, 104, platform.mod_control, ''.to_owned())
	// The modal Replace asks for the query first; Zed's search bar keeps it
	// and gives the replacement the keyboard.
	$if !macos { send(mut editor, platform.key_enter, 0, ''.to_owned()) }
	send(mut editor, 0, 0, 'Здравствуйте'.to_owned())
	send(mut editor, platform.key_enter, platform.mod_control, ''.to_owned())
	send(mut editor, platform.key_escape, 0, ''.to_owned())
	assert editor.document().text().contains('Здравствуйте мир')
	send(mut editor, 115, platform.mod_control, ''.to_owned())
	assert !editor.document().is_dirty()
	reopened := editorapp.open_document(path.clone()) or { panic(err) }
	assert reopened.text() == editor.document().text()

	// Replace All requires its advertised Ctrl+Enter shortcut. Shift+Enter
	// retains the ordinary replace-next behavior.
	send(mut editor, 97, platform.mod_control, ''.to_owned())
	send(mut editor, 0, 0, 'foo foo'.to_owned())
	$if macos {
		// Zed's search bar seeds the last query and gives the replacement the
		// keyboard. Shift+Tab and Tab move between the fields, the
		// replacement keeps its text, and Enter replaces the active match:
		// the one at the cursor.
		send(mut editor, platform.key_home, platform.mod_control, ''.to_owned())
		send(mut editor, 104, platform.mod_control, ''.to_owned())
		send(mut editor, platform.key_tab, platform.mod_shift, ''.to_owned())
		send(mut editor, 97, platform.mod_control, ''.to_owned())
		send(mut editor, 0, 0, 'foo'.to_owned())
		send(mut editor, platform.key_tab, 0, ''.to_owned())
		send(mut editor, 97, platform.mod_control, ''.to_owned())
		send(mut editor, 0, 0, 'bar'.to_owned())
		send(mut editor, platform.key_enter, 0, ''.to_owned())
	} $else {
		send(mut editor, 104, platform.mod_control, ''.to_owned())
		send(mut editor, 0, 0, 'foo'.to_owned())
		send(mut editor, platform.key_enter, 0, ''.to_owned())
		send(mut editor, 0, 0, 'bar'.to_owned())
		send(mut editor, platform.key_enter, platform.mod_shift, ''.to_owned())
	}
	assert editor.document().text() == 'bar foo'
	send(mut editor, platform.key_enter, platform.mod_control, ''.to_owned())
	assert editor.document().text() == 'bar bar'
	send(mut editor, platform.key_escape, 0, ''.to_owned())

	// Save As cannot overwrite another existing file merely by submitting its
	// path. Canceling or choosing another path keeps the old bytes untouched.
	existing_path := os.join_path(root, 'existing.txt')
	os.write_file(existing_path, 'keep these bytes') or { panic(err) }
	send(mut editor, 115, platform.mod_control | platform.mod_shift, ''.to_owned())
	send(mut editor, 0, 0, existing_path.clone())
	send(mut editor, platform.key_enter, 0, ''.to_owned())
	assert editor.prompt == .confirm_overwrite
	assert os.read_file(existing_path) or { panic(err) } == 'keep these bytes'
	send(mut editor, 110, 0, ''.to_owned())
	assert editor.prompt == .save_as
	send(mut editor, platform.key_enter, 0, ''.to_owned())
	send(mut editor, 121, 0, ''.to_owned())
	assert editor.prompt == .none, editor.status
	assert os.read_file(existing_path) or { panic(err) } == 'bar bar'
	assert !editor.document().is_dirty()

	// A delayed response is accepted only for an outstanding valid request.
	// Switching to a new document cannot acquire a previous paste destination.
	send(mut editor, 110, platform.mod_control, ''.to_owned())
	late_reply := platform.Event{ kind: .clipboard, text: 'old document paste'.to_owned(), clipboard_reply: true }
	editor.handle_event(&late_reply) or { panic(err) }
	assert editor.document().text() == ''
	send(mut editor, 0, 0, 'keep unsaved text'.to_owned())
	clipboard_error := platform.Event{ kind: .input_error, text: 'Clipboard owner cannot provide text'.to_owned(), clipboard_reply: true }
	editor.handle_event(&clipboard_error) or { panic(err) }
	assert editor.running && editor.document().text() == 'keep unsaved text'
	assert editor.status.contains('cannot provide text')

	// Native cursor stops preserve a combining sequence and a ZWJ emoji as one
	// deletion unit. The buffer itself retains authoritative UTF-8 byte offsets.
	send(mut editor, 97, platform.mod_control, ''.to_owned())
	send(mut editor, 0, 0, 'e\u0301👩‍💻'.to_owned())
	send(mut editor, platform.key_backspace, 0, ''.to_owned())
	assert editor.document().text() == 'e\u0301'
	send(mut editor, platform.key_backspace, 0, ''.to_owned())
	assert editor.document().text() == ''
	send(mut editor, 122, platform.mod_control, ''.to_owned())
	assert editor.document().text().len > 0
	send(mut editor, 97, platform.mod_control, ''.to_owned())
	send(mut editor, 0, 0, 'Zed V\nOwnership-checked editing\nПривет мир — café — 👩‍💻\n\nOpen • Edit • Save • Reopen\n'.to_owned())
	editor.frame() or { panic(err) }
	// Mouse coordinates come from the same native shaping used by drawing.
	prefix := 'Zed'
	prefix_width := editor.window.caret_x(&prefix, editorui.default_editor_font_size, prefix.len) or { panic(err) }
	mouse_down := platform.Event{ kind: .mouse_down, button: 1, x: editor.text_left(), y: 114 }
	editor.handle_event(&mouse_down) or { panic(err) }
	mouse_drag := platform.Event{ kind: .mouse_move, x: editor.text_left() + prefix_width, y: 114 }
	editor.handle_event(&mouse_drag) or { panic(err) }
	mouse_up := platform.Event{ kind: .mouse_up, button: 1 }
	editor.handle_event(&mouse_up) or { panic(err) }
	assert editor.document().selected_text() == 'Zed'
	resize := platform.Event{ kind: .resize, width: 1000, height: 700 }
	editor.handle_event(&resize) or { panic(err) }
	editor.frame() or { panic(err) }
	assert editor.window.ink_pixels() or { panic(err) } > 1000
	assert editor.window.pixel_checksum() or { panic(err) } != 0
	editor.window.save_png(&png) or { panic(err) }
	assert os.file_size(png) > 1000
	os.rename(png, os.join_path(os.getwd(), 'build', 'editor-integration.png')) or { panic(err) }

	// A dirty close is cancelable, and explicitly discarding closes the app.
	send(mut editor, 113, platform.mod_control, ''.to_owned())
	assert editor.prompt == .confirm_discard && editor.running
	send(mut editor, platform.key_escape, 0, ''.to_owned())
	assert editor.prompt == .none && editor.running && editor.document().is_dirty()
	send(mut editor, 113, platform.mod_control, ''.to_owned())
	send(mut editor, 100, 0, ''.to_owned())
	assert !editor.running
	println('editor integration: routed input, Unicode graphemes, undo/redo, find/replace, atomic save/reopen, overwrite decisions, canceled paste, recoverable input errors, mouse selection, dirty close, and real raster output passed')
	check_document_tabs(&root)
	check_close_other_tabs(&root) or { panic(err) }
	check_close_tabs_to_right(&root) or { panic(err) }
	check_close_tabs_to_left(&root) or { panic(err) }
	check_close_all_tabs(&root) or { panic(err) }
	check_tab_menu(&root) or { panic(err) }
	check_middle_click_close(&root) or { panic(err) }
	check_move_tabs(&root) or { panic(err) }
	check_tab_drag(&root) or { panic(err) }
	check_tab_drag_autoscroll(&root) or { panic(err) }
	check_switch_tab(&root) or { panic(err) }
	$if macos { check_tab_bar_buttons(&root) or { panic(err) } }
	$if macos { check_toolbar(&root) or { panic(err) } }
	check_cmd_k_chords() or { panic(err) }
	$if macos { check_zed_status_bar(&root) or { panic(err) } }
	check_markdown_headings(&root) or { panic(err) }
	check_markdown_inline(&root) or { panic(err) }
	check_python_highlights(&root) or { panic(err) }
	check_typescript_highlights(&root) or { panic(err) }
	check_jsx_highlights(&root) or { panic(err) }
	check_go_highlights(&root) or { panic(err) }
	check_yaml_highlights(&root) or { panic(err) }
	check_css_highlights(&root) or { panic(err) }
	check_diff_highlights(&root) or { panic(err) }
	check_shell_highlights(&root) or { panic(err) }
	check_c_highlights(&root) or { panic(err) }
	check_small_language_highlights(&root) or { panic(err) }
	check_rust_highlights(&root) or { panic(err) }
	check_rust_declarations(&root) or { panic(err) }
	check_rust_outline(&root) or { panic(err) }
	check_language_outlines(&root) or { panic(err) }
	check_indent_guides_and_runnables(&root) or { panic(err) }
	check_json_highlights(&root) or { panic(err) }
	check_json_guides_and_fold_toggles(&root) or { panic(err) }
	check_language_indent_width(&root) or { panic(err) }
	check_code_folding(&root) or { panic(err) }
	check_fold_levels(&root) or { panic(err) }
	check_rewrap(&root) or { panic(err) }
	check_switch_last_active_tab(&root) or { panic(err) }
	check_numbered_tabs(&root) or { panic(err) }
	check_save_all(&root) or { panic(err) }
	check_save_all_cancel(&root) or { panic(err) }
	check_save_all_conflict(&root) or { panic(err) }
	check_reopen_closed_tabs(&root) or { panic(err) }
	check_recently_closed_tab_picker(&root) or { panic(err) }
	check_recently_opened_files(&root) or { panic(err) }
	$if macos { check_project_icon_rendering() or { panic(err) } }
	check_open_relative_paths(&root) or { panic(err) }
	check_project_browser(&root)
	check_project_natural_order(&root) or { panic(err) }
	$if macos { check_project_preview_tabs(&root) or { panic(err) } }
	check_recursive_project_expansion(&root) or { panic(err) }
	$if macos { check_compact_project_folders(&root) or { panic(err) } }
	$if macos { check_project_folder_folding(&root) or { panic(err) } }
	$if macos { check_project_indent_guides(&root) or { panic(err) } }
	$if macos { check_project_sticky_rows(&root) or { panic(err) } }
	check_auto_reveal_project_file(&root) or { panic(err) }
	check_auto_reveal_git_ignored_file(&root) or { panic(err) }
	check_project_git_status(&root) or { panic(err) }
	check_project_resize(&root) or { panic(err) }
	check_project_horizontal_scroll(&root) or { panic(err) }
	check_project_path_tooltip(&root) or { panic(err) }
	$if macos { check_scrolled_compact_project_component(&root) or { panic(err) } }
	check_project_refresh(&root) or { panic(err) }
	check_reveal_active_project_file(&root) or { panic(err) }
	check_project_creation(&root) or { panic(err) }
	check_project_duplicate(&root) or { panic(err) }
	check_project_paste(&root) or { panic(err) }
	check_project_cut_paste(&root) or { panic(err) }
	check_project_duplicate_feedback(&root) or { panic(err) }
	check_relocated_project_duplicate(&root) or { panic(err) }
	check_project_rename(&root) or { panic(err) }
	check_project_move(&root) or { panic(err) }
	check_project_menu(&root) or { panic(err) }
	check_context_menu_scrolling(&root) or { panic(err) }
	check_copy_project_paths(&root) or { panic(err) }
	check_file_picker(&root)
	check_command_palette(&root) or { panic(err) }
	check_insert_uuid_commands() or { panic(err) }
	check_base64_commands() or { panic(err) }
	check_read_only_mode() or { panic(err) }
	check_font_size_reset() or { panic(err) }
	check_editor_indentation() or { panic(err) }
	check_indentation_backspace() or { panic(err) }
	check_line_indentation_commands() or { panic(err) }
	check_line_navigation(&root) or { panic(err) }
	check_status_line_navigation() or { panic(err) }
	check_open_selected_file(&root) or { panic(err) }
	check_local_file_urls(&root) or { panic(err) }
	check_open_file_at_caret(&root) or { panic(err) }
	check_open_file_line_range(&root) or { panic(err) }
	check_file_symbol_picker(&root) or { panic(err) }
	check_symbol_under_caret(&root) or { panic(err) }
	check_adjacent_file_symbols(&root) or { panic(err) }
	check_change_navigation() or { panic(err) }
	check_navigation_history(&root) or { panic(err) }
	check_navigation_reopens_files(&root) or { panic(err) }
	check_saved_navigation_location() or { panic(err) }
	check_clear_navigation_history(&root) or { panic(err) }
	check_bookmark_commands() or { panic(err) }
	check_bookmark_picker(&root) or { panic(err) }
	check_bookmark_labels() or { panic(err) }
	check_scroll_caret_commands() or { panic(err) }
	check_scroll_caret_at_wrap_boundary() or { panic(err) }
	check_document_scrollbar() or { panic(err) }
	check_vertical_wheel_on_short_document() or { panic(err) }
	check_wrapped_document_scrollbar() or { panic(err) }
	check_horizontal_scrollbar() or { panic(err) }
	check_horizontal_wheel() or { panic(err) }
	check_horizontal_scrollbar_returns_from_empty_space() or { panic(err) }
	check_paragraph_navigation() or { panic(err) }
	check_project_text_search(&root) or { panic(err) }
	check_project_search_options(&root) or { panic(err) }
	check_project_folder_search(&root) or { panic(err) }
	check_duplicate_selections() or { panic(err) }
	check_line_edit_keys() or { panic(err) }
	check_ensure_final_newline() or { panic(err) }
	check_remove_blank_lines() or { panic(err) }
	check_join_line_comments() or { panic(err) }
	check_delete_to_line_edges() or { panic(err) }
	check_transpose_characters() or { panic(err) }
	check_convert_case() or { panic(err) }
	check_identifier_case_commands() or { panic(err) }
	check_title_and_sentence_case_commands() or { panic(err) }
	check_case_toggle_commands() or { panic(err) }
	check_select_line() or { panic(err) }
	check_copy_preserves_viewport() or { panic(err) }
	check_multi_special_paste() or { panic(err) }
	check_multi_cursor_paste() or { panic(err) }
	check_paste_preserves_viewport() or { panic(err) }
	check_paste_focus_loss() or { panic(err) }
	check_cut_line_without_clipboard() or { panic(err) }
	check_line_comment_keys(&root) or { panic(err) }
	check_block_comment_palette(&root) or { panic(err) }
	check_word_edit_keys() or { panic(err) }
	check_subword_navigation() or { panic(err) }
	check_reload(&root) or { panic(err) }
	check_disk_monitor(&root) or { panic(err) }
	check_mouse_selection() or { panic(err) }
	check_document_context_menu() or { panic(err) }
	$if macos {
		check_occurrences_across_save_and_tabs(&root) or { panic(err) }
		check_line_commands_at_each_selection(&root) or { panic(err) }
	}
	check_keyboard_context_menu_at_wrap_boundary() or { panic(err) }
	check_text_drag() or { panic(err) }
	check_text_drag_copy() or { panic(err) }
	check_selection_drag_scroll() or { panic(err) }
	check_wrapped_text_drag_scroll() or { panic(err) }
	check_horizontal_selection_drag_scroll() or { panic(err) }
	check_horizontal_text_drag_scroll() or { panic(err) }
	check_bracket_keys() or { panic(err) }
	check_quote_wrapping() or { panic(err) }
	check_bracket_navigation() or { panic(err) }
	check_jump_to_enclosing_bracket(&root) or { panic(err) }
	check_select_delimiters(&root) or { panic(err) }
	check_remove_enclosing_brackets() or { panic(err) }
	check_remove_enclosing_delimiters() or { panic(err) }
	check_line_endings(&root) or { panic(err) }
	check_soft_wrap(&root) or { panic(err) }
	check_relative_line_numbers(&root) or { panic(err) }
	check_toggle_line_numbers(&root) or { panic(err) }
	check_search_options() or { panic(err) }
	check_case_insensitive_search() or { panic(err) }
	$if macos { check_search_bar() or { panic(err) } }
	$if macos { check_regex_search_bar() or { panic(err) } }
	check_use_selection_for_find() or { panic(err) }
	check_selection_occurrence() or { panic(err) }
	$if macos {
		if '--macos' in os.args { check_live_suite(&root) }
	}
}

// check_live_suite runs the checks that drive a real AppKit window.
fn check_live_suite(root &string) {
	$if macos {
		live_path := os.join_path(*root, 'appkit.v')
		check_live_open_panel(root) or { panic(err) }
		check_live_reveal_in_finder(root) or { panic(err) }
		check_live_copy_paths(root) or { panic(err) }
		check_live_creation_history(root) or { panic(err) }
		check_live_project_paste(root) or { panic(err) }
		check_live_project_cut_paste(root) or { panic(err) }
		check_live_project_trash(root) or { panic(err) }
		check_live_open_in_default_app(root) or { panic(err) }
		check_live_compact_project(root) or { panic(err) }
		check_live_project_folder_folding(root) or { panic(err) }
		check_live_project_horizontal_scroll(root) or { panic(err) }
		check_live_project_tooltip(root) or { panic(err) }
		check_live_project_sticky_rows(root) or { panic(err) }
		check_live_recursive_project_expansion(root) or { panic(err) }
		check_live_project_preview_tabs(root) or { panic(err) }
		check_live_project_search_keeps_preview(root) or { panic(err) }
		check_live_folder_search(root) or { panic(err) }
		check_live_save_panel(root) or { panic(err) }
		check_live_file_confirmations(root) or { panic(err) }
		check_live_macos(&live_path)
	}
}
