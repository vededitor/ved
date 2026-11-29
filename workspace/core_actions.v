module workspace

// Unit action payloads from the workspace and project_symbols namespaces.
pub enum WorkspaceActionKind {
	/// Activates the next pane in the workspace.
	activate_next_pane
	/// Activates the previous pane in the workspace.
	activate_previous_pane
	/// Activates the last pane in the workspace.
	activate_last_pane
	/// Moves focus to the next major region of the window (editor, open
	/// panels, status bar), cycling and wrapping around. Intended as a
	/// discoverable, screen-reader-friendly way to navigate the window.
	focus_next_part
	/// Moves focus to the previous major region of the window. See
	/// [`FocusNextPart`].
	focus_previous_part
	/// Switches to the next window.
	activate_next_window
	/// Switches to the previous window.
	activate_previous_window
	/// Adds a folder to the current project.
	add_folder_to_project
	/// Clears all bookmarks in the project.
	clear_bookmarks
	/// Clears all notifications.
	clear_all_notifications
	/// Clears all navigation history, including forward/backward navigation, recently opened files, and recently closed tabs. **This action is irreversible**.
	clear_navigation_history
	/// Closes the active dock.
	close_active_dock
	/// Closes all docks.
	close_all_docks
	/// Toggles all docks.
	toggle_all_docks
	/// Closes the current window.
	close_window
	/// Closes the current project.
	close_project
	/// Opens the feedback dialog.
	feedback
	/// Follows the next collaborator in the session.
	follow_next_collaborator
	/// Moves the focused panel to the next position.
	move_focused_panel_to_next_position
	/// Creates a new file.
	new_file
	/// Creates a new file in a vertical split.
	new_file_split_vertical
	/// Creates a new file in a horizontal split.
	new_file_split_horizontal
	/// Opens a new search.
	new_search
	/// Opens a new window.
	new_window
	/// Opens multiple files.
	open_files
	/// Opens the current location in terminal.
	open_in_terminal
	/// Opens the component preview.
	open_component_preview
	/// Reopens the most recently dismissed picker in the current window.
	reopen_last_picker
	/// Resets the active dock to its default size.
	reset_active_dock_size
	/// Resets all open docks to their default sizes.
	reset_open_docks_size
	/// Resets all panes in the center group to equal sizes, preserving the split layout.
	reset_pane_sizes
	/// Reloads the application
	reload
	/// Formats and saves the current file, regardless of the format_on_save setting.
	format_and_save
	/// Saves the current file with a new name.
	save_as
	/// Saves without formatting.
	save_without_format
	/// Shuts down all debug adapters.
	shutdown_debug_adapters
	/// Suppresses the current notification.
	suppress_notification
	/// Toggles the bottom dock.
	toggle_bottom_dock
	/// Toggles centered layout mode.
	toggle_centered_layout
	/// Toggles edit prediction feature globally for all files.
	toggle_edit_prediction
	/// Toggles the left dock.
	toggle_left_dock
	/// Toggles the right dock.
	toggle_right_dock
	/// Toggles zoom on the active pane.
	toggle_zoom
	/// Toggles maximizing the active editor pane within the center area,
	/// hiding other split panes but leaving docks/panels unaffected.
	toggle_editor_zoom
	/// Toggles read-only mode for the active item (if supported by that item).
	toggle_read_only_file
	/// Zooms in on the active pane.
	zoom_in
	/// Zooms out of the active pane.
	zoom_out
	/// If any worktrees are in restricted mode, shows a modal with possible actions.
	/// If the modal is shown already, closes it without trusting any worktree.
	toggle_worktree_security
	/// Clears all trusted worktrees, placing them in restricted mode on next open.
	/// Requires restart to take effect on already opened projects.
	/// Also forgets which worktrees were chosen to stay in restricted mode.
	clear_trusted_worktrees
	/// Stops following a collaborator.
	unfollow
	/// Restores the banner.
	restore_banner
	/// Toggles expansion of the selected item.
	toggle_expand_item
	/// Toggles the project symbols search.
	toggle_project_symbols
	/// Activates the pane to the left.
	activate_pane_left
	/// Activates the pane to the right.
	activate_pane_right
	/// Activates the pane above.
	activate_pane_up
	/// Activates the pane below.
	activate_pane_down
	/// Swaps the current pane with the one to the left.
	swap_pane_left
	/// Swaps the current pane with the one to the right.
	swap_pane_right
	/// Swaps the current pane with the one above.
	swap_pane_up
	/// Swaps the current pane with the one below.
	swap_pane_down
	// Swaps the current pane with the first available adjacent pane (searching in order: below, above, right, left) and activates that pane.
	swap_pane_adjacent
	/// Move the current pane to be at the far left.
	move_pane_left
	/// Move the current pane to be at the far right.
	move_pane_right
	/// Move the current pane to be at the very top.
	move_pane_up
	/// Move the current pane to be at the very bottom.
	move_pane_down
}

pub struct FocusCenterPane {}
