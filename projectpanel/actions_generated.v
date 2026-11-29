// SPDX-License-Identifier: GPL-3.0-or-later
// The actions! macro is expanded into typed V actions.
module projectpanel

pub enum Action {
	expand_selected_entry
	collapse_selected_entry
	collapse_selected_entry_and_children
	expand_selected_entry_and_children
	collapse_all_entries
	expand_all_entries
	new_directory
	new_file
	copy
	duplicate
	reveal_in_file_manager
	remove_from_project
	cut
	paste
	download_from_remote
	rename
	open
	open_permanent
	open_split_vertical
	open_split_horizontal
	toggle_hide_git_ignore
	toggle_hide_hidden
	new_search_in_directory
	unfold_directory
	fold_directory
	scroll_up
	scroll_down
	scroll_cursor_center
	scroll_cursor_top
	scroll_cursor_bottom
	select_parent
	select_next_git_entry
	select_prev_git_entry
	select_next_directory
	select_prev_directory
	compare_marked_files
	undo
	redo
	open_markdown_preview
	open_context_menu
	open_svg_preview
}

pub fn (action Action) rust_name() string {
	return match action {
		.expand_selected_entry { 'ExpandSelectedEntry' }
		.collapse_selected_entry { 'CollapseSelectedEntry' }
		.collapse_selected_entry_and_children { 'CollapseSelectedEntryAndChildren' }
		.expand_selected_entry_and_children { 'ExpandSelectedEntryAndChildren' }
		.collapse_all_entries { 'CollapseAllEntries' }
		.expand_all_entries { 'ExpandAllEntries' }
		.new_directory { 'NewDirectory' }
		.new_file { 'NewFile' }
		.copy { 'Copy' }
		.duplicate { 'Duplicate' }
		.reveal_in_file_manager { 'RevealInFileManager' }
		.remove_from_project { 'RemoveFromProject' }
		.cut { 'Cut' }
		.paste { 'Paste' }
		.download_from_remote { 'DownloadFromRemote' }
		.rename { 'Rename' }
		.open { 'Open' }
		.open_permanent { 'OpenPermanent' }
		.open_split_vertical { 'OpenSplitVertical' }
		.open_split_horizontal { 'OpenSplitHorizontal' }
		.toggle_hide_git_ignore { 'ToggleHideGitIgnore' }
		.toggle_hide_hidden { 'ToggleHideHidden' }
		.new_search_in_directory { 'NewSearchInDirectory' }
		.unfold_directory { 'UnfoldDirectory' }
		.fold_directory { 'FoldDirectory' }
		.scroll_up { 'ScrollUp' }
		.scroll_down { 'ScrollDown' }
		.scroll_cursor_center { 'ScrollCursorCenter' }
		.scroll_cursor_top { 'ScrollCursorTop' }
		.scroll_cursor_bottom { 'ScrollCursorBottom' }
		.select_parent { 'SelectParent' }
		.select_next_git_entry { 'SelectNextGitEntry' }
		.select_prev_git_entry { 'SelectPrevGitEntry' }
		.select_next_directory { 'SelectNextDirectory' }
		.select_prev_directory { 'SelectPrevDirectory' }
		.compare_marked_files { 'CompareMarkedFiles' }
		.undo { 'Undo' }
		.redo { 'Redo' }
		.open_markdown_preview { 'OpenMarkdownPreview' }
		.open_context_menu { 'OpenContextMenu' }
		.open_svg_preview { 'OpenSvgPreview' }
	}
}

pub fn (mut panel ProjectPanel) dispatch_registered_action(action Action, mut cx PanelContext) bool {
	return panel.dispatch_action(action.rust_name(), false, none, mut cx)
}
