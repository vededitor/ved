// SPDX-License-Identifier: GPL-3.0-or-later
module agentuiinit

pub enum SimpleAction {
	/// Toggles the menu to create new agent threads.
	toggle_new_thread_menu
	/// Toggles the options menu for agent settings and preferences.
	toggle_options_menu
	/// Toggles the profile or mode selector for switching between agent profiles.
	toggle_profile_selector
	/// Cycles through available session modes.
	cycle_mode_selector
	/// Expands the message editor to full size.
	expand_message_editor
	/// Archives the currently selected thread.
	archive_selected_thread
	/// Removes the currently selected thread.
	remove_selected_thread
	/// Renames the currently selected thread.
	rename_selected_thread
	/// Starts a chat conversation with follow-up enabled.
	chat_with_follow
	/// Cycles to the next inline assist suggestion.
	cycle_next_inline_assist
	/// Cycles to the previous inline assist suggestion.
	cycle_previous_inline_assist
	/// Opens the active thread as a markdown file.
	open_active_thread_as_markdown
	/// Opens the agent diff view to review changes.
	open_agent_diff
	/// Copies the current thread to the clipboard as JSON for debugging.
	copy_thread_to_clipboard
	/// Loads a thread from the clipboard JSON for debugging.
	load_thread_from_clipboard
	/// Reruns the rules-to-skills migration.
	rerun_rules_to_skills_migration
	/// Keeps the current suggestion or change.
	keep
	/// Rejects the current suggestion or change.
	reject
	/// Rejects all suggestions or changes.
	reject_all
	/// Undoes the most recent reject operation, restoring the rejected changes.
	undo_last_reject
	/// Keeps all suggestions or changes.
	keep_all
	/// Allow this operation only this time.
	allow_once
	/// Allow this operation and remember the choice.
	allow_always
	/// Reject this operation only this time.
	reject_once
	/// Follows the agent's suggestions.
	follow
	/// Resets the trial upsell notification.
	reset_trial_upsell
	/// Resets the trial end upsell notification.
	reset_trial_end_upsell
	/// Re-enables the fast mode warning for every provider and model.
	reset_fast_mode_warnings
	/// Opens the "Add Context" menu in the message editor.
	open_add_context_menu
	/// Interrupts the current generation and sends the message immediately.
	send_immediately
	/// Sends the next queued message immediately.
	send_next_queued_message
	/// Removes the first message from the queue (the next one to be sent).
	remove_first_queued_message
	/// Edits the first message in the queue (the next one to be sent).
	edit_first_queued_message
	/// Toggles steering for the first queued message: when on, it interrupts
	/// the agent at its next step instead of waiting for it to finish.
	toggle_steer_first_queued_message
	/// Clears all messages from the queue.
	clear_message_queue
	/// Opens the permission granularity dropdown for the current tool call.
	open_permission_dropdown
	/// Toggles thinking mode for models that support extended thinking.
	toggle_thinking_mode
	/// Cycles through available thinking effort levels for the current model.
	cycle_thinking_effort
	/// Toggles the thinking effort selector menu open or closed.
	toggle_thinking_effort_menu
	/// Toggles fast mode for models that support it.
	toggle_fast_mode
	/// Switches between Fast and Ultrafast when faster responses are enabled.
	cycle_response_speed
	/// Resets a thread-only thread to your default profile, model, and model options.
	reset_thread_to_defaults
	/// Saves a thread-only thread's profile, model, and model options as your defaults.
	save_thread_as_defaults
	/// Scroll the output by one page up.
	scroll_output_page_up
	/// Scroll the output by one page down.
	scroll_output_page_down
	/// Scroll the output up by three lines.
	scroll_output_line_up
	/// Scroll the output down by three lines.
	scroll_output_line_down
	/// Scroll the output to the top.
	scroll_output_to_top
	/// Scroll the output to the bottom.
	scroll_output_to_bottom
	/// Scroll the output to the previous user message.
	scroll_output_to_previous_message
	/// Scroll the output to the next user message.
	scroll_output_to_next_message
	/// Toggles in-thread search over the current agent thread's contents.
	toggle_search
	/// Import agent threads from other Zed release channels (e.g. Preview, Nightly).
	import_threads_from_other_channels
	/// Starts a new terminal thread.
	new_terminal_thread
	/// Shows metadata for the currently active thread.
	show_thread_metadata
	/// Shows metadata for all threads in the sidebar.
	show_all_sidebar_thread_metadata
}

pub fn (action SimpleAction) namespace() string {
	return match action {
		.show_thread_metadata { 'dev' }
		.show_all_sidebar_thread_metadata { 'dev' }
		else { 'agent' }
	}
}

pub fn (action SimpleAction) source_name() string {
	return match action {
		.toggle_new_thread_menu { 'ToggleNewThreadMenu' }
		.toggle_options_menu { 'ToggleOptionsMenu' }
		.toggle_profile_selector { 'ToggleProfileSelector' }
		.cycle_mode_selector { 'CycleModeSelector' }
		.expand_message_editor { 'ExpandMessageEditor' }
		.archive_selected_thread { 'ArchiveSelectedThread' }
		.remove_selected_thread { 'RemoveSelectedThread' }
		.rename_selected_thread { 'RenameSelectedThread' }
		.chat_with_follow { 'ChatWithFollow' }
		.cycle_next_inline_assist { 'CycleNextInlineAssist' }
		.cycle_previous_inline_assist { 'CyclePreviousInlineAssist' }
		.open_active_thread_as_markdown { 'OpenActiveThreadAsMarkdown' }
		.open_agent_diff { 'OpenAgentDiff' }
		.copy_thread_to_clipboard { 'CopyThreadToClipboard' }
		.load_thread_from_clipboard { 'LoadThreadFromClipboard' }
		.rerun_rules_to_skills_migration { 'RerunRulesToSkillsMigration' }
		.keep { 'Keep' }
		.reject { 'Reject' }
		.reject_all { 'RejectAll' }
		.undo_last_reject { 'UndoLastReject' }
		.keep_all { 'KeepAll' }
		.allow_once { 'AllowOnce' }
		.allow_always { 'AllowAlways' }
		.reject_once { 'RejectOnce' }
		.follow { 'Follow' }
		.reset_trial_upsell { 'ResetTrialUpsell' }
		.reset_trial_end_upsell { 'ResetTrialEndUpsell' }
		.reset_fast_mode_warnings { 'ResetFastModeWarnings' }
		.open_add_context_menu { 'OpenAddContextMenu' }
		.send_immediately { 'SendImmediately' }
		.send_next_queued_message { 'SendNextQueuedMessage' }
		.remove_first_queued_message { 'RemoveFirstQueuedMessage' }
		.edit_first_queued_message { 'EditFirstQueuedMessage' }
		.toggle_steer_first_queued_message { 'ToggleSteerFirstQueuedMessage' }
		.clear_message_queue { 'ClearMessageQueue' }
		.open_permission_dropdown { 'OpenPermissionDropdown' }
		.toggle_thinking_mode { 'ToggleThinkingMode' }
		.cycle_thinking_effort { 'CycleThinkingEffort' }
		.toggle_thinking_effort_menu { 'ToggleThinkingEffortMenu' }
		.toggle_fast_mode { 'ToggleFastMode' }
		.cycle_response_speed { 'CycleResponseSpeed' }
		.reset_thread_to_defaults { 'ResetThreadToDefaults' }
		.save_thread_as_defaults { 'SaveThreadAsDefaults' }
		.scroll_output_page_up { 'ScrollOutputPageUp' }
		.scroll_output_page_down { 'ScrollOutputPageDown' }
		.scroll_output_line_up { 'ScrollOutputLineUp' }
		.scroll_output_line_down { 'ScrollOutputLineDown' }
		.scroll_output_to_top { 'ScrollOutputToTop' }
		.scroll_output_to_bottom { 'ScrollOutputToBottom' }
		.scroll_output_to_previous_message { 'ScrollOutputToPreviousMessage' }
		.scroll_output_to_next_message { 'ScrollOutputToNextMessage' }
		.toggle_search { 'ToggleSearch' }
		.import_threads_from_other_channels { 'ImportThreadsFromOtherChannels' }
		.new_terminal_thread { 'NewTerminalThread' }
		.show_thread_metadata { 'ShowThreadMetadata' }
		.show_all_sidebar_thread_metadata { 'ShowAllSidebarThreadMetadata' }
	}
}
