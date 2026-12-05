// SPDX-License-Identifier: GPL-3.0-or-later
// Generated from pinned proto.rs by generate_catalog.py.
module protocore

pub enum MessageKind {
	unknown
	m_ack
	m_ack_buffer_operation
	m_ack_channel_message
	m_activate_toolchain
	m_active_toolchain
	m_active_toolchain_response
	m_resolve_toolchain
	m_resolve_toolchain_response
	m_add_notification
	m_add_project_collaborator
	m_add_worktree
	m_add_worktree_response
	m_allocate_worktree_id
	m_allocate_worktree_id_response
	m_apply_code_action
	m_apply_code_action_response
	m_apply_completion_additional_edits
	m_apply_completion_additional_edits_response
	m_blame_buffer
	m_blame_buffer_response
	m_buffer_reloaded
	m_buffer_saved
	m_call
	m_call_canceled
	m_cancel_call
	m_cancel_language_server_work
	m_channel_message_sent
	m_channel_message_update
	m_close_buffer
	m_commit
	m_run_git_hook
	m_copy_project_entry
	m_create_buffer_for_peer
	m_create_image_for_peer
	m_create_file_for_peer
	m_create_channel
	m_create_channel_response
	m_create_project_entry
	m_create_room
	m_create_room_response
	m_decline_call
	m_delete_channel
	m_delete_notification
	m_delete_project_entry
	m_trash_project_entry
	m_trash_project_entry_response
	m_restore_project_entry
	m_restore_project_entry_response
	m_download_file_by_path
	m_download_file_response
	m_end_stream
	m_error
	m_expand_project_entry
	m_expand_project_entry_response
	m_find_search_candidates
	m_flush_buffered_messages
	m_expand_all_for_project_entry
	m_expand_all_for_project_entry_response
	m_follow
	m_follow_response
	m_apply_code_action_kind
	m_apply_code_action_kind_response
	m_format_buffers
	m_format_buffers_response
	m_fuzzy_search_users
	m_get_channel_members
	m_get_channel_members_response
	m_get_channel_messages
	m_get_channel_messages_by_id
	m_get_channel_messages_response
	m_get_code_actions
	m_get_code_actions_response
	m_get_completions
	m_get_completions_response
	m_get_declaration
	m_get_declaration_response
	m_get_definition
	m_get_definition_response
	m_get_edit_prediction_definition
	m_get_edit_prediction_definition_response
	m_get_edit_prediction_type_definition
	m_get_edit_prediction_type_definition_response
	m_get_document_highlights
	m_get_document_highlights_response
	m_get_document_symbols
	m_get_document_symbols_response
	m_get_hover
	m_get_hover_response
	m_get_notifications
	m_get_notifications_response
	m_get_crash_files
	m_get_crash_files_response
	m_get_file_permalink
	m_get_file_permalink_response
	m_get_path_metadata
	m_get_path_metadata_response
	m_get_permalink_to_line
	m_get_processes
	m_get_processes_response
	m_get_permalink_to_line_response
	m_get_project_symbols
	m_get_project_symbols_response
	m_get_references
	m_get_references_response
	m_get_signature_help
	m_get_signature_help_response
	m_get_terminal_shell
	m_get_terminal_shell_response
	m_get_global_skills
	m_get_global_skills_response
	m_global_skills_changed
	m_create_global_skill
	m_create_global_skill_response
	m_trash_global_skill
	m_resolve_global_skill_path
	m_resolve_global_skill_path_response
	m_apply_global_skill_file_operation
	m_get_type_definition
	m_get_type_definition_response
	m_get_implementation
	m_get_implementation_response
	m_get_incoming_calls
	m_get_incoming_calls_response
	m_get_outgoing_calls
	m_get_outgoing_calls_response
	m_open_unstaged_diff
	m_open_unstaged_diff_response
	m_open_uncommitted_diff
	m_open_uncommitted_diff_response
	m_get_users
	m_git_get_branches
	m_git_branches_response
	m_hello
	m_hide_toast
	m_incoming_call
	m_inlay_hints
	m_inlay_hints_response
	m_semantic_tokens
	m_semantic_tokens_response
	m_install_extension
	m_invite_channel_member
	m_join_channel
	m_join_channel_buffer
	m_join_channel_buffer_response
	m_join_channel_chat
	m_join_channel_chat_response
	m_join_project
	m_join_project_response
	m_join_room
	m_join_room_response
	m_language_server_log
	m_language_server_prompt_request
	m_language_server_prompt_response
	m_language_server_show_document_request
	m_leave_channel_buffer
	m_leave_channel_chat
	m_leave_project
	m_leave_room
	m_linked_editing_range
	m_linked_editing_range_response
	m_list_remote_directory
	m_list_remote_directory_response
	m_list_toolchains
	m_list_toolchains_response
	m_load_commit_diff
	m_load_commit_diff_response
	m_lsp_ext_expand_macro
	m_lsp_ext_expand_macro_response
	m_lsp_ext_expand_abbreviation
	m_lsp_ext_expand_abbreviation_response
	m_lsp_ext_open_docs
	m_lsp_ext_open_docs_response
	m_lsp_ext_runnables
	m_lsp_ext_runnables_response
	m_lsp_ext_switch_source_header
	m_lsp_ext_switch_source_header_response
	m_lsp_ext_go_to_parent_module
	m_lsp_ext_go_to_parent_module_response
	m_execute_lsp_command
	m_execute_lsp_command_response
	m_lsp_ext_cancel_flycheck
	m_lsp_ext_run_flycheck
	m_lsp_ext_clear_flycheck
	m_mark_notification_read
	m_move_channel
	m_reorder_channel
	m_lsp_query
	m_lsp_query_response
	m_on_type_formatting
	m_on_type_formatting_response
	m_open_buffer_by_id
	m_open_buffer_by_path
	m_open_image_by_path
	m_open_buffer_for_symbol
	m_open_buffer_for_symbol_response
	m_open_buffer_response
	m_open_image_response
	m_open_commit_message_buffer
	m_open_new_buffer
	m_open_server_settings
	m_perform_rename
	m_perform_rename_response
	m_ping
	m_prepare_call_hierarchy
	m_prepare_call_hierarchy_response
	m_prepare_rename
	m_prepare_rename_response
	m_project_entry_response
	m_refresh_inlay_hints
	m_refresh_semantic_tokens
	m_refresh_document_colors
	m_refresh_document_links
	m_refresh_document_highlights
	m_refresh_folding_ranges
	m_refresh_document_symbols
	m_register_buffer_with_language_servers
	m_rejoin_channel_buffers
	m_rejoin_channel_buffers_response
	m_rejoin_remote_projects
	m_rejoin_remote_projects_response
	m_rejoin_room
	m_rejoin_room_response
	m_reload_buffers
	m_reload_buffers_response
	m_remove_channel_member
	m_remove_channel_message
	m_remove_contact
	m_remove_project_collaborator
	m_remove_worktree
	m_rename_channel
	m_rename_channel_response
	m_rename_project_entry
	m_request_contact
	m_resolve_completion_documentation
	m_resolve_completion_documentation_response
	m_resolve_inlay_hint
	m_resolve_inlay_hint_response
	m_get_document_color
	m_get_document_color_response
	m_get_color_presentation
	m_get_color_presentation_response
	m_get_document_links
	m_get_document_links_response
	m_resolve_document_link
	m_resolve_document_link_response
	m_get_folding_ranges
	m_get_folding_ranges_response
	m_refresh_code_lens
	m_get_code_lens
	m_get_code_lens_response
	m_resolve_code_action
	m_resolve_code_action_response
	m_respond_to_channel_invite
	m_respond_to_contact_request
	m_restart_language_servers
	m_stop_language_servers
	m_room_updated
	m_save_buffer
	m_send_channel_message
	m_send_channel_message_response
	m_set_channel_member_role
	m_set_channel_visibility
	m_set_room_participant_role
	m_share_project
	m_share_project_response
	m_show_contacts
	m_shutdown_remote_server
	m_stage
	m_start_language_server
	m_subscribe_to_channels
	m_sync_extensions
	m_sync_extensions_response
	m_breakpoints_for_file
	m_toggle_breakpoint
	m_synchronize_buffers
	m_synchronize_buffers_response
	m_task_context
	m_task_context_for_location
	m_telemetry_event
	m_test
	m_toast
	m_unfollow
	m_unshare_project
	m_unstage
	m_stash
	m_stash_pop
	m_stash_apply
	m_stash_drop
	m_update_buffer
	m_update_buffer_file
	m_update_channel_buffer
	m_update_channel_buffer_collaborators
	m_update_channel_message
	m_update_channels
	m_update_contacts
	m_update_diagnostic_summary
	m_update_diff_bases
	m_update_followers
	m_update_git_branch
	m_update_language_server
	m_update_notification
	m_update_participant_location
	m_update_project
	m_update_project_collaborator
	m_update_user_channels
	m_update_worktree
	m_update_worktree_settings
	m_update_user_settings
	m_update_repository
	m_remove_repository
	m_users_response
	m_git_reset
	m_git_delete_branch
	m_git_checkout_files
	m_git_add_path_to_gitignore
	m_git_add_path_to_git_info_exclude
	m_git_show
	m_git_commit_details
	m_git_create_archive_checkpoint
	m_git_create_archive_checkpoint_response
	m_git_restore_archive_checkpoint
	m_set_index_text
	m_push
	m_fetch
	m_get_remotes
	m_get_remotes_response
	m_pull
	m_remote_message_response
	m_ask_pass_request
	m_ask_pass_response
	m_git_create_remote
	m_git_remove_remote
	m_git_create_branch
	m_git_change_branch
	m_git_rename_branch
	m_trust_worktrees
	m_restrict_worktrees
	m_check_for_pushed_commits
	m_check_for_pushed_commits_response
	m_git_diff
	m_git_diff_response
	m_git_init
	m_get_debug_adapter_binary
	m_debug_adapter_binary
	m_run_debug_locators
	m_debug_request
	m_log_to_debug_console
	m_get_document_diagnostics
	m_get_document_diagnostics_response
	m_pull_workspace_diagnostics
	m_get_default_branch
	m_get_default_branch_response
	m_get_tree_diff
	m_get_tree_diff_response
	m_get_blob_content
	m_get_blob_content_response
	m_blame_buffer_at_revision
	m_blame_buffer_at_revision_response
	m_load_commit_template
	m_load_commit_template_response
	m_git_clone
	m_git_clone_response
	m_toggle_lsp_logs
	m_get_directory_environment
	m_directory_environment
	m_get_agent_server_command
	m_agent_server_command
	m_get_context_server_command
	m_context_server_command
	m_external_agents_updated
	m_external_extension_agents_updated
	m_external_agent_loading_status_updated
	m_new_external_agent_version_available
	m_remote_started
	m_git_get_worktrees
	m_git_get_head_sha
	m_git_get_head_sha_response
	m_git_edit_ref
	m_git_repair_worktrees
	m_get_commit_data
	m_get_commit_data_response
	m_get_initial_graph_data
	m_get_initial_graph_data_response
	m_search_commits
	m_search_commits_response
	m_git_worktrees_response
	m_git_create_worktree
	m_git_remove_worktree
	m_git_rename_worktree
	m_git_worktree_created_at
	m_git_worktree_created_at_response
	m_find_search_candidates_chunk
	m_find_search_candidates_cancelled
	m_spawn_kernel
	m_spawn_kernel_response
	m_kill_kernel
	m_get_remote_profiling_data
	m_get_remote_profiling_data_response
}

pub fn message_catalog() []MessageDescriptor {
	return [
		MessageDescriptor{ kind: .m_ack, name: 'Ack', priority: .foreground },
		MessageDescriptor{ kind: .m_ack_buffer_operation, name: 'AckBufferOperation', priority: .background },
		MessageDescriptor{ kind: .m_ack_channel_message, name: 'AckChannelMessage', priority: .background },
		MessageDescriptor{ kind: .m_activate_toolchain, name: 'ActivateToolchain', priority: .foreground, response: MessageKind.m_ack, entity: .project },
		MessageDescriptor{ kind: .m_active_toolchain, name: 'ActiveToolchain', priority: .foreground, response: MessageKind.m_active_toolchain_response, entity: .project },
		MessageDescriptor{ kind: .m_active_toolchain_response, name: 'ActiveToolchainResponse', priority: .foreground },
		MessageDescriptor{ kind: .m_resolve_toolchain, name: 'ResolveToolchain', priority: .background, response: MessageKind.m_resolve_toolchain_response, entity: .project },
		MessageDescriptor{ kind: .m_resolve_toolchain_response, name: 'ResolveToolchainResponse', priority: .background },
		MessageDescriptor{ kind: .m_add_notification, name: 'AddNotification', priority: .foreground },
		MessageDescriptor{ kind: .m_add_project_collaborator, name: 'AddProjectCollaborator', priority: .foreground, entity: .project },
		MessageDescriptor{ kind: .m_add_worktree, name: 'AddWorktree', priority: .foreground, response: MessageKind.m_add_worktree_response, entity: .project },
		MessageDescriptor{ kind: .m_add_worktree_response, name: 'AddWorktreeResponse', priority: .foreground },
		MessageDescriptor{ kind: .m_allocate_worktree_id, name: 'AllocateWorktreeId', priority: .foreground, response: MessageKind.m_allocate_worktree_id_response, entity: .project },
		MessageDescriptor{ kind: .m_allocate_worktree_id_response, name: 'AllocateWorktreeIdResponse', priority: .foreground },
		MessageDescriptor{ kind: .m_apply_code_action, name: 'ApplyCodeAction', priority: .background, response: MessageKind.m_apply_code_action_response, entity: .project },
		MessageDescriptor{ kind: .m_apply_code_action_response, name: 'ApplyCodeActionResponse', priority: .background },
		MessageDescriptor{ kind: .m_apply_completion_additional_edits, name: 'ApplyCompletionAdditionalEdits', priority: .background, response: MessageKind.m_apply_completion_additional_edits_response, entity: .project },
		MessageDescriptor{ kind: .m_apply_completion_additional_edits_response, name: 'ApplyCompletionAdditionalEditsResponse', priority: .background },
		MessageDescriptor{ kind: .m_blame_buffer, name: 'BlameBuffer', priority: .foreground, response: MessageKind.m_blame_buffer_response, entity: .project },
		MessageDescriptor{ kind: .m_blame_buffer_response, name: 'BlameBufferResponse', priority: .foreground },
		MessageDescriptor{ kind: .m_buffer_reloaded, name: 'BufferReloaded', priority: .foreground, entity: .project },
		MessageDescriptor{ kind: .m_buffer_saved, name: 'BufferSaved', priority: .foreground, entity: .project },
		MessageDescriptor{ kind: .m_call, name: 'Call', priority: .foreground, response: MessageKind.m_ack },
		MessageDescriptor{ kind: .m_call_canceled, name: 'CallCanceled', priority: .foreground },
		MessageDescriptor{ kind: .m_cancel_call, name: 'CancelCall', priority: .foreground, response: MessageKind.m_ack },
		MessageDescriptor{ kind: .m_cancel_language_server_work, name: 'CancelLanguageServerWork', priority: .foreground, response: MessageKind.m_ack, entity: .project },
		MessageDescriptor{ kind: .m_channel_message_sent, name: 'ChannelMessageSent', priority: .foreground, entity: .channel },
		MessageDescriptor{ kind: .m_channel_message_update, name: 'ChannelMessageUpdate', priority: .foreground, entity: .channel },
		MessageDescriptor{ kind: .m_close_buffer, name: 'CloseBuffer', priority: .foreground, entity: .project },
		MessageDescriptor{ kind: .m_commit, name: 'Commit', priority: .background, response: MessageKind.m_ack, entity: .project },
		MessageDescriptor{ kind: .m_run_git_hook, name: 'RunGitHook', priority: .background, response: MessageKind.m_ack, entity: .project },
		MessageDescriptor{ kind: .m_copy_project_entry, name: 'CopyProjectEntry', priority: .foreground, response: MessageKind.m_project_entry_response, entity: .project },
		MessageDescriptor{ kind: .m_create_buffer_for_peer, name: 'CreateBufferForPeer', priority: .foreground, entity: .project },
		MessageDescriptor{ kind: .m_create_image_for_peer, name: 'CreateImageForPeer', priority: .foreground, entity: .project },
		MessageDescriptor{ kind: .m_create_file_for_peer, name: 'CreateFileForPeer', priority: .foreground, entity: .project },
		MessageDescriptor{ kind: .m_create_channel, name: 'CreateChannel', priority: .foreground, response: MessageKind.m_create_channel_response },
		MessageDescriptor{ kind: .m_create_channel_response, name: 'CreateChannelResponse', priority: .foreground },
		MessageDescriptor{ kind: .m_create_project_entry, name: 'CreateProjectEntry', priority: .foreground, response: MessageKind.m_project_entry_response, entity: .project },
		MessageDescriptor{ kind: .m_create_room, name: 'CreateRoom', priority: .foreground, response: MessageKind.m_create_room_response },
		MessageDescriptor{ kind: .m_create_room_response, name: 'CreateRoomResponse', priority: .foreground },
		MessageDescriptor{ kind: .m_decline_call, name: 'DeclineCall', priority: .foreground, response: MessageKind.m_ack },
		MessageDescriptor{ kind: .m_delete_channel, name: 'DeleteChannel', priority: .foreground, response: MessageKind.m_ack },
		MessageDescriptor{ kind: .m_delete_notification, name: 'DeleteNotification', priority: .foreground },
		MessageDescriptor{ kind: .m_delete_project_entry, name: 'DeleteProjectEntry', priority: .foreground, response: MessageKind.m_project_entry_response, entity: .project },
		MessageDescriptor{ kind: .m_trash_project_entry, name: 'TrashProjectEntry', priority: .foreground, response: MessageKind.m_trash_project_entry_response, entity: .project },
		MessageDescriptor{ kind: .m_trash_project_entry_response, name: 'TrashProjectEntryResponse', priority: .foreground },
		MessageDescriptor{ kind: .m_restore_project_entry, name: 'RestoreProjectEntry', priority: .foreground, response: MessageKind.m_restore_project_entry_response, entity: .project },
		MessageDescriptor{ kind: .m_restore_project_entry_response, name: 'RestoreProjectEntryResponse', priority: .foreground },
		MessageDescriptor{ kind: .m_download_file_by_path, name: 'DownloadFileByPath', priority: .background, response: MessageKind.m_download_file_response, entity: .project },
		MessageDescriptor{ kind: .m_download_file_response, name: 'DownloadFileResponse', priority: .background },
		MessageDescriptor{ kind: .m_end_stream, name: 'EndStream', priority: .foreground },
		MessageDescriptor{ kind: .m_error, name: 'Error', priority: .foreground },
		MessageDescriptor{ kind: .m_expand_project_entry, name: 'ExpandProjectEntry', priority: .foreground, response: MessageKind.m_expand_project_entry_response, entity: .project },
		MessageDescriptor{ kind: .m_expand_project_entry_response, name: 'ExpandProjectEntryResponse', priority: .foreground },
		MessageDescriptor{ kind: .m_find_search_candidates, name: 'FindSearchCandidates', priority: .background, response: MessageKind.m_ack, entity: .project },
		MessageDescriptor{ kind: .m_flush_buffered_messages, name: 'FlushBufferedMessages', priority: .foreground, response: MessageKind.m_ack },
		MessageDescriptor{ kind: .m_expand_all_for_project_entry, name: 'ExpandAllForProjectEntry', priority: .foreground, response: MessageKind.m_expand_all_for_project_entry_response, entity: .project },
		MessageDescriptor{ kind: .m_expand_all_for_project_entry_response, name: 'ExpandAllForProjectEntryResponse', priority: .foreground },
		MessageDescriptor{ kind: .m_follow, name: 'Follow', priority: .foreground, response: MessageKind.m_follow_response },
		MessageDescriptor{ kind: .m_follow_response, name: 'FollowResponse', priority: .foreground },
		MessageDescriptor{ kind: .m_apply_code_action_kind, name: 'ApplyCodeActionKind', priority: .foreground, response: MessageKind.m_apply_code_action_kind_response, entity: .project },
		MessageDescriptor{ kind: .m_apply_code_action_kind_response, name: 'ApplyCodeActionKindResponse', priority: .foreground },
		MessageDescriptor{ kind: .m_format_buffers, name: 'FormatBuffers', priority: .foreground, response: MessageKind.m_format_buffers_response, entity: .project },
		MessageDescriptor{ kind: .m_format_buffers_response, name: 'FormatBuffersResponse', priority: .foreground },
		MessageDescriptor{ kind: .m_fuzzy_search_users, name: 'FuzzySearchUsers', priority: .foreground, response: MessageKind.m_users_response },
		MessageDescriptor{ kind: .m_get_channel_members, name: 'GetChannelMembers', priority: .foreground, response: MessageKind.m_get_channel_members_response },
		MessageDescriptor{ kind: .m_get_channel_members_response, name: 'GetChannelMembersResponse', priority: .foreground },
		MessageDescriptor{ kind: .m_get_channel_messages, name: 'GetChannelMessages', priority: .background, response: MessageKind.m_get_channel_messages_response },
		MessageDescriptor{ kind: .m_get_channel_messages_by_id, name: 'GetChannelMessagesById', priority: .background, response: MessageKind.m_get_channel_messages_response },
		MessageDescriptor{ kind: .m_get_channel_messages_response, name: 'GetChannelMessagesResponse', priority: .background },
		MessageDescriptor{ kind: .m_get_code_actions, name: 'GetCodeActions', priority: .background, response: MessageKind.m_get_code_actions_response, entity: .project, lsp_request: true, lsp_response: MessageKind.m_get_code_actions_response, stop_previous_requests: true, requires_write: true },
		MessageDescriptor{ kind: .m_get_code_actions_response, name: 'GetCodeActionsResponse', priority: .background },
		MessageDescriptor{ kind: .m_get_completions, name: 'GetCompletions', priority: .background, response: MessageKind.m_get_completions_response, entity: .project },
		MessageDescriptor{ kind: .m_get_completions_response, name: 'GetCompletionsResponse', priority: .background },
		MessageDescriptor{ kind: .m_get_declaration, name: 'GetDeclaration', priority: .background, response: MessageKind.m_get_declaration_response, entity: .project, lsp_request: true, lsp_response: MessageKind.m_get_declaration_response, stop_previous_requests: true, requires_write: false },
		MessageDescriptor{ kind: .m_get_declaration_response, name: 'GetDeclarationResponse', priority: .background },
		MessageDescriptor{ kind: .m_get_definition, name: 'GetDefinition', priority: .background, response: MessageKind.m_get_definition_response, entity: .project, lsp_request: true, lsp_response: MessageKind.m_get_definition_response, stop_previous_requests: true, requires_write: false },
		MessageDescriptor{ kind: .m_get_definition_response, name: 'GetDefinitionResponse', priority: .background },
		MessageDescriptor{ kind: .m_get_edit_prediction_definition, name: 'GetEditPredictionDefinition', priority: .background, response: MessageKind.m_get_edit_prediction_definition_response, entity: .project, lsp_request: true, lsp_response: MessageKind.m_get_edit_prediction_definition_response, stop_previous_requests: true, requires_write: false },
		MessageDescriptor{ kind: .m_get_edit_prediction_definition_response, name: 'GetEditPredictionDefinitionResponse', priority: .background },
		MessageDescriptor{ kind: .m_get_edit_prediction_type_definition, name: 'GetEditPredictionTypeDefinition', priority: .background, response: MessageKind.m_get_edit_prediction_type_definition_response, entity: .project, lsp_request: true, lsp_response: MessageKind.m_get_edit_prediction_type_definition_response, stop_previous_requests: true, requires_write: false },
		MessageDescriptor{ kind: .m_get_edit_prediction_type_definition_response, name: 'GetEditPredictionTypeDefinitionResponse', priority: .background },
		MessageDescriptor{ kind: .m_get_document_highlights, name: 'GetDocumentHighlights', priority: .background, response: MessageKind.m_get_document_highlights_response, entity: .project },
		MessageDescriptor{ kind: .m_get_document_highlights_response, name: 'GetDocumentHighlightsResponse', priority: .background },
		MessageDescriptor{ kind: .m_get_document_symbols, name: 'GetDocumentSymbols', priority: .background, response: MessageKind.m_get_document_symbols_response, entity: .project, lsp_request: true, lsp_response: MessageKind.m_get_document_symbols_response, stop_previous_requests: true, requires_write: false },
		MessageDescriptor{ kind: .m_get_document_symbols_response, name: 'GetDocumentSymbolsResponse', priority: .background },
		MessageDescriptor{ kind: .m_get_hover, name: 'GetHover', priority: .background, response: MessageKind.m_get_hover_response, entity: .project, lsp_request: true, lsp_response: MessageKind.m_get_hover_response, stop_previous_requests: true, requires_write: false },
		MessageDescriptor{ kind: .m_get_hover_response, name: 'GetHoverResponse', priority: .background },
		MessageDescriptor{ kind: .m_get_notifications, name: 'GetNotifications', priority: .foreground, response: MessageKind.m_get_notifications_response },
		MessageDescriptor{ kind: .m_get_notifications_response, name: 'GetNotificationsResponse', priority: .foreground },
		MessageDescriptor{ kind: .m_get_crash_files, name: 'GetCrashFiles', priority: .background, response: MessageKind.m_get_crash_files_response },
		MessageDescriptor{ kind: .m_get_crash_files_response, name: 'GetCrashFilesResponse', priority: .background },
		MessageDescriptor{ kind: .m_get_file_permalink, name: 'GetFilePermalink', priority: .foreground, response: MessageKind.m_get_file_permalink_response, entity: .project },
		MessageDescriptor{ kind: .m_get_file_permalink_response, name: 'GetFilePermalinkResponse', priority: .foreground },
		MessageDescriptor{ kind: .m_get_path_metadata, name: 'GetPathMetadata', priority: .background, response: MessageKind.m_get_path_metadata_response, entity: .project },
		MessageDescriptor{ kind: .m_get_path_metadata_response, name: 'GetPathMetadataResponse', priority: .background },
		MessageDescriptor{ kind: .m_get_permalink_to_line, name: 'GetPermalinkToLine', priority: .foreground, response: MessageKind.m_get_permalink_to_line_response, entity: .project },
		MessageDescriptor{ kind: .m_get_processes, name: 'GetProcesses', priority: .background, response: MessageKind.m_get_processes_response, entity: .project },
		MessageDescriptor{ kind: .m_get_processes_response, name: 'GetProcessesResponse', priority: .background },
		MessageDescriptor{ kind: .m_get_permalink_to_line_response, name: 'GetPermalinkToLineResponse', priority: .foreground },
		MessageDescriptor{ kind: .m_get_project_symbols, name: 'GetProjectSymbols', priority: .background, response: MessageKind.m_get_project_symbols_response, entity: .project },
		MessageDescriptor{ kind: .m_get_project_symbols_response, name: 'GetProjectSymbolsResponse', priority: .background },
		MessageDescriptor{ kind: .m_get_references, name: 'GetReferences', priority: .background, response: MessageKind.m_get_references_response, entity: .project, lsp_request: true, lsp_response: MessageKind.m_get_references_response, stop_previous_requests: true, requires_write: false },
		MessageDescriptor{ kind: .m_get_references_response, name: 'GetReferencesResponse', priority: .background },
		MessageDescriptor{ kind: .m_get_signature_help, name: 'GetSignatureHelp', priority: .background, response: MessageKind.m_get_signature_help_response, entity: .project, lsp_request: true, lsp_response: MessageKind.m_get_signature_help_response, stop_previous_requests: true, requires_write: false },
		MessageDescriptor{ kind: .m_get_signature_help_response, name: 'GetSignatureHelpResponse', priority: .background },
		MessageDescriptor{ kind: .m_get_terminal_shell, name: 'GetTerminalShell', priority: .background, response: MessageKind.m_get_terminal_shell_response, entity: .project },
		MessageDescriptor{ kind: .m_get_terminal_shell_response, name: 'GetTerminalShellResponse', priority: .background },
		MessageDescriptor{ kind: .m_get_global_skills, name: 'GetGlobalSkills', priority: .background, response: MessageKind.m_get_global_skills_response, entity: .project },
		MessageDescriptor{ kind: .m_get_global_skills_response, name: 'GetGlobalSkillsResponse', priority: .background },
		MessageDescriptor{ kind: .m_global_skills_changed, name: 'GlobalSkillsChanged', priority: .background, entity: .project },
		MessageDescriptor{ kind: .m_create_global_skill, name: 'CreateGlobalSkill', priority: .background, response: MessageKind.m_create_global_skill_response, entity: .project },
		MessageDescriptor{ kind: .m_create_global_skill_response, name: 'CreateGlobalSkillResponse', priority: .background },
		MessageDescriptor{ kind: .m_trash_global_skill, name: 'TrashGlobalSkill', priority: .background, response: MessageKind.m_ack, entity: .project },
		MessageDescriptor{ kind: .m_resolve_global_skill_path, name: 'ResolveGlobalSkillPath', priority: .background, response: MessageKind.m_resolve_global_skill_path_response, entity: .project },
		MessageDescriptor{ kind: .m_resolve_global_skill_path_response, name: 'ResolveGlobalSkillPathResponse', priority: .background },
		MessageDescriptor{ kind: .m_apply_global_skill_file_operation, name: 'ApplyGlobalSkillFileOperation', priority: .background, response: MessageKind.m_ack, entity: .project },
		MessageDescriptor{ kind: .m_get_type_definition, name: 'GetTypeDefinition', priority: .background, response: MessageKind.m_get_type_definition_response, entity: .project, lsp_request: true, lsp_response: MessageKind.m_get_type_definition_response, stop_previous_requests: true, requires_write: false },
		MessageDescriptor{ kind: .m_get_type_definition_response, name: 'GetTypeDefinitionResponse', priority: .background },
		MessageDescriptor{ kind: .m_get_implementation, name: 'GetImplementation', priority: .background, response: MessageKind.m_get_implementation_response, entity: .project, lsp_request: true, lsp_response: MessageKind.m_get_implementation_response, stop_previous_requests: true, requires_write: false },
		MessageDescriptor{ kind: .m_get_implementation_response, name: 'GetImplementationResponse', priority: .background },
		MessageDescriptor{ kind: .m_get_incoming_calls, name: 'GetIncomingCalls', priority: .background, response: MessageKind.m_get_incoming_calls_response, lsp_request: true, lsp_response: MessageKind.m_get_incoming_calls_response, stop_previous_requests: true, requires_write: false },
		MessageDescriptor{ kind: .m_get_incoming_calls_response, name: 'GetIncomingCallsResponse', priority: .background },
		MessageDescriptor{ kind: .m_get_outgoing_calls, name: 'GetOutgoingCalls', priority: .background, response: MessageKind.m_get_outgoing_calls_response, lsp_request: true, lsp_response: MessageKind.m_get_outgoing_calls_response, stop_previous_requests: true, requires_write: false },
		MessageDescriptor{ kind: .m_get_outgoing_calls_response, name: 'GetOutgoingCallsResponse', priority: .background },
		MessageDescriptor{ kind: .m_open_unstaged_diff, name: 'OpenUnstagedDiff', priority: .foreground, response: MessageKind.m_open_unstaged_diff_response, entity: .project },
		MessageDescriptor{ kind: .m_open_unstaged_diff_response, name: 'OpenUnstagedDiffResponse', priority: .foreground },
		MessageDescriptor{ kind: .m_open_uncommitted_diff, name: 'OpenUncommittedDiff', priority: .foreground, response: MessageKind.m_open_uncommitted_diff_response, entity: .project },
		MessageDescriptor{ kind: .m_open_uncommitted_diff_response, name: 'OpenUncommittedDiffResponse', priority: .foreground },
		MessageDescriptor{ kind: .m_get_users, name: 'GetUsers', priority: .foreground, response: MessageKind.m_users_response },
		MessageDescriptor{ kind: .m_git_get_branches, name: 'GitGetBranches', priority: .background, response: MessageKind.m_git_branches_response, entity: .project },
		MessageDescriptor{ kind: .m_git_branches_response, name: 'GitBranchesResponse', priority: .background },
		MessageDescriptor{ kind: .m_hello, name: 'Hello', priority: .foreground },
		MessageDescriptor{ kind: .m_hide_toast, name: 'HideToast', priority: .background, entity: .project },
		MessageDescriptor{ kind: .m_incoming_call, name: 'IncomingCall', priority: .foreground, response: MessageKind.m_ack },
		MessageDescriptor{ kind: .m_inlay_hints, name: 'InlayHints', priority: .background, response: MessageKind.m_inlay_hints_response, entity: .project, lsp_request: true, lsp_response: MessageKind.m_inlay_hints_response, stop_previous_requests: false, requires_write: false },
		MessageDescriptor{ kind: .m_inlay_hints_response, name: 'InlayHintsResponse', priority: .background },
		MessageDescriptor{ kind: .m_semantic_tokens, name: 'SemanticTokens', priority: .background, response: MessageKind.m_semantic_tokens_response, entity: .project, lsp_request: true, lsp_response: MessageKind.m_semantic_tokens_response, stop_previous_requests: true, requires_write: false },
		MessageDescriptor{ kind: .m_semantic_tokens_response, name: 'SemanticTokensResponse', priority: .background },
		MessageDescriptor{ kind: .m_install_extension, name: 'InstallExtension', priority: .background, response: MessageKind.m_ack },
		MessageDescriptor{ kind: .m_invite_channel_member, name: 'InviteChannelMember', priority: .foreground, response: MessageKind.m_ack },
		MessageDescriptor{ kind: .m_join_channel, name: 'JoinChannel', priority: .foreground, response: MessageKind.m_join_room_response },
		MessageDescriptor{ kind: .m_join_channel_buffer, name: 'JoinChannelBuffer', priority: .foreground, response: MessageKind.m_join_channel_buffer_response },
		MessageDescriptor{ kind: .m_join_channel_buffer_response, name: 'JoinChannelBufferResponse', priority: .foreground },
		MessageDescriptor{ kind: .m_join_channel_chat, name: 'JoinChannelChat', priority: .foreground, response: MessageKind.m_join_channel_chat_response },
		MessageDescriptor{ kind: .m_join_channel_chat_response, name: 'JoinChannelChatResponse', priority: .foreground },
		MessageDescriptor{ kind: .m_join_project, name: 'JoinProject', priority: .foreground, response: MessageKind.m_join_project_response, entity: .project },
		MessageDescriptor{ kind: .m_join_project_response, name: 'JoinProjectResponse', priority: .foreground },
		MessageDescriptor{ kind: .m_join_room, name: 'JoinRoom', priority: .foreground, response: MessageKind.m_join_room_response },
		MessageDescriptor{ kind: .m_join_room_response, name: 'JoinRoomResponse', priority: .foreground },
		MessageDescriptor{ kind: .m_language_server_log, name: 'LanguageServerLog', priority: .foreground, entity: .project },
		MessageDescriptor{ kind: .m_language_server_prompt_request, name: 'LanguageServerPromptRequest', priority: .foreground, response: MessageKind.m_language_server_prompt_response, entity: .project },
		MessageDescriptor{ kind: .m_language_server_prompt_response, name: 'LanguageServerPromptResponse', priority: .foreground },
		MessageDescriptor{ kind: .m_language_server_show_document_request, name: 'LanguageServerShowDocumentRequest', priority: .background, response: MessageKind.m_ack, entity: .project },
		MessageDescriptor{ kind: .m_leave_channel_buffer, name: 'LeaveChannelBuffer', priority: .background, response: MessageKind.m_ack },
		MessageDescriptor{ kind: .m_leave_channel_chat, name: 'LeaveChannelChat', priority: .foreground },
		MessageDescriptor{ kind: .m_leave_project, name: 'LeaveProject', priority: .foreground, entity: .project },
		MessageDescriptor{ kind: .m_leave_room, name: 'LeaveRoom', priority: .foreground, response: MessageKind.m_ack },
		MessageDescriptor{ kind: .m_linked_editing_range, name: 'LinkedEditingRange', priority: .background, response: MessageKind.m_linked_editing_range_response, entity: .project },
		MessageDescriptor{ kind: .m_linked_editing_range_response, name: 'LinkedEditingRangeResponse', priority: .background },
		MessageDescriptor{ kind: .m_list_remote_directory, name: 'ListRemoteDirectory', priority: .background, response: MessageKind.m_list_remote_directory_response },
		MessageDescriptor{ kind: .m_list_remote_directory_response, name: 'ListRemoteDirectoryResponse', priority: .background },
		MessageDescriptor{ kind: .m_list_toolchains, name: 'ListToolchains', priority: .foreground, response: MessageKind.m_list_toolchains_response, entity: .project },
		MessageDescriptor{ kind: .m_list_toolchains_response, name: 'ListToolchainsResponse', priority: .foreground },
		MessageDescriptor{ kind: .m_load_commit_diff, name: 'LoadCommitDiff', priority: .foreground, response: MessageKind.m_load_commit_diff_response, entity: .project },
		MessageDescriptor{ kind: .m_load_commit_diff_response, name: 'LoadCommitDiffResponse', priority: .foreground },
		MessageDescriptor{ kind: .m_lsp_ext_expand_macro, name: 'LspExtExpandMacro', priority: .background, response: MessageKind.m_lsp_ext_expand_macro_response, entity: .project },
		MessageDescriptor{ kind: .m_lsp_ext_expand_macro_response, name: 'LspExtExpandMacroResponse', priority: .background },
		MessageDescriptor{ kind: .m_lsp_ext_expand_abbreviation, name: 'LspExtExpandAbbreviation', priority: .background, response: MessageKind.m_lsp_ext_expand_abbreviation_response, entity: .project },
		MessageDescriptor{ kind: .m_lsp_ext_expand_abbreviation_response, name: 'LspExtExpandAbbreviationResponse', priority: .background },
		MessageDescriptor{ kind: .m_lsp_ext_open_docs, name: 'LspExtOpenDocs', priority: .background, response: MessageKind.m_lsp_ext_open_docs_response, entity: .project },
		MessageDescriptor{ kind: .m_lsp_ext_open_docs_response, name: 'LspExtOpenDocsResponse', priority: .background },
		MessageDescriptor{ kind: .m_lsp_ext_runnables, name: 'LspExtRunnables', priority: .background, response: MessageKind.m_lsp_ext_runnables_response, entity: .project },
		MessageDescriptor{ kind: .m_lsp_ext_runnables_response, name: 'LspExtRunnablesResponse', priority: .background },
		MessageDescriptor{ kind: .m_lsp_ext_switch_source_header, name: 'LspExtSwitchSourceHeader', priority: .background, response: MessageKind.m_lsp_ext_switch_source_header_response, entity: .project },
		MessageDescriptor{ kind: .m_lsp_ext_switch_source_header_response, name: 'LspExtSwitchSourceHeaderResponse', priority: .background },
		MessageDescriptor{ kind: .m_lsp_ext_go_to_parent_module, name: 'LspExtGoToParentModule', priority: .background, response: MessageKind.m_lsp_ext_go_to_parent_module_response, entity: .project },
		MessageDescriptor{ kind: .m_lsp_ext_go_to_parent_module_response, name: 'LspExtGoToParentModuleResponse', priority: .background },
		MessageDescriptor{ kind: .m_execute_lsp_command, name: 'ExecuteLspCommand', priority: .background, response: MessageKind.m_execute_lsp_command_response, entity: .project },
		MessageDescriptor{ kind: .m_execute_lsp_command_response, name: 'ExecuteLspCommandResponse', priority: .background },
		MessageDescriptor{ kind: .m_lsp_ext_cancel_flycheck, name: 'LspExtCancelFlycheck', priority: .background, response: MessageKind.m_ack, entity: .project },
		MessageDescriptor{ kind: .m_lsp_ext_run_flycheck, name: 'LspExtRunFlycheck', priority: .background, response: MessageKind.m_ack, entity: .project },
		MessageDescriptor{ kind: .m_lsp_ext_clear_flycheck, name: 'LspExtClearFlycheck', priority: .background, response: MessageKind.m_ack, entity: .project },
		MessageDescriptor{ kind: .m_mark_notification_read, name: 'MarkNotificationRead', priority: .foreground, response: MessageKind.m_ack },
		MessageDescriptor{ kind: .m_move_channel, name: 'MoveChannel', priority: .foreground, response: MessageKind.m_ack },
		MessageDescriptor{ kind: .m_reorder_channel, name: 'ReorderChannel', priority: .foreground, response: MessageKind.m_ack },
		MessageDescriptor{ kind: .m_lsp_query, name: 'LspQuery', priority: .background, response: MessageKind.m_ack, entity: .project },
		MessageDescriptor{ kind: .m_lsp_query_response, name: 'LspQueryResponse', priority: .background, response: MessageKind.m_ack, entity: .project },
		MessageDescriptor{ kind: .m_on_type_formatting, name: 'OnTypeFormatting', priority: .background, response: MessageKind.m_on_type_formatting_response, entity: .project },
		MessageDescriptor{ kind: .m_on_type_formatting_response, name: 'OnTypeFormattingResponse', priority: .background },
		MessageDescriptor{ kind: .m_open_buffer_by_id, name: 'OpenBufferById', priority: .background, response: MessageKind.m_open_buffer_response, entity: .project },
		MessageDescriptor{ kind: .m_open_buffer_by_path, name: 'OpenBufferByPath', priority: .background, response: MessageKind.m_open_buffer_response, entity: .project },
		MessageDescriptor{ kind: .m_open_image_by_path, name: 'OpenImageByPath', priority: .background, response: MessageKind.m_open_image_response, entity: .project },
		MessageDescriptor{ kind: .m_open_buffer_for_symbol, name: 'OpenBufferForSymbol', priority: .background, response: MessageKind.m_open_buffer_for_symbol_response, entity: .project },
		MessageDescriptor{ kind: .m_open_buffer_for_symbol_response, name: 'OpenBufferForSymbolResponse', priority: .background },
		MessageDescriptor{ kind: .m_open_buffer_response, name: 'OpenBufferResponse', priority: .background },
		MessageDescriptor{ kind: .m_open_image_response, name: 'OpenImageResponse', priority: .background },
		MessageDescriptor{ kind: .m_open_commit_message_buffer, name: 'OpenCommitMessageBuffer', priority: .background, response: MessageKind.m_open_buffer_response, entity: .project },
		MessageDescriptor{ kind: .m_open_new_buffer, name: 'OpenNewBuffer', priority: .foreground, response: MessageKind.m_open_buffer_response, entity: .project },
		MessageDescriptor{ kind: .m_open_server_settings, name: 'OpenServerSettings', priority: .foreground, response: MessageKind.m_open_buffer_response, entity: .project },
		MessageDescriptor{ kind: .m_perform_rename, name: 'PerformRename', priority: .background, response: MessageKind.m_perform_rename_response, entity: .project },
		MessageDescriptor{ kind: .m_perform_rename_response, name: 'PerformRenameResponse', priority: .background },
		MessageDescriptor{ kind: .m_ping, name: 'Ping', priority: .foreground, response: MessageKind.m_ack },
		MessageDescriptor{ kind: .m_prepare_call_hierarchy, name: 'PrepareCallHierarchy', priority: .background, response: MessageKind.m_prepare_call_hierarchy_response, lsp_request: true, lsp_response: MessageKind.m_prepare_call_hierarchy_response, stop_previous_requests: true, requires_write: false },
		MessageDescriptor{ kind: .m_prepare_call_hierarchy_response, name: 'PrepareCallHierarchyResponse', priority: .background },
		MessageDescriptor{ kind: .m_prepare_rename, name: 'PrepareRename', priority: .background, response: MessageKind.m_prepare_rename_response, entity: .project },
		MessageDescriptor{ kind: .m_prepare_rename_response, name: 'PrepareRenameResponse', priority: .background },
		MessageDescriptor{ kind: .m_project_entry_response, name: 'ProjectEntryResponse', priority: .foreground },
		MessageDescriptor{ kind: .m_refresh_inlay_hints, name: 'RefreshInlayHints', priority: .background, response: MessageKind.m_ack, entity: .project },
		MessageDescriptor{ kind: .m_refresh_semantic_tokens, name: 'RefreshSemanticTokens', priority: .background, response: MessageKind.m_ack, entity: .project },
		MessageDescriptor{ kind: .m_refresh_document_colors, name: 'RefreshDocumentColors', priority: .background, response: MessageKind.m_ack, entity: .project },
		MessageDescriptor{ kind: .m_refresh_document_links, name: 'RefreshDocumentLinks', priority: .background, response: MessageKind.m_ack, entity: .project },
		MessageDescriptor{ kind: .m_refresh_document_highlights, name: 'RefreshDocumentHighlights', priority: .background, response: MessageKind.m_ack, entity: .project },
		MessageDescriptor{ kind: .m_refresh_folding_ranges, name: 'RefreshFoldingRanges', priority: .background, response: MessageKind.m_ack, entity: .project },
		MessageDescriptor{ kind: .m_refresh_document_symbols, name: 'RefreshDocumentSymbols', priority: .background, response: MessageKind.m_ack, entity: .project },
		MessageDescriptor{ kind: .m_register_buffer_with_language_servers, name: 'RegisterBufferWithLanguageServers', priority: .background, response: MessageKind.m_ack, entity: .project },
		MessageDescriptor{ kind: .m_rejoin_channel_buffers, name: 'RejoinChannelBuffers', priority: .foreground, response: MessageKind.m_rejoin_channel_buffers_response },
		MessageDescriptor{ kind: .m_rejoin_channel_buffers_response, name: 'RejoinChannelBuffersResponse', priority: .foreground },
		MessageDescriptor{ kind: .m_rejoin_remote_projects, name: 'RejoinRemoteProjects', priority: .foreground, response: MessageKind.m_rejoin_remote_projects_response },
		MessageDescriptor{ kind: .m_rejoin_remote_projects_response, name: 'RejoinRemoteProjectsResponse', priority: .foreground },
		MessageDescriptor{ kind: .m_rejoin_room, name: 'RejoinRoom', priority: .foreground, response: MessageKind.m_rejoin_room_response },
		MessageDescriptor{ kind: .m_rejoin_room_response, name: 'RejoinRoomResponse', priority: .foreground },
		MessageDescriptor{ kind: .m_reload_buffers, name: 'ReloadBuffers', priority: .foreground, response: MessageKind.m_reload_buffers_response, entity: .project },
		MessageDescriptor{ kind: .m_reload_buffers_response, name: 'ReloadBuffersResponse', priority: .foreground },
		MessageDescriptor{ kind: .m_remove_channel_member, name: 'RemoveChannelMember', priority: .foreground, response: MessageKind.m_ack },
		MessageDescriptor{ kind: .m_remove_channel_message, name: 'RemoveChannelMessage', priority: .foreground, response: MessageKind.m_ack, entity: .channel },
		MessageDescriptor{ kind: .m_remove_contact, name: 'RemoveContact', priority: .foreground, response: MessageKind.m_ack },
		MessageDescriptor{ kind: .m_remove_project_collaborator, name: 'RemoveProjectCollaborator', priority: .foreground, entity: .project },
		MessageDescriptor{ kind: .m_remove_worktree, name: 'RemoveWorktree', priority: .foreground, response: MessageKind.m_ack },
		MessageDescriptor{ kind: .m_rename_channel, name: 'RenameChannel', priority: .foreground, response: MessageKind.m_rename_channel_response },
		MessageDescriptor{ kind: .m_rename_channel_response, name: 'RenameChannelResponse', priority: .foreground },
		MessageDescriptor{ kind: .m_rename_project_entry, name: 'RenameProjectEntry', priority: .foreground, response: MessageKind.m_project_entry_response, entity: .project },
		MessageDescriptor{ kind: .m_request_contact, name: 'RequestContact', priority: .foreground, response: MessageKind.m_ack },
		MessageDescriptor{ kind: .m_resolve_completion_documentation, name: 'ResolveCompletionDocumentation', priority: .background, response: MessageKind.m_resolve_completion_documentation_response, entity: .project },
		MessageDescriptor{ kind: .m_resolve_completion_documentation_response, name: 'ResolveCompletionDocumentationResponse', priority: .background },
		MessageDescriptor{ kind: .m_resolve_inlay_hint, name: 'ResolveInlayHint', priority: .background, response: MessageKind.m_resolve_inlay_hint_response, entity: .project },
		MessageDescriptor{ kind: .m_resolve_inlay_hint_response, name: 'ResolveInlayHintResponse', priority: .background },
		MessageDescriptor{ kind: .m_get_document_color, name: 'GetDocumentColor', priority: .background, response: MessageKind.m_get_document_color_response, entity: .project, lsp_request: true, lsp_response: MessageKind.m_get_document_color_response, stop_previous_requests: true, requires_write: false },
		MessageDescriptor{ kind: .m_get_document_color_response, name: 'GetDocumentColorResponse', priority: .background },
		MessageDescriptor{ kind: .m_get_color_presentation, name: 'GetColorPresentation', priority: .background, response: MessageKind.m_get_color_presentation_response, entity: .project },
		MessageDescriptor{ kind: .m_get_color_presentation_response, name: 'GetColorPresentationResponse', priority: .background },
		MessageDescriptor{ kind: .m_get_document_links, name: 'GetDocumentLinks', priority: .background, response: MessageKind.m_get_document_links_response, entity: .project, lsp_request: true, lsp_response: MessageKind.m_get_document_links_response, stop_previous_requests: true, requires_write: false },
		MessageDescriptor{ kind: .m_get_document_links_response, name: 'GetDocumentLinksResponse', priority: .background },
		MessageDescriptor{ kind: .m_resolve_document_link, name: 'ResolveDocumentLink', priority: .background, response: MessageKind.m_resolve_document_link_response, entity: .project },
		MessageDescriptor{ kind: .m_resolve_document_link_response, name: 'ResolveDocumentLinkResponse', priority: .background },
		MessageDescriptor{ kind: .m_get_folding_ranges, name: 'GetFoldingRanges', priority: .background, response: MessageKind.m_get_folding_ranges_response, entity: .project, lsp_request: true, lsp_response: MessageKind.m_get_folding_ranges_response, stop_previous_requests: true, requires_write: false },
		MessageDescriptor{ kind: .m_get_folding_ranges_response, name: 'GetFoldingRangesResponse', priority: .background },
		MessageDescriptor{ kind: .m_refresh_code_lens, name: 'RefreshCodeLens', priority: .background, response: MessageKind.m_ack, entity: .project },
		MessageDescriptor{ kind: .m_get_code_lens, name: 'GetCodeLens', priority: .background, response: MessageKind.m_get_code_lens_response, entity: .project, lsp_request: true, lsp_response: MessageKind.m_get_code_lens_response, stop_previous_requests: true, requires_write: true },
		MessageDescriptor{ kind: .m_get_code_lens_response, name: 'GetCodeLensResponse', priority: .background },
		MessageDescriptor{ kind: .m_resolve_code_action, name: 'ResolveCodeAction', priority: .background, response: MessageKind.m_resolve_code_action_response, entity: .project },
		MessageDescriptor{ kind: .m_resolve_code_action_response, name: 'ResolveCodeActionResponse', priority: .background },
		MessageDescriptor{ kind: .m_respond_to_channel_invite, name: 'RespondToChannelInvite', priority: .foreground, response: MessageKind.m_ack },
		MessageDescriptor{ kind: .m_respond_to_contact_request, name: 'RespondToContactRequest', priority: .foreground, response: MessageKind.m_ack },
		MessageDescriptor{ kind: .m_restart_language_servers, name: 'RestartLanguageServers', priority: .foreground, response: MessageKind.m_ack, entity: .project },
		MessageDescriptor{ kind: .m_stop_language_servers, name: 'StopLanguageServers', priority: .background, response: MessageKind.m_ack, entity: .project },
		MessageDescriptor{ kind: .m_room_updated, name: 'RoomUpdated', priority: .foreground },
		MessageDescriptor{ kind: .m_save_buffer, name: 'SaveBuffer', priority: .foreground, response: MessageKind.m_buffer_saved, entity: .project },
		MessageDescriptor{ kind: .m_send_channel_message, name: 'SendChannelMessage', priority: .background, response: MessageKind.m_send_channel_message_response },
		MessageDescriptor{ kind: .m_send_channel_message_response, name: 'SendChannelMessageResponse', priority: .background },
		MessageDescriptor{ kind: .m_set_channel_member_role, name: 'SetChannelMemberRole', priority: .foreground, response: MessageKind.m_ack },
		MessageDescriptor{ kind: .m_set_channel_visibility, name: 'SetChannelVisibility', priority: .foreground, response: MessageKind.m_ack },
		MessageDescriptor{ kind: .m_set_room_participant_role, name: 'SetRoomParticipantRole', priority: .foreground, response: MessageKind.m_ack },
		MessageDescriptor{ kind: .m_share_project, name: 'ShareProject', priority: .foreground, response: MessageKind.m_share_project_response },
		MessageDescriptor{ kind: .m_share_project_response, name: 'ShareProjectResponse', priority: .foreground },
		MessageDescriptor{ kind: .m_show_contacts, name: 'ShowContacts', priority: .foreground },
		MessageDescriptor{ kind: .m_shutdown_remote_server, name: 'ShutdownRemoteServer', priority: .foreground, response: MessageKind.m_ack },
		MessageDescriptor{ kind: .m_stage, name: 'Stage', priority: .background, response: MessageKind.m_ack, entity: .project },
		MessageDescriptor{ kind: .m_start_language_server, name: 'StartLanguageServer', priority: .foreground, entity: .project },
		MessageDescriptor{ kind: .m_subscribe_to_channels, name: 'SubscribeToChannels', priority: .foreground },
		MessageDescriptor{ kind: .m_sync_extensions, name: 'SyncExtensions', priority: .background, response: MessageKind.m_sync_extensions_response },
		MessageDescriptor{ kind: .m_sync_extensions_response, name: 'SyncExtensionsResponse', priority: .background },
		MessageDescriptor{ kind: .m_breakpoints_for_file, name: 'BreakpointsForFile', priority: .background, entity: .project },
		MessageDescriptor{ kind: .m_toggle_breakpoint, name: 'ToggleBreakpoint', priority: .foreground, response: MessageKind.m_ack, entity: .project },
		MessageDescriptor{ kind: .m_synchronize_buffers, name: 'SynchronizeBuffers', priority: .foreground, response: MessageKind.m_synchronize_buffers_response, entity: .project },
		MessageDescriptor{ kind: .m_synchronize_buffers_response, name: 'SynchronizeBuffersResponse', priority: .foreground },
		MessageDescriptor{ kind: .m_task_context, name: 'TaskContext', priority: .background },
		MessageDescriptor{ kind: .m_task_context_for_location, name: 'TaskContextForLocation', priority: .background, response: MessageKind.m_task_context, entity: .project },
		MessageDescriptor{ kind: .m_telemetry_event, name: 'TelemetryEvent', priority: .background, entity: .project },
		MessageDescriptor{ kind: .m_test, name: 'Test', priority: .foreground, response: MessageKind.m_test },
		MessageDescriptor{ kind: .m_toast, name: 'Toast', priority: .background, entity: .project },
		MessageDescriptor{ kind: .m_unfollow, name: 'Unfollow', priority: .foreground },
		MessageDescriptor{ kind: .m_unshare_project, name: 'UnshareProject', priority: .foreground, entity: .project },
		MessageDescriptor{ kind: .m_unstage, name: 'Unstage', priority: .background, response: MessageKind.m_ack, entity: .project },
		MessageDescriptor{ kind: .m_stash, name: 'Stash', priority: .background, response: MessageKind.m_ack, entity: .project },
		MessageDescriptor{ kind: .m_stash_pop, name: 'StashPop', priority: .background, response: MessageKind.m_ack, entity: .project },
		MessageDescriptor{ kind: .m_stash_apply, name: 'StashApply', priority: .background, response: MessageKind.m_ack, entity: .project },
		MessageDescriptor{ kind: .m_stash_drop, name: 'StashDrop', priority: .background, response: MessageKind.m_ack, entity: .project },
		MessageDescriptor{ kind: .m_update_buffer, name: 'UpdateBuffer', priority: .foreground, response: MessageKind.m_ack, entity: .project },
		MessageDescriptor{ kind: .m_update_buffer_file, name: 'UpdateBufferFile', priority: .foreground, entity: .project },
		MessageDescriptor{ kind: .m_update_channel_buffer, name: 'UpdateChannelBuffer', priority: .foreground, entity: .channel },
		MessageDescriptor{ kind: .m_update_channel_buffer_collaborators, name: 'UpdateChannelBufferCollaborators', priority: .foreground, entity: .channel },
		MessageDescriptor{ kind: .m_update_channel_message, name: 'UpdateChannelMessage', priority: .foreground, response: MessageKind.m_ack, entity: .channel },
		MessageDescriptor{ kind: .m_update_channels, name: 'UpdateChannels', priority: .foreground },
		MessageDescriptor{ kind: .m_update_contacts, name: 'UpdateContacts', priority: .foreground },
		MessageDescriptor{ kind: .m_update_diagnostic_summary, name: 'UpdateDiagnosticSummary', priority: .foreground, entity: .project },
		MessageDescriptor{ kind: .m_update_diff_bases, name: 'UpdateDiffBases', priority: .foreground, entity: .project },
		MessageDescriptor{ kind: .m_update_followers, name: 'UpdateFollowers', priority: .foreground },
		MessageDescriptor{ kind: .m_update_git_branch, name: 'UpdateGitBranch', priority: .background, response: MessageKind.m_ack, entity: .project },
		MessageDescriptor{ kind: .m_update_language_server, name: 'UpdateLanguageServer', priority: .foreground, entity: .project },
		MessageDescriptor{ kind: .m_update_notification, name: 'UpdateNotification', priority: .foreground },
		MessageDescriptor{ kind: .m_update_participant_location, name: 'UpdateParticipantLocation', priority: .foreground, response: MessageKind.m_ack },
		MessageDescriptor{ kind: .m_update_project, name: 'UpdateProject', priority: .foreground, response: MessageKind.m_ack, entity: .project },
		MessageDescriptor{ kind: .m_update_project_collaborator, name: 'UpdateProjectCollaborator', priority: .foreground, entity: .project },
		MessageDescriptor{ kind: .m_update_user_channels, name: 'UpdateUserChannels', priority: .foreground },
		MessageDescriptor{ kind: .m_update_worktree, name: 'UpdateWorktree', priority: .foreground, response: MessageKind.m_ack, entity: .project },
		MessageDescriptor{ kind: .m_update_worktree_settings, name: 'UpdateWorktreeSettings', priority: .foreground, entity: .project },
		MessageDescriptor{ kind: .m_update_user_settings, name: 'UpdateUserSettings', priority: .background, entity: .project },
		MessageDescriptor{ kind: .m_update_repository, name: 'UpdateRepository', priority: .foreground, response: MessageKind.m_ack, entity: .project },
		MessageDescriptor{ kind: .m_remove_repository, name: 'RemoveRepository', priority: .foreground, response: MessageKind.m_ack, entity: .project },
		MessageDescriptor{ kind: .m_users_response, name: 'UsersResponse', priority: .foreground },
		MessageDescriptor{ kind: .m_git_reset, name: 'GitReset', priority: .background, response: MessageKind.m_ack, entity: .project },
		MessageDescriptor{ kind: .m_git_delete_branch, name: 'GitDeleteBranch', priority: .background, response: MessageKind.m_ack, entity: .project },
		MessageDescriptor{ kind: .m_git_checkout_files, name: 'GitCheckoutFiles', priority: .background, response: MessageKind.m_ack, entity: .project },
		MessageDescriptor{ kind: .m_git_add_path_to_gitignore, name: 'GitAddPathToGitignore', priority: .background, response: MessageKind.m_ack, entity: .project },
		MessageDescriptor{ kind: .m_git_add_path_to_git_info_exclude, name: 'GitAddPathToGitInfoExclude', priority: .background, response: MessageKind.m_ack, entity: .project },
		MessageDescriptor{ kind: .m_git_show, name: 'GitShow', priority: .background, response: MessageKind.m_git_commit_details, entity: .project },
		MessageDescriptor{ kind: .m_git_commit_details, name: 'GitCommitDetails', priority: .background },
		MessageDescriptor{ kind: .m_git_create_archive_checkpoint, name: 'GitCreateArchiveCheckpoint', priority: .background, response: MessageKind.m_git_create_archive_checkpoint_response, entity: .project },
		MessageDescriptor{ kind: .m_git_create_archive_checkpoint_response, name: 'GitCreateArchiveCheckpointResponse', priority: .background },
		MessageDescriptor{ kind: .m_git_restore_archive_checkpoint, name: 'GitRestoreArchiveCheckpoint', priority: .background, response: MessageKind.m_ack, entity: .project },
		MessageDescriptor{ kind: .m_set_index_text, name: 'SetIndexText', priority: .background, response: MessageKind.m_ack, entity: .project },
		MessageDescriptor{ kind: .m_push, name: 'Push', priority: .background, response: MessageKind.m_remote_message_response, entity: .project },
		MessageDescriptor{ kind: .m_fetch, name: 'Fetch', priority: .background, response: MessageKind.m_remote_message_response, entity: .project },
		MessageDescriptor{ kind: .m_get_remotes, name: 'GetRemotes', priority: .background, response: MessageKind.m_get_remotes_response, entity: .project },
		MessageDescriptor{ kind: .m_get_remotes_response, name: 'GetRemotesResponse', priority: .background },
		MessageDescriptor{ kind: .m_pull, name: 'Pull', priority: .background, response: MessageKind.m_remote_message_response, entity: .project },
		MessageDescriptor{ kind: .m_remote_message_response, name: 'RemoteMessageResponse', priority: .background },
		MessageDescriptor{ kind: .m_ask_pass_request, name: 'AskPassRequest', priority: .background, response: MessageKind.m_ask_pass_response, entity: .project },
		MessageDescriptor{ kind: .m_ask_pass_response, name: 'AskPassResponse', priority: .background },
		MessageDescriptor{ kind: .m_git_create_remote, name: 'GitCreateRemote', priority: .background, response: MessageKind.m_ack, entity: .project },
		MessageDescriptor{ kind: .m_git_remove_remote, name: 'GitRemoveRemote', priority: .background, response: MessageKind.m_ack, entity: .project },
		MessageDescriptor{ kind: .m_git_create_branch, name: 'GitCreateBranch', priority: .background, response: MessageKind.m_ack, entity: .project },
		MessageDescriptor{ kind: .m_git_change_branch, name: 'GitChangeBranch', priority: .background, response: MessageKind.m_ack, entity: .project },
		MessageDescriptor{ kind: .m_git_rename_branch, name: 'GitRenameBranch', priority: .background, response: MessageKind.m_ack, entity: .project },
		MessageDescriptor{ kind: .m_trust_worktrees, name: 'TrustWorktrees', priority: .background, response: MessageKind.m_ack, entity: .project },
		MessageDescriptor{ kind: .m_restrict_worktrees, name: 'RestrictWorktrees', priority: .background, response: MessageKind.m_ack, entity: .project },
		MessageDescriptor{ kind: .m_check_for_pushed_commits, name: 'CheckForPushedCommits', priority: .background, response: MessageKind.m_check_for_pushed_commits_response, entity: .project },
		MessageDescriptor{ kind: .m_check_for_pushed_commits_response, name: 'CheckForPushedCommitsResponse', priority: .background },
		MessageDescriptor{ kind: .m_git_diff, name: 'GitDiff', priority: .background, response: MessageKind.m_git_diff_response, entity: .project },
		MessageDescriptor{ kind: .m_git_diff_response, name: 'GitDiffResponse', priority: .background },
		MessageDescriptor{ kind: .m_git_init, name: 'GitInit', priority: .background, response: MessageKind.m_ack, entity: .project },
		MessageDescriptor{ kind: .m_get_debug_adapter_binary, name: 'GetDebugAdapterBinary', priority: .background, response: MessageKind.m_debug_adapter_binary, entity: .project },
		MessageDescriptor{ kind: .m_debug_adapter_binary, name: 'DebugAdapterBinary', priority: .background },
		MessageDescriptor{ kind: .m_run_debug_locators, name: 'RunDebugLocators', priority: .background, response: MessageKind.m_debug_request, entity: .project },
		MessageDescriptor{ kind: .m_debug_request, name: 'DebugRequest', priority: .background },
		MessageDescriptor{ kind: .m_log_to_debug_console, name: 'LogToDebugConsole', priority: .background, entity: .project },
		MessageDescriptor{ kind: .m_get_document_diagnostics, name: 'GetDocumentDiagnostics', priority: .background, response: MessageKind.m_get_document_diagnostics_response, entity: .project, lsp_request: true, lsp_response: MessageKind.m_get_document_diagnostics_response, stop_previous_requests: true, requires_write: false },
		MessageDescriptor{ kind: .m_get_document_diagnostics_response, name: 'GetDocumentDiagnosticsResponse', priority: .background },
		MessageDescriptor{ kind: .m_pull_workspace_diagnostics, name: 'PullWorkspaceDiagnostics', priority: .background, response: MessageKind.m_ack, entity: .project },
		MessageDescriptor{ kind: .m_get_default_branch, name: 'GetDefaultBranch', priority: .background, response: MessageKind.m_get_default_branch_response, entity: .project },
		MessageDescriptor{ kind: .m_get_default_branch_response, name: 'GetDefaultBranchResponse', priority: .background },
		MessageDescriptor{ kind: .m_get_tree_diff, name: 'GetTreeDiff', priority: .background, response: MessageKind.m_get_tree_diff_response, entity: .project },
		MessageDescriptor{ kind: .m_get_tree_diff_response, name: 'GetTreeDiffResponse', priority: .background },
		MessageDescriptor{ kind: .m_get_blob_content, name: 'GetBlobContent', priority: .background, response: MessageKind.m_get_blob_content_response, entity: .project },
		MessageDescriptor{ kind: .m_get_blob_content_response, name: 'GetBlobContentResponse', priority: .background },
		MessageDescriptor{ kind: .m_blame_buffer_at_revision, name: 'BlameBufferAtRevision', priority: .background, response: MessageKind.m_blame_buffer_at_revision_response, entity: .project },
		MessageDescriptor{ kind: .m_blame_buffer_at_revision_response, name: 'BlameBufferAtRevisionResponse', priority: .background },
		MessageDescriptor{ kind: .m_load_commit_template, name: 'LoadCommitTemplate', priority: .background, response: MessageKind.m_load_commit_template_response, entity: .project },
		MessageDescriptor{ kind: .m_load_commit_template_response, name: 'LoadCommitTemplateResponse', priority: .background },
		MessageDescriptor{ kind: .m_git_clone, name: 'GitClone', priority: .background, response: MessageKind.m_git_clone_response, entity: .project },
		MessageDescriptor{ kind: .m_git_clone_response, name: 'GitCloneResponse', priority: .background },
		MessageDescriptor{ kind: .m_toggle_lsp_logs, name: 'ToggleLspLogs', priority: .foreground, entity: .project },
		MessageDescriptor{ kind: .m_get_directory_environment, name: 'GetDirectoryEnvironment', priority: .background, response: MessageKind.m_directory_environment, entity: .project },
		MessageDescriptor{ kind: .m_directory_environment, name: 'DirectoryEnvironment', priority: .background },
		MessageDescriptor{ kind: .m_get_agent_server_command, name: 'GetAgentServerCommand', priority: .background, response: MessageKind.m_agent_server_command, entity: .project },
		MessageDescriptor{ kind: .m_agent_server_command, name: 'AgentServerCommand', priority: .background },
		MessageDescriptor{ kind: .m_get_context_server_command, name: 'GetContextServerCommand', priority: .background, response: MessageKind.m_context_server_command, entity: .project },
		MessageDescriptor{ kind: .m_context_server_command, name: 'ContextServerCommand', priority: .background },
		MessageDescriptor{ kind: .m_external_agents_updated, name: 'ExternalAgentsUpdated', priority: .background, entity: .project },
		MessageDescriptor{ kind: .m_external_extension_agents_updated, name: 'ExternalExtensionAgentsUpdated', priority: .background, entity: .project },
		MessageDescriptor{ kind: .m_external_agent_loading_status_updated, name: 'ExternalAgentLoadingStatusUpdated', priority: .background, entity: .project },
		MessageDescriptor{ kind: .m_new_external_agent_version_available, name: 'NewExternalAgentVersionAvailable', priority: .background, entity: .project },
		MessageDescriptor{ kind: .m_remote_started, name: 'RemoteStarted', priority: .background, response: MessageKind.m_ack },
		MessageDescriptor{ kind: .m_git_get_worktrees, name: 'GitGetWorktrees', priority: .background, response: MessageKind.m_git_worktrees_response, entity: .project },
		MessageDescriptor{ kind: .m_git_get_head_sha, name: 'GitGetHeadSha', priority: .background, response: MessageKind.m_git_get_head_sha_response, entity: .project },
		MessageDescriptor{ kind: .m_git_get_head_sha_response, name: 'GitGetHeadShaResponse', priority: .background },
		MessageDescriptor{ kind: .m_git_edit_ref, name: 'GitEditRef', priority: .background, response: MessageKind.m_ack, entity: .project },
		MessageDescriptor{ kind: .m_git_repair_worktrees, name: 'GitRepairWorktrees', priority: .background, response: MessageKind.m_ack, entity: .project },
		MessageDescriptor{ kind: .m_get_commit_data, name: 'GetCommitData', priority: .background, response: MessageKind.m_get_commit_data_response, entity: .project },
		MessageDescriptor{ kind: .m_get_commit_data_response, name: 'GetCommitDataResponse', priority: .background },
		MessageDescriptor{ kind: .m_get_initial_graph_data, name: 'GetInitialGraphData', priority: .background, response: MessageKind.m_get_initial_graph_data_response, entity: .project },
		MessageDescriptor{ kind: .m_get_initial_graph_data_response, name: 'GetInitialGraphDataResponse', priority: .background },
		MessageDescriptor{ kind: .m_search_commits, name: 'SearchCommits', priority: .background, response: MessageKind.m_search_commits_response, entity: .project },
		MessageDescriptor{ kind: .m_search_commits_response, name: 'SearchCommitsResponse', priority: .background },
		MessageDescriptor{ kind: .m_git_worktrees_response, name: 'GitWorktreesResponse', priority: .background },
		MessageDescriptor{ kind: .m_git_create_worktree, name: 'GitCreateWorktree', priority: .background, response: MessageKind.m_ack, entity: .project },
		MessageDescriptor{ kind: .m_git_remove_worktree, name: 'GitRemoveWorktree', priority: .background, response: MessageKind.m_ack, entity: .project },
		MessageDescriptor{ kind: .m_git_rename_worktree, name: 'GitRenameWorktree', priority: .background, response: MessageKind.m_ack, entity: .project },
		MessageDescriptor{ kind: .m_git_worktree_created_at, name: 'GitWorktreeCreatedAt', priority: .background, response: MessageKind.m_git_worktree_created_at_response, entity: .project },
		MessageDescriptor{ kind: .m_git_worktree_created_at_response, name: 'GitWorktreeCreatedAtResponse', priority: .background },
		MessageDescriptor{ kind: .m_find_search_candidates_chunk, name: 'FindSearchCandidatesChunk', priority: .background, response: MessageKind.m_ack, entity: .project },
		MessageDescriptor{ kind: .m_find_search_candidates_cancelled, name: 'FindSearchCandidatesCancelled', priority: .background, entity: .project },
		MessageDescriptor{ kind: .m_spawn_kernel, name: 'SpawnKernel', priority: .background, response: MessageKind.m_spawn_kernel_response, entity: .project },
		MessageDescriptor{ kind: .m_spawn_kernel_response, name: 'SpawnKernelResponse', priority: .background },
		MessageDescriptor{ kind: .m_kill_kernel, name: 'KillKernel', priority: .background, response: MessageKind.m_ack, entity: .project },
		MessageDescriptor{ kind: .m_get_remote_profiling_data, name: 'GetRemoteProfilingData', priority: .background, response: MessageKind.m_get_remote_profiling_data_response, entity: .project },
		MessageDescriptor{ kind: .m_get_remote_profiling_data_response, name: 'GetRemoteProfilingDataResponse', priority: .background },
	]
}

pub fn message_descriptor(kind MessageKind) ?MessageDescriptor {
	return match kind {
		.m_ack { MessageDescriptor{ kind: .m_ack, name: 'Ack', priority: .foreground } }
		.m_ack_buffer_operation {
			MessageDescriptor{ kind: .m_ack_buffer_operation, name: 'AckBufferOperation', priority: .background }
		}
		.m_ack_channel_message {
			MessageDescriptor{ kind: .m_ack_channel_message, name: 'AckChannelMessage', priority: .background }
		}
		.m_activate_toolchain {
			MessageDescriptor{ kind: .m_activate_toolchain, name: 'ActivateToolchain', priority: .foreground, response: MessageKind.m_ack, entity: .project }
		}
		.m_active_toolchain {
			MessageDescriptor{ kind: .m_active_toolchain, name: 'ActiveToolchain', priority: .foreground, response: MessageKind.m_active_toolchain_response, entity: .project }
		}
		.m_active_toolchain_response {
			MessageDescriptor{ kind: .m_active_toolchain_response, name: 'ActiveToolchainResponse', priority: .foreground }
		}
		.m_resolve_toolchain {
			MessageDescriptor{ kind: .m_resolve_toolchain, name: 'ResolveToolchain', priority: .background, response: MessageKind.m_resolve_toolchain_response, entity: .project }
		}
		.m_resolve_toolchain_response {
			MessageDescriptor{ kind: .m_resolve_toolchain_response, name: 'ResolveToolchainResponse', priority: .background }
		}
		.m_add_notification {
			MessageDescriptor{ kind: .m_add_notification, name: 'AddNotification', priority: .foreground }
		}
		.m_add_project_collaborator {
			MessageDescriptor{ kind: .m_add_project_collaborator, name: 'AddProjectCollaborator', priority: .foreground, entity: .project }
		}
		.m_add_worktree {
			MessageDescriptor{ kind: .m_add_worktree, name: 'AddWorktree', priority: .foreground, response: MessageKind.m_add_worktree_response, entity: .project }
		}
		.m_add_worktree_response {
			MessageDescriptor{ kind: .m_add_worktree_response, name: 'AddWorktreeResponse', priority: .foreground }
		}
		.m_allocate_worktree_id {
			MessageDescriptor{ kind: .m_allocate_worktree_id, name: 'AllocateWorktreeId', priority: .foreground, response: MessageKind.m_allocate_worktree_id_response, entity: .project }
		}
		.m_allocate_worktree_id_response {
			MessageDescriptor{ kind: .m_allocate_worktree_id_response, name: 'AllocateWorktreeIdResponse', priority: .foreground }
		}
		.m_apply_code_action {
			MessageDescriptor{ kind: .m_apply_code_action, name: 'ApplyCodeAction', priority: .background, response: MessageKind.m_apply_code_action_response, entity: .project }
		}
		.m_apply_code_action_response {
			MessageDescriptor{ kind: .m_apply_code_action_response, name: 'ApplyCodeActionResponse', priority: .background }
		}
		.m_apply_completion_additional_edits {
			MessageDescriptor{ kind: .m_apply_completion_additional_edits, name: 'ApplyCompletionAdditionalEdits', priority: .background, response: MessageKind.m_apply_completion_additional_edits_response, entity: .project }
		}
		.m_apply_completion_additional_edits_response {
			MessageDescriptor{ kind: .m_apply_completion_additional_edits_response, name: 'ApplyCompletionAdditionalEditsResponse', priority: .background }
		}
		.m_blame_buffer {
			MessageDescriptor{ kind: .m_blame_buffer, name: 'BlameBuffer', priority: .foreground, response: MessageKind.m_blame_buffer_response, entity: .project }
		}
		.m_blame_buffer_response {
			MessageDescriptor{ kind: .m_blame_buffer_response, name: 'BlameBufferResponse', priority: .foreground }
		}
		.m_buffer_reloaded {
			MessageDescriptor{ kind: .m_buffer_reloaded, name: 'BufferReloaded', priority: .foreground, entity: .project }
		}
		.m_buffer_saved {
			MessageDescriptor{ kind: .m_buffer_saved, name: 'BufferSaved', priority: .foreground, entity: .project }
		}
		.m_call {
			MessageDescriptor{ kind: .m_call, name: 'Call', priority: .foreground, response: MessageKind.m_ack }
		}
		.m_call_canceled {
			MessageDescriptor{ kind: .m_call_canceled, name: 'CallCanceled', priority: .foreground }
		}
		.m_cancel_call {
			MessageDescriptor{ kind: .m_cancel_call, name: 'CancelCall', priority: .foreground, response: MessageKind.m_ack }
		}
		.m_cancel_language_server_work {
			MessageDescriptor{ kind: .m_cancel_language_server_work, name: 'CancelLanguageServerWork', priority: .foreground, response: MessageKind.m_ack, entity: .project }
		}
		.m_channel_message_sent {
			MessageDescriptor{ kind: .m_channel_message_sent, name: 'ChannelMessageSent', priority: .foreground, entity: .channel }
		}
		.m_channel_message_update {
			MessageDescriptor{ kind: .m_channel_message_update, name: 'ChannelMessageUpdate', priority: .foreground, entity: .channel }
		}
		.m_close_buffer {
			MessageDescriptor{ kind: .m_close_buffer, name: 'CloseBuffer', priority: .foreground, entity: .project }
		}
		.m_commit {
			MessageDescriptor{ kind: .m_commit, name: 'Commit', priority: .background, response: MessageKind.m_ack, entity: .project }
		}
		.m_run_git_hook {
			MessageDescriptor{ kind: .m_run_git_hook, name: 'RunGitHook', priority: .background, response: MessageKind.m_ack, entity: .project }
		}
		.m_copy_project_entry {
			MessageDescriptor{ kind: .m_copy_project_entry, name: 'CopyProjectEntry', priority: .foreground, response: MessageKind.m_project_entry_response, entity: .project }
		}
		.m_create_buffer_for_peer {
			MessageDescriptor{ kind: .m_create_buffer_for_peer, name: 'CreateBufferForPeer', priority: .foreground, entity: .project }
		}
		.m_create_image_for_peer {
			MessageDescriptor{ kind: .m_create_image_for_peer, name: 'CreateImageForPeer', priority: .foreground, entity: .project }
		}
		.m_create_file_for_peer {
			MessageDescriptor{ kind: .m_create_file_for_peer, name: 'CreateFileForPeer', priority: .foreground, entity: .project }
		}
		.m_create_channel {
			MessageDescriptor{ kind: .m_create_channel, name: 'CreateChannel', priority: .foreground, response: MessageKind.m_create_channel_response }
		}
		.m_create_channel_response {
			MessageDescriptor{ kind: .m_create_channel_response, name: 'CreateChannelResponse', priority: .foreground }
		}
		.m_create_project_entry {
			MessageDescriptor{ kind: .m_create_project_entry, name: 'CreateProjectEntry', priority: .foreground, response: MessageKind.m_project_entry_response, entity: .project }
		}
		.m_create_room {
			MessageDescriptor{ kind: .m_create_room, name: 'CreateRoom', priority: .foreground, response: MessageKind.m_create_room_response }
		}
		.m_create_room_response {
			MessageDescriptor{ kind: .m_create_room_response, name: 'CreateRoomResponse', priority: .foreground }
		}
		.m_decline_call {
			MessageDescriptor{ kind: .m_decline_call, name: 'DeclineCall', priority: .foreground, response: MessageKind.m_ack }
		}
		.m_delete_channel {
			MessageDescriptor{ kind: .m_delete_channel, name: 'DeleteChannel', priority: .foreground, response: MessageKind.m_ack }
		}
		.m_delete_notification {
			MessageDescriptor{ kind: .m_delete_notification, name: 'DeleteNotification', priority: .foreground }
		}
		.m_delete_project_entry {
			MessageDescriptor{ kind: .m_delete_project_entry, name: 'DeleteProjectEntry', priority: .foreground, response: MessageKind.m_project_entry_response, entity: .project }
		}
		.m_trash_project_entry {
			MessageDescriptor{ kind: .m_trash_project_entry, name: 'TrashProjectEntry', priority: .foreground, response: MessageKind.m_trash_project_entry_response, entity: .project }
		}
		.m_trash_project_entry_response {
			MessageDescriptor{ kind: .m_trash_project_entry_response, name: 'TrashProjectEntryResponse', priority: .foreground }
		}
		.m_restore_project_entry {
			MessageDescriptor{ kind: .m_restore_project_entry, name: 'RestoreProjectEntry', priority: .foreground, response: MessageKind.m_restore_project_entry_response, entity: .project }
		}
		.m_restore_project_entry_response {
			MessageDescriptor{ kind: .m_restore_project_entry_response, name: 'RestoreProjectEntryResponse', priority: .foreground }
		}
		.m_download_file_by_path {
			MessageDescriptor{ kind: .m_download_file_by_path, name: 'DownloadFileByPath', priority: .background, response: MessageKind.m_download_file_response, entity: .project }
		}
		.m_download_file_response {
			MessageDescriptor{ kind: .m_download_file_response, name: 'DownloadFileResponse', priority: .background }
		}
		.m_end_stream {
			MessageDescriptor{ kind: .m_end_stream, name: 'EndStream', priority: .foreground }
		}
		.m_error { MessageDescriptor{ kind: .m_error, name: 'Error', priority: .foreground } }
		.m_expand_project_entry {
			MessageDescriptor{ kind: .m_expand_project_entry, name: 'ExpandProjectEntry', priority: .foreground, response: MessageKind.m_expand_project_entry_response, entity: .project }
		}
		.m_expand_project_entry_response {
			MessageDescriptor{ kind: .m_expand_project_entry_response, name: 'ExpandProjectEntryResponse', priority: .foreground }
		}
		.m_find_search_candidates {
			MessageDescriptor{ kind: .m_find_search_candidates, name: 'FindSearchCandidates', priority: .background, response: MessageKind.m_ack, entity: .project }
		}
		.m_flush_buffered_messages {
			MessageDescriptor{ kind: .m_flush_buffered_messages, name: 'FlushBufferedMessages', priority: .foreground, response: MessageKind.m_ack }
		}
		.m_expand_all_for_project_entry {
			MessageDescriptor{ kind: .m_expand_all_for_project_entry, name: 'ExpandAllForProjectEntry', priority: .foreground, response: MessageKind.m_expand_all_for_project_entry_response, entity: .project }
		}
		.m_expand_all_for_project_entry_response {
			MessageDescriptor{ kind: .m_expand_all_for_project_entry_response, name: 'ExpandAllForProjectEntryResponse', priority: .foreground }
		}
		.m_follow {
			MessageDescriptor{ kind: .m_follow, name: 'Follow', priority: .foreground, response: MessageKind.m_follow_response }
		}
		.m_follow_response {
			MessageDescriptor{ kind: .m_follow_response, name: 'FollowResponse', priority: .foreground }
		}
		.m_apply_code_action_kind {
			MessageDescriptor{ kind: .m_apply_code_action_kind, name: 'ApplyCodeActionKind', priority: .foreground, response: MessageKind.m_apply_code_action_kind_response, entity: .project }
		}
		.m_apply_code_action_kind_response {
			MessageDescriptor{ kind: .m_apply_code_action_kind_response, name: 'ApplyCodeActionKindResponse', priority: .foreground }
		}
		.m_format_buffers {
			MessageDescriptor{ kind: .m_format_buffers, name: 'FormatBuffers', priority: .foreground, response: MessageKind.m_format_buffers_response, entity: .project }
		}
		.m_format_buffers_response {
			MessageDescriptor{ kind: .m_format_buffers_response, name: 'FormatBuffersResponse', priority: .foreground }
		}
		.m_fuzzy_search_users {
			MessageDescriptor{ kind: .m_fuzzy_search_users, name: 'FuzzySearchUsers', priority: .foreground, response: MessageKind.m_users_response }
		}
		.m_get_channel_members {
			MessageDescriptor{ kind: .m_get_channel_members, name: 'GetChannelMembers', priority: .foreground, response: MessageKind.m_get_channel_members_response }
		}
		.m_get_channel_members_response {
			MessageDescriptor{ kind: .m_get_channel_members_response, name: 'GetChannelMembersResponse', priority: .foreground }
		}
		.m_get_channel_messages {
			MessageDescriptor{ kind: .m_get_channel_messages, name: 'GetChannelMessages', priority: .background, response: MessageKind.m_get_channel_messages_response }
		}
		.m_get_channel_messages_by_id {
			MessageDescriptor{ kind: .m_get_channel_messages_by_id, name: 'GetChannelMessagesById', priority: .background, response: MessageKind.m_get_channel_messages_response }
		}
		.m_get_channel_messages_response {
			MessageDescriptor{ kind: .m_get_channel_messages_response, name: 'GetChannelMessagesResponse', priority: .background }
		}
		.m_get_code_actions {
			MessageDescriptor{ kind: .m_get_code_actions, name: 'GetCodeActions', priority: .background, response: MessageKind.m_get_code_actions_response, entity: .project, lsp_request: true, lsp_response: MessageKind.m_get_code_actions_response, stop_previous_requests: true, requires_write: true }
		}
		.m_get_code_actions_response {
			MessageDescriptor{ kind: .m_get_code_actions_response, name: 'GetCodeActionsResponse', priority: .background }
		}
		.m_get_completions {
			MessageDescriptor{ kind: .m_get_completions, name: 'GetCompletions', priority: .background, response: MessageKind.m_get_completions_response, entity: .project }
		}
		.m_get_completions_response {
			MessageDescriptor{ kind: .m_get_completions_response, name: 'GetCompletionsResponse', priority: .background }
		}
		.m_get_declaration {
			MessageDescriptor{ kind: .m_get_declaration, name: 'GetDeclaration', priority: .background, response: MessageKind.m_get_declaration_response, entity: .project, lsp_request: true, lsp_response: MessageKind.m_get_declaration_response, stop_previous_requests: true, requires_write: false }
		}
		.m_get_declaration_response {
			MessageDescriptor{ kind: .m_get_declaration_response, name: 'GetDeclarationResponse', priority: .background }
		}
		.m_get_definition {
			MessageDescriptor{ kind: .m_get_definition, name: 'GetDefinition', priority: .background, response: MessageKind.m_get_definition_response, entity: .project, lsp_request: true, lsp_response: MessageKind.m_get_definition_response, stop_previous_requests: true, requires_write: false }
		}
		.m_get_definition_response {
			MessageDescriptor{ kind: .m_get_definition_response, name: 'GetDefinitionResponse', priority: .background }
		}
		.m_get_edit_prediction_definition {
			MessageDescriptor{ kind: .m_get_edit_prediction_definition, name: 'GetEditPredictionDefinition', priority: .background, response: MessageKind.m_get_edit_prediction_definition_response, entity: .project, lsp_request: true, lsp_response: MessageKind.m_get_edit_prediction_definition_response, stop_previous_requests: true, requires_write: false }
		}
		.m_get_edit_prediction_definition_response {
			MessageDescriptor{ kind: .m_get_edit_prediction_definition_response, name: 'GetEditPredictionDefinitionResponse', priority: .background }
		}
		.m_get_edit_prediction_type_definition {
			MessageDescriptor{ kind: .m_get_edit_prediction_type_definition, name: 'GetEditPredictionTypeDefinition', priority: .background, response: MessageKind.m_get_edit_prediction_type_definition_response, entity: .project, lsp_request: true, lsp_response: MessageKind.m_get_edit_prediction_type_definition_response, stop_previous_requests: true, requires_write: false }
		}
		.m_get_edit_prediction_type_definition_response {
			MessageDescriptor{ kind: .m_get_edit_prediction_type_definition_response, name: 'GetEditPredictionTypeDefinitionResponse', priority: .background }
		}
		.m_get_document_highlights {
			MessageDescriptor{ kind: .m_get_document_highlights, name: 'GetDocumentHighlights', priority: .background, response: MessageKind.m_get_document_highlights_response, entity: .project }
		}
		.m_get_document_highlights_response {
			MessageDescriptor{ kind: .m_get_document_highlights_response, name: 'GetDocumentHighlightsResponse', priority: .background }
		}
		.m_get_document_symbols {
			MessageDescriptor{ kind: .m_get_document_symbols, name: 'GetDocumentSymbols', priority: .background, response: MessageKind.m_get_document_symbols_response, entity: .project, lsp_request: true, lsp_response: MessageKind.m_get_document_symbols_response, stop_previous_requests: true, requires_write: false }
		}
		.m_get_document_symbols_response {
			MessageDescriptor{ kind: .m_get_document_symbols_response, name: 'GetDocumentSymbolsResponse', priority: .background }
		}
		.m_get_hover {
			MessageDescriptor{ kind: .m_get_hover, name: 'GetHover', priority: .background, response: MessageKind.m_get_hover_response, entity: .project, lsp_request: true, lsp_response: MessageKind.m_get_hover_response, stop_previous_requests: true, requires_write: false }
		}
		.m_get_hover_response {
			MessageDescriptor{ kind: .m_get_hover_response, name: 'GetHoverResponse', priority: .background }
		}
		.m_get_notifications {
			MessageDescriptor{ kind: .m_get_notifications, name: 'GetNotifications', priority: .foreground, response: MessageKind.m_get_notifications_response }
		}
		.m_get_notifications_response {
			MessageDescriptor{ kind: .m_get_notifications_response, name: 'GetNotificationsResponse', priority: .foreground }
		}
		.m_get_crash_files {
			MessageDescriptor{ kind: .m_get_crash_files, name: 'GetCrashFiles', priority: .background, response: MessageKind.m_get_crash_files_response }
		}
		.m_get_crash_files_response {
			MessageDescriptor{ kind: .m_get_crash_files_response, name: 'GetCrashFilesResponse', priority: .background }
		}
		.m_get_file_permalink {
			MessageDescriptor{ kind: .m_get_file_permalink, name: 'GetFilePermalink', priority: .foreground, response: MessageKind.m_get_file_permalink_response, entity: .project }
		}
		.m_get_file_permalink_response {
			MessageDescriptor{ kind: .m_get_file_permalink_response, name: 'GetFilePermalinkResponse', priority: .foreground }
		}
		.m_get_path_metadata {
			MessageDescriptor{ kind: .m_get_path_metadata, name: 'GetPathMetadata', priority: .background, response: MessageKind.m_get_path_metadata_response, entity: .project }
		}
		.m_get_path_metadata_response {
			MessageDescriptor{ kind: .m_get_path_metadata_response, name: 'GetPathMetadataResponse', priority: .background }
		}
		.m_get_permalink_to_line {
			MessageDescriptor{ kind: .m_get_permalink_to_line, name: 'GetPermalinkToLine', priority: .foreground, response: MessageKind.m_get_permalink_to_line_response, entity: .project }
		}
		.m_get_processes {
			MessageDescriptor{ kind: .m_get_processes, name: 'GetProcesses', priority: .background, response: MessageKind.m_get_processes_response, entity: .project }
		}
		.m_get_processes_response {
			MessageDescriptor{ kind: .m_get_processes_response, name: 'GetProcessesResponse', priority: .background }
		}
		.m_get_permalink_to_line_response {
			MessageDescriptor{ kind: .m_get_permalink_to_line_response, name: 'GetPermalinkToLineResponse', priority: .foreground }
		}
		.m_get_project_symbols {
			MessageDescriptor{ kind: .m_get_project_symbols, name: 'GetProjectSymbols', priority: .background, response: MessageKind.m_get_project_symbols_response, entity: .project }
		}
		.m_get_project_symbols_response {
			MessageDescriptor{ kind: .m_get_project_symbols_response, name: 'GetProjectSymbolsResponse', priority: .background }
		}
		.m_get_references {
			MessageDescriptor{ kind: .m_get_references, name: 'GetReferences', priority: .background, response: MessageKind.m_get_references_response, entity: .project, lsp_request: true, lsp_response: MessageKind.m_get_references_response, stop_previous_requests: true, requires_write: false }
		}
		.m_get_references_response {
			MessageDescriptor{ kind: .m_get_references_response, name: 'GetReferencesResponse', priority: .background }
		}
		.m_get_signature_help {
			MessageDescriptor{ kind: .m_get_signature_help, name: 'GetSignatureHelp', priority: .background, response: MessageKind.m_get_signature_help_response, entity: .project, lsp_request: true, lsp_response: MessageKind.m_get_signature_help_response, stop_previous_requests: true, requires_write: false }
		}
		.m_get_signature_help_response {
			MessageDescriptor{ kind: .m_get_signature_help_response, name: 'GetSignatureHelpResponse', priority: .background }
		}
		.m_get_terminal_shell {
			MessageDescriptor{ kind: .m_get_terminal_shell, name: 'GetTerminalShell', priority: .background, response: MessageKind.m_get_terminal_shell_response, entity: .project }
		}
		.m_get_terminal_shell_response {
			MessageDescriptor{ kind: .m_get_terminal_shell_response, name: 'GetTerminalShellResponse', priority: .background }
		}
		.m_get_global_skills {
			MessageDescriptor{ kind: .m_get_global_skills, name: 'GetGlobalSkills', priority: .background, response: MessageKind.m_get_global_skills_response, entity: .project }
		}
		.m_get_global_skills_response {
			MessageDescriptor{ kind: .m_get_global_skills_response, name: 'GetGlobalSkillsResponse', priority: .background }
		}
		.m_global_skills_changed {
			MessageDescriptor{ kind: .m_global_skills_changed, name: 'GlobalSkillsChanged', priority: .background, entity: .project }
		}
		.m_create_global_skill {
			MessageDescriptor{ kind: .m_create_global_skill, name: 'CreateGlobalSkill', priority: .background, response: MessageKind.m_create_global_skill_response, entity: .project }
		}
		.m_create_global_skill_response {
			MessageDescriptor{ kind: .m_create_global_skill_response, name: 'CreateGlobalSkillResponse', priority: .background }
		}
		.m_trash_global_skill {
			MessageDescriptor{ kind: .m_trash_global_skill, name: 'TrashGlobalSkill', priority: .background, response: MessageKind.m_ack, entity: .project }
		}
		.m_resolve_global_skill_path {
			MessageDescriptor{ kind: .m_resolve_global_skill_path, name: 'ResolveGlobalSkillPath', priority: .background, response: MessageKind.m_resolve_global_skill_path_response, entity: .project }
		}
		.m_resolve_global_skill_path_response {
			MessageDescriptor{ kind: .m_resolve_global_skill_path_response, name: 'ResolveGlobalSkillPathResponse', priority: .background }
		}
		.m_apply_global_skill_file_operation {
			MessageDescriptor{ kind: .m_apply_global_skill_file_operation, name: 'ApplyGlobalSkillFileOperation', priority: .background, response: MessageKind.m_ack, entity: .project }
		}
		.m_get_type_definition {
			MessageDescriptor{ kind: .m_get_type_definition, name: 'GetTypeDefinition', priority: .background, response: MessageKind.m_get_type_definition_response, entity: .project, lsp_request: true, lsp_response: MessageKind.m_get_type_definition_response, stop_previous_requests: true, requires_write: false }
		}
		.m_get_type_definition_response {
			MessageDescriptor{ kind: .m_get_type_definition_response, name: 'GetTypeDefinitionResponse', priority: .background }
		}
		.m_get_implementation {
			MessageDescriptor{ kind: .m_get_implementation, name: 'GetImplementation', priority: .background, response: MessageKind.m_get_implementation_response, entity: .project, lsp_request: true, lsp_response: MessageKind.m_get_implementation_response, stop_previous_requests: true, requires_write: false }
		}
		.m_get_implementation_response {
			MessageDescriptor{ kind: .m_get_implementation_response, name: 'GetImplementationResponse', priority: .background }
		}
		.m_get_incoming_calls {
			MessageDescriptor{ kind: .m_get_incoming_calls, name: 'GetIncomingCalls', priority: .background, response: MessageKind.m_get_incoming_calls_response, lsp_request: true, lsp_response: MessageKind.m_get_incoming_calls_response, stop_previous_requests: true, requires_write: false }
		}
		.m_get_incoming_calls_response {
			MessageDescriptor{ kind: .m_get_incoming_calls_response, name: 'GetIncomingCallsResponse', priority: .background }
		}
		.m_get_outgoing_calls {
			MessageDescriptor{ kind: .m_get_outgoing_calls, name: 'GetOutgoingCalls', priority: .background, response: MessageKind.m_get_outgoing_calls_response, lsp_request: true, lsp_response: MessageKind.m_get_outgoing_calls_response, stop_previous_requests: true, requires_write: false }
		}
		.m_get_outgoing_calls_response {
			MessageDescriptor{ kind: .m_get_outgoing_calls_response, name: 'GetOutgoingCallsResponse', priority: .background }
		}
		.m_open_unstaged_diff {
			MessageDescriptor{ kind: .m_open_unstaged_diff, name: 'OpenUnstagedDiff', priority: .foreground, response: MessageKind.m_open_unstaged_diff_response, entity: .project }
		}
		.m_open_unstaged_diff_response {
			MessageDescriptor{ kind: .m_open_unstaged_diff_response, name: 'OpenUnstagedDiffResponse', priority: .foreground }
		}
		.m_open_uncommitted_diff {
			MessageDescriptor{ kind: .m_open_uncommitted_diff, name: 'OpenUncommittedDiff', priority: .foreground, response: MessageKind.m_open_uncommitted_diff_response, entity: .project }
		}
		.m_open_uncommitted_diff_response {
			MessageDescriptor{ kind: .m_open_uncommitted_diff_response, name: 'OpenUncommittedDiffResponse', priority: .foreground }
		}
		.m_get_users {
			MessageDescriptor{ kind: .m_get_users, name: 'GetUsers', priority: .foreground, response: MessageKind.m_users_response }
		}
		.m_git_get_branches {
			MessageDescriptor{ kind: .m_git_get_branches, name: 'GitGetBranches', priority: .background, response: MessageKind.m_git_branches_response, entity: .project }
		}
		.m_git_branches_response {
			MessageDescriptor{ kind: .m_git_branches_response, name: 'GitBranchesResponse', priority: .background }
		}
		.m_hello { MessageDescriptor{ kind: .m_hello, name: 'Hello', priority: .foreground } }
		.m_hide_toast {
			MessageDescriptor{ kind: .m_hide_toast, name: 'HideToast', priority: .background, entity: .project }
		}
		.m_incoming_call {
			MessageDescriptor{ kind: .m_incoming_call, name: 'IncomingCall', priority: .foreground, response: MessageKind.m_ack }
		}
		.m_inlay_hints {
			MessageDescriptor{ kind: .m_inlay_hints, name: 'InlayHints', priority: .background, response: MessageKind.m_inlay_hints_response, entity: .project, lsp_request: true, lsp_response: MessageKind.m_inlay_hints_response, stop_previous_requests: false, requires_write: false }
		}
		.m_inlay_hints_response {
			MessageDescriptor{ kind: .m_inlay_hints_response, name: 'InlayHintsResponse', priority: .background }
		}
		.m_semantic_tokens {
			MessageDescriptor{ kind: .m_semantic_tokens, name: 'SemanticTokens', priority: .background, response: MessageKind.m_semantic_tokens_response, entity: .project, lsp_request: true, lsp_response: MessageKind.m_semantic_tokens_response, stop_previous_requests: true, requires_write: false }
		}
		.m_semantic_tokens_response {
			MessageDescriptor{ kind: .m_semantic_tokens_response, name: 'SemanticTokensResponse', priority: .background }
		}
		.m_install_extension {
			MessageDescriptor{ kind: .m_install_extension, name: 'InstallExtension', priority: .background, response: MessageKind.m_ack }
		}
		.m_invite_channel_member {
			MessageDescriptor{ kind: .m_invite_channel_member, name: 'InviteChannelMember', priority: .foreground, response: MessageKind.m_ack }
		}
		.m_join_channel {
			MessageDescriptor{ kind: .m_join_channel, name: 'JoinChannel', priority: .foreground, response: MessageKind.m_join_room_response }
		}
		.m_join_channel_buffer {
			MessageDescriptor{ kind: .m_join_channel_buffer, name: 'JoinChannelBuffer', priority: .foreground, response: MessageKind.m_join_channel_buffer_response }
		}
		.m_join_channel_buffer_response {
			MessageDescriptor{ kind: .m_join_channel_buffer_response, name: 'JoinChannelBufferResponse', priority: .foreground }
		}
		.m_join_channel_chat {
			MessageDescriptor{ kind: .m_join_channel_chat, name: 'JoinChannelChat', priority: .foreground, response: MessageKind.m_join_channel_chat_response }
		}
		.m_join_channel_chat_response {
			MessageDescriptor{ kind: .m_join_channel_chat_response, name: 'JoinChannelChatResponse', priority: .foreground }
		}
		.m_join_project {
			MessageDescriptor{ kind: .m_join_project, name: 'JoinProject', priority: .foreground, response: MessageKind.m_join_project_response, entity: .project }
		}
		.m_join_project_response {
			MessageDescriptor{ kind: .m_join_project_response, name: 'JoinProjectResponse', priority: .foreground }
		}
		.m_join_room {
			MessageDescriptor{ kind: .m_join_room, name: 'JoinRoom', priority: .foreground, response: MessageKind.m_join_room_response }
		}
		.m_join_room_response {
			MessageDescriptor{ kind: .m_join_room_response, name: 'JoinRoomResponse', priority: .foreground }
		}
		.m_language_server_log {
			MessageDescriptor{ kind: .m_language_server_log, name: 'LanguageServerLog', priority: .foreground, entity: .project }
		}
		.m_language_server_prompt_request {
			MessageDescriptor{ kind: .m_language_server_prompt_request, name: 'LanguageServerPromptRequest', priority: .foreground, response: MessageKind.m_language_server_prompt_response, entity: .project }
		}
		.m_language_server_prompt_response {
			MessageDescriptor{ kind: .m_language_server_prompt_response, name: 'LanguageServerPromptResponse', priority: .foreground }
		}
		.m_language_server_show_document_request {
			MessageDescriptor{ kind: .m_language_server_show_document_request, name: 'LanguageServerShowDocumentRequest', priority: .background, response: MessageKind.m_ack, entity: .project }
		}
		.m_leave_channel_buffer {
			MessageDescriptor{ kind: .m_leave_channel_buffer, name: 'LeaveChannelBuffer', priority: .background, response: MessageKind.m_ack }
		}
		.m_leave_channel_chat {
			MessageDescriptor{ kind: .m_leave_channel_chat, name: 'LeaveChannelChat', priority: .foreground }
		}
		.m_leave_project {
			MessageDescriptor{ kind: .m_leave_project, name: 'LeaveProject', priority: .foreground, entity: .project }
		}
		.m_leave_room {
			MessageDescriptor{ kind: .m_leave_room, name: 'LeaveRoom', priority: .foreground, response: MessageKind.m_ack }
		}
		.m_linked_editing_range {
			MessageDescriptor{ kind: .m_linked_editing_range, name: 'LinkedEditingRange', priority: .background, response: MessageKind.m_linked_editing_range_response, entity: .project }
		}
		.m_linked_editing_range_response {
			MessageDescriptor{ kind: .m_linked_editing_range_response, name: 'LinkedEditingRangeResponse', priority: .background }
		}
		.m_list_remote_directory {
			MessageDescriptor{ kind: .m_list_remote_directory, name: 'ListRemoteDirectory', priority: .background, response: MessageKind.m_list_remote_directory_response }
		}
		.m_list_remote_directory_response {
			MessageDescriptor{ kind: .m_list_remote_directory_response, name: 'ListRemoteDirectoryResponse', priority: .background }
		}
		.m_list_toolchains {
			MessageDescriptor{ kind: .m_list_toolchains, name: 'ListToolchains', priority: .foreground, response: MessageKind.m_list_toolchains_response, entity: .project }
		}
		.m_list_toolchains_response {
			MessageDescriptor{ kind: .m_list_toolchains_response, name: 'ListToolchainsResponse', priority: .foreground }
		}
		.m_load_commit_diff {
			MessageDescriptor{ kind: .m_load_commit_diff, name: 'LoadCommitDiff', priority: .foreground, response: MessageKind.m_load_commit_diff_response, entity: .project }
		}
		.m_load_commit_diff_response {
			MessageDescriptor{ kind: .m_load_commit_diff_response, name: 'LoadCommitDiffResponse', priority: .foreground }
		}
		.m_lsp_ext_expand_macro {
			MessageDescriptor{ kind: .m_lsp_ext_expand_macro, name: 'LspExtExpandMacro', priority: .background, response: MessageKind.m_lsp_ext_expand_macro_response, entity: .project }
		}
		.m_lsp_ext_expand_macro_response {
			MessageDescriptor{ kind: .m_lsp_ext_expand_macro_response, name: 'LspExtExpandMacroResponse', priority: .background }
		}
		.m_lsp_ext_expand_abbreviation {
			MessageDescriptor{ kind: .m_lsp_ext_expand_abbreviation, name: 'LspExtExpandAbbreviation', priority: .background, response: MessageKind.m_lsp_ext_expand_abbreviation_response, entity: .project }
		}
		.m_lsp_ext_expand_abbreviation_response {
			MessageDescriptor{ kind: .m_lsp_ext_expand_abbreviation_response, name: 'LspExtExpandAbbreviationResponse', priority: .background }
		}
		.m_lsp_ext_open_docs {
			MessageDescriptor{ kind: .m_lsp_ext_open_docs, name: 'LspExtOpenDocs', priority: .background, response: MessageKind.m_lsp_ext_open_docs_response, entity: .project }
		}
		.m_lsp_ext_open_docs_response {
			MessageDescriptor{ kind: .m_lsp_ext_open_docs_response, name: 'LspExtOpenDocsResponse', priority: .background }
		}
		.m_lsp_ext_runnables {
			MessageDescriptor{ kind: .m_lsp_ext_runnables, name: 'LspExtRunnables', priority: .background, response: MessageKind.m_lsp_ext_runnables_response, entity: .project }
		}
		.m_lsp_ext_runnables_response {
			MessageDescriptor{ kind: .m_lsp_ext_runnables_response, name: 'LspExtRunnablesResponse', priority: .background }
		}
		.m_lsp_ext_switch_source_header {
			MessageDescriptor{ kind: .m_lsp_ext_switch_source_header, name: 'LspExtSwitchSourceHeader', priority: .background, response: MessageKind.m_lsp_ext_switch_source_header_response, entity: .project }
		}
		.m_lsp_ext_switch_source_header_response {
			MessageDescriptor{ kind: .m_lsp_ext_switch_source_header_response, name: 'LspExtSwitchSourceHeaderResponse', priority: .background }
		}
		.m_lsp_ext_go_to_parent_module {
			MessageDescriptor{ kind: .m_lsp_ext_go_to_parent_module, name: 'LspExtGoToParentModule', priority: .background, response: MessageKind.m_lsp_ext_go_to_parent_module_response, entity: .project }
		}
		.m_lsp_ext_go_to_parent_module_response {
			MessageDescriptor{ kind: .m_lsp_ext_go_to_parent_module_response, name: 'LspExtGoToParentModuleResponse', priority: .background }
		}
		.m_execute_lsp_command {
			MessageDescriptor{ kind: .m_execute_lsp_command, name: 'ExecuteLspCommand', priority: .background, response: MessageKind.m_execute_lsp_command_response, entity: .project }
		}
		.m_execute_lsp_command_response {
			MessageDescriptor{ kind: .m_execute_lsp_command_response, name: 'ExecuteLspCommandResponse', priority: .background }
		}
		.m_lsp_ext_cancel_flycheck {
			MessageDescriptor{ kind: .m_lsp_ext_cancel_flycheck, name: 'LspExtCancelFlycheck', priority: .background, response: MessageKind.m_ack, entity: .project }
		}
		.m_lsp_ext_run_flycheck {
			MessageDescriptor{ kind: .m_lsp_ext_run_flycheck, name: 'LspExtRunFlycheck', priority: .background, response: MessageKind.m_ack, entity: .project }
		}
		.m_lsp_ext_clear_flycheck {
			MessageDescriptor{ kind: .m_lsp_ext_clear_flycheck, name: 'LspExtClearFlycheck', priority: .background, response: MessageKind.m_ack, entity: .project }
		}
		.m_mark_notification_read {
			MessageDescriptor{ kind: .m_mark_notification_read, name: 'MarkNotificationRead', priority: .foreground, response: MessageKind.m_ack }
		}
		.m_move_channel {
			MessageDescriptor{ kind: .m_move_channel, name: 'MoveChannel', priority: .foreground, response: MessageKind.m_ack }
		}
		.m_reorder_channel {
			MessageDescriptor{ kind: .m_reorder_channel, name: 'ReorderChannel', priority: .foreground, response: MessageKind.m_ack }
		}
		.m_lsp_query {
			MessageDescriptor{ kind: .m_lsp_query, name: 'LspQuery', priority: .background, response: MessageKind.m_ack, entity: .project }
		}
		.m_lsp_query_response {
			MessageDescriptor{ kind: .m_lsp_query_response, name: 'LspQueryResponse', priority: .background, response: MessageKind.m_ack, entity: .project }
		}
		.m_on_type_formatting {
			MessageDescriptor{ kind: .m_on_type_formatting, name: 'OnTypeFormatting', priority: .background, response: MessageKind.m_on_type_formatting_response, entity: .project }
		}
		.m_on_type_formatting_response {
			MessageDescriptor{ kind: .m_on_type_formatting_response, name: 'OnTypeFormattingResponse', priority: .background }
		}
		.m_open_buffer_by_id {
			MessageDescriptor{ kind: .m_open_buffer_by_id, name: 'OpenBufferById', priority: .background, response: MessageKind.m_open_buffer_response, entity: .project }
		}
		.m_open_buffer_by_path {
			MessageDescriptor{ kind: .m_open_buffer_by_path, name: 'OpenBufferByPath', priority: .background, response: MessageKind.m_open_buffer_response, entity: .project }
		}
		.m_open_image_by_path {
			MessageDescriptor{ kind: .m_open_image_by_path, name: 'OpenImageByPath', priority: .background, response: MessageKind.m_open_image_response, entity: .project }
		}
		.m_open_buffer_for_symbol {
			MessageDescriptor{ kind: .m_open_buffer_for_symbol, name: 'OpenBufferForSymbol', priority: .background, response: MessageKind.m_open_buffer_for_symbol_response, entity: .project }
		}
		.m_open_buffer_for_symbol_response {
			MessageDescriptor{ kind: .m_open_buffer_for_symbol_response, name: 'OpenBufferForSymbolResponse', priority: .background }
		}
		.m_open_buffer_response {
			MessageDescriptor{ kind: .m_open_buffer_response, name: 'OpenBufferResponse', priority: .background }
		}
		.m_open_image_response {
			MessageDescriptor{ kind: .m_open_image_response, name: 'OpenImageResponse', priority: .background }
		}
		.m_open_commit_message_buffer {
			MessageDescriptor{ kind: .m_open_commit_message_buffer, name: 'OpenCommitMessageBuffer', priority: .background, response: MessageKind.m_open_buffer_response, entity: .project }
		}
		.m_open_new_buffer {
			MessageDescriptor{ kind: .m_open_new_buffer, name: 'OpenNewBuffer', priority: .foreground, response: MessageKind.m_open_buffer_response, entity: .project }
		}
		.m_open_server_settings {
			MessageDescriptor{ kind: .m_open_server_settings, name: 'OpenServerSettings', priority: .foreground, response: MessageKind.m_open_buffer_response, entity: .project }
		}
		.m_perform_rename {
			MessageDescriptor{ kind: .m_perform_rename, name: 'PerformRename', priority: .background, response: MessageKind.m_perform_rename_response, entity: .project }
		}
		.m_perform_rename_response {
			MessageDescriptor{ kind: .m_perform_rename_response, name: 'PerformRenameResponse', priority: .background }
		}
		.m_ping {
			MessageDescriptor{ kind: .m_ping, name: 'Ping', priority: .foreground, response: MessageKind.m_ack }
		}
		.m_prepare_call_hierarchy {
			MessageDescriptor{ kind: .m_prepare_call_hierarchy, name: 'PrepareCallHierarchy', priority: .background, response: MessageKind.m_prepare_call_hierarchy_response, lsp_request: true, lsp_response: MessageKind.m_prepare_call_hierarchy_response, stop_previous_requests: true, requires_write: false }
		}
		.m_prepare_call_hierarchy_response {
			MessageDescriptor{ kind: .m_prepare_call_hierarchy_response, name: 'PrepareCallHierarchyResponse', priority: .background }
		}
		.m_prepare_rename {
			MessageDescriptor{ kind: .m_prepare_rename, name: 'PrepareRename', priority: .background, response: MessageKind.m_prepare_rename_response, entity: .project }
		}
		.m_prepare_rename_response {
			MessageDescriptor{ kind: .m_prepare_rename_response, name: 'PrepareRenameResponse', priority: .background }
		}
		.m_project_entry_response {
			MessageDescriptor{ kind: .m_project_entry_response, name: 'ProjectEntryResponse', priority: .foreground }
		}
		.m_refresh_inlay_hints {
			MessageDescriptor{ kind: .m_refresh_inlay_hints, name: 'RefreshInlayHints', priority: .background, response: MessageKind.m_ack, entity: .project }
		}
		.m_refresh_semantic_tokens {
			MessageDescriptor{ kind: .m_refresh_semantic_tokens, name: 'RefreshSemanticTokens', priority: .background, response: MessageKind.m_ack, entity: .project }
		}
		.m_refresh_document_colors {
			MessageDescriptor{ kind: .m_refresh_document_colors, name: 'RefreshDocumentColors', priority: .background, response: MessageKind.m_ack, entity: .project }
		}
		.m_refresh_document_links {
			MessageDescriptor{ kind: .m_refresh_document_links, name: 'RefreshDocumentLinks', priority: .background, response: MessageKind.m_ack, entity: .project }
		}
		.m_refresh_document_highlights {
			MessageDescriptor{ kind: .m_refresh_document_highlights, name: 'RefreshDocumentHighlights', priority: .background, response: MessageKind.m_ack, entity: .project }
		}
		.m_refresh_folding_ranges {
			MessageDescriptor{ kind: .m_refresh_folding_ranges, name: 'RefreshFoldingRanges', priority: .background, response: MessageKind.m_ack, entity: .project }
		}
		.m_refresh_document_symbols {
			MessageDescriptor{ kind: .m_refresh_document_symbols, name: 'RefreshDocumentSymbols', priority: .background, response: MessageKind.m_ack, entity: .project }
		}
		.m_register_buffer_with_language_servers {
			MessageDescriptor{ kind: .m_register_buffer_with_language_servers, name: 'RegisterBufferWithLanguageServers', priority: .background, response: MessageKind.m_ack, entity: .project }
		}
		.m_rejoin_channel_buffers {
			MessageDescriptor{ kind: .m_rejoin_channel_buffers, name: 'RejoinChannelBuffers', priority: .foreground, response: MessageKind.m_rejoin_channel_buffers_response }
		}
		.m_rejoin_channel_buffers_response {
			MessageDescriptor{ kind: .m_rejoin_channel_buffers_response, name: 'RejoinChannelBuffersResponse', priority: .foreground }
		}
		.m_rejoin_remote_projects {
			MessageDescriptor{ kind: .m_rejoin_remote_projects, name: 'RejoinRemoteProjects', priority: .foreground, response: MessageKind.m_rejoin_remote_projects_response }
		}
		.m_rejoin_remote_projects_response {
			MessageDescriptor{ kind: .m_rejoin_remote_projects_response, name: 'RejoinRemoteProjectsResponse', priority: .foreground }
		}
		.m_rejoin_room {
			MessageDescriptor{ kind: .m_rejoin_room, name: 'RejoinRoom', priority: .foreground, response: MessageKind.m_rejoin_room_response }
		}
		.m_rejoin_room_response {
			MessageDescriptor{ kind: .m_rejoin_room_response, name: 'RejoinRoomResponse', priority: .foreground }
		}
		.m_reload_buffers {
			MessageDescriptor{ kind: .m_reload_buffers, name: 'ReloadBuffers', priority: .foreground, response: MessageKind.m_reload_buffers_response, entity: .project }
		}
		.m_reload_buffers_response {
			MessageDescriptor{ kind: .m_reload_buffers_response, name: 'ReloadBuffersResponse', priority: .foreground }
		}
		.m_remove_channel_member {
			MessageDescriptor{ kind: .m_remove_channel_member, name: 'RemoveChannelMember', priority: .foreground, response: MessageKind.m_ack }
		}
		.m_remove_channel_message {
			MessageDescriptor{ kind: .m_remove_channel_message, name: 'RemoveChannelMessage', priority: .foreground, response: MessageKind.m_ack, entity: .channel }
		}
		.m_remove_contact {
			MessageDescriptor{ kind: .m_remove_contact, name: 'RemoveContact', priority: .foreground, response: MessageKind.m_ack }
		}
		.m_remove_project_collaborator {
			MessageDescriptor{ kind: .m_remove_project_collaborator, name: 'RemoveProjectCollaborator', priority: .foreground, entity: .project }
		}
		.m_remove_worktree {
			MessageDescriptor{ kind: .m_remove_worktree, name: 'RemoveWorktree', priority: .foreground, response: MessageKind.m_ack }
		}
		.m_rename_channel {
			MessageDescriptor{ kind: .m_rename_channel, name: 'RenameChannel', priority: .foreground, response: MessageKind.m_rename_channel_response }
		}
		.m_rename_channel_response {
			MessageDescriptor{ kind: .m_rename_channel_response, name: 'RenameChannelResponse', priority: .foreground }
		}
		.m_rename_project_entry {
			MessageDescriptor{ kind: .m_rename_project_entry, name: 'RenameProjectEntry', priority: .foreground, response: MessageKind.m_project_entry_response, entity: .project }
		}
		.m_request_contact {
			MessageDescriptor{ kind: .m_request_contact, name: 'RequestContact', priority: .foreground, response: MessageKind.m_ack }
		}
		.m_resolve_completion_documentation {
			MessageDescriptor{ kind: .m_resolve_completion_documentation, name: 'ResolveCompletionDocumentation', priority: .background, response: MessageKind.m_resolve_completion_documentation_response, entity: .project }
		}
		.m_resolve_completion_documentation_response {
			MessageDescriptor{ kind: .m_resolve_completion_documentation_response, name: 'ResolveCompletionDocumentationResponse', priority: .background }
		}
		.m_resolve_inlay_hint {
			MessageDescriptor{ kind: .m_resolve_inlay_hint, name: 'ResolveInlayHint', priority: .background, response: MessageKind.m_resolve_inlay_hint_response, entity: .project }
		}
		.m_resolve_inlay_hint_response {
			MessageDescriptor{ kind: .m_resolve_inlay_hint_response, name: 'ResolveInlayHintResponse', priority: .background }
		}
		.m_get_document_color {
			MessageDescriptor{ kind: .m_get_document_color, name: 'GetDocumentColor', priority: .background, response: MessageKind.m_get_document_color_response, entity: .project, lsp_request: true, lsp_response: MessageKind.m_get_document_color_response, stop_previous_requests: true, requires_write: false }
		}
		.m_get_document_color_response {
			MessageDescriptor{ kind: .m_get_document_color_response, name: 'GetDocumentColorResponse', priority: .background }
		}
		.m_get_color_presentation {
			MessageDescriptor{ kind: .m_get_color_presentation, name: 'GetColorPresentation', priority: .background, response: MessageKind.m_get_color_presentation_response, entity: .project }
		}
		.m_get_color_presentation_response {
			MessageDescriptor{ kind: .m_get_color_presentation_response, name: 'GetColorPresentationResponse', priority: .background }
		}
		.m_get_document_links {
			MessageDescriptor{ kind: .m_get_document_links, name: 'GetDocumentLinks', priority: .background, response: MessageKind.m_get_document_links_response, entity: .project, lsp_request: true, lsp_response: MessageKind.m_get_document_links_response, stop_previous_requests: true, requires_write: false }
		}
		.m_get_document_links_response {
			MessageDescriptor{ kind: .m_get_document_links_response, name: 'GetDocumentLinksResponse', priority: .background }
		}
		.m_resolve_document_link {
			MessageDescriptor{ kind: .m_resolve_document_link, name: 'ResolveDocumentLink', priority: .background, response: MessageKind.m_resolve_document_link_response, entity: .project }
		}
		.m_resolve_document_link_response {
			MessageDescriptor{ kind: .m_resolve_document_link_response, name: 'ResolveDocumentLinkResponse', priority: .background }
		}
		.m_get_folding_ranges {
			MessageDescriptor{ kind: .m_get_folding_ranges, name: 'GetFoldingRanges', priority: .background, response: MessageKind.m_get_folding_ranges_response, entity: .project, lsp_request: true, lsp_response: MessageKind.m_get_folding_ranges_response, stop_previous_requests: true, requires_write: false }
		}
		.m_get_folding_ranges_response {
			MessageDescriptor{ kind: .m_get_folding_ranges_response, name: 'GetFoldingRangesResponse', priority: .background }
		}
		.m_refresh_code_lens {
			MessageDescriptor{ kind: .m_refresh_code_lens, name: 'RefreshCodeLens', priority: .background, response: MessageKind.m_ack, entity: .project }
		}
		.m_get_code_lens {
			MessageDescriptor{ kind: .m_get_code_lens, name: 'GetCodeLens', priority: .background, response: MessageKind.m_get_code_lens_response, entity: .project, lsp_request: true, lsp_response: MessageKind.m_get_code_lens_response, stop_previous_requests: true, requires_write: true }
		}
		.m_get_code_lens_response {
			MessageDescriptor{ kind: .m_get_code_lens_response, name: 'GetCodeLensResponse', priority: .background }
		}
		.m_resolve_code_action {
			MessageDescriptor{ kind: .m_resolve_code_action, name: 'ResolveCodeAction', priority: .background, response: MessageKind.m_resolve_code_action_response, entity: .project }
		}
		.m_resolve_code_action_response {
			MessageDescriptor{ kind: .m_resolve_code_action_response, name: 'ResolveCodeActionResponse', priority: .background }
		}
		.m_respond_to_channel_invite {
			MessageDescriptor{ kind: .m_respond_to_channel_invite, name: 'RespondToChannelInvite', priority: .foreground, response: MessageKind.m_ack }
		}
		.m_respond_to_contact_request {
			MessageDescriptor{ kind: .m_respond_to_contact_request, name: 'RespondToContactRequest', priority: .foreground, response: MessageKind.m_ack }
		}
		.m_restart_language_servers {
			MessageDescriptor{ kind: .m_restart_language_servers, name: 'RestartLanguageServers', priority: .foreground, response: MessageKind.m_ack, entity: .project }
		}
		.m_stop_language_servers {
			MessageDescriptor{ kind: .m_stop_language_servers, name: 'StopLanguageServers', priority: .background, response: MessageKind.m_ack, entity: .project }
		}
		.m_room_updated {
			MessageDescriptor{ kind: .m_room_updated, name: 'RoomUpdated', priority: .foreground }
		}
		.m_save_buffer {
			MessageDescriptor{ kind: .m_save_buffer, name: 'SaveBuffer', priority: .foreground, response: MessageKind.m_buffer_saved, entity: .project }
		}
		.m_send_channel_message {
			MessageDescriptor{ kind: .m_send_channel_message, name: 'SendChannelMessage', priority: .background, response: MessageKind.m_send_channel_message_response }
		}
		.m_send_channel_message_response {
			MessageDescriptor{ kind: .m_send_channel_message_response, name: 'SendChannelMessageResponse', priority: .background }
		}
		.m_set_channel_member_role {
			MessageDescriptor{ kind: .m_set_channel_member_role, name: 'SetChannelMemberRole', priority: .foreground, response: MessageKind.m_ack }
		}
		.m_set_channel_visibility {
			MessageDescriptor{ kind: .m_set_channel_visibility, name: 'SetChannelVisibility', priority: .foreground, response: MessageKind.m_ack }
		}
		.m_set_room_participant_role {
			MessageDescriptor{ kind: .m_set_room_participant_role, name: 'SetRoomParticipantRole', priority: .foreground, response: MessageKind.m_ack }
		}
		.m_share_project {
			MessageDescriptor{ kind: .m_share_project, name: 'ShareProject', priority: .foreground, response: MessageKind.m_share_project_response }
		}
		.m_share_project_response {
			MessageDescriptor{ kind: .m_share_project_response, name: 'ShareProjectResponse', priority: .foreground }
		}
		.m_show_contacts {
			MessageDescriptor{ kind: .m_show_contacts, name: 'ShowContacts', priority: .foreground }
		}
		.m_shutdown_remote_server {
			MessageDescriptor{ kind: .m_shutdown_remote_server, name: 'ShutdownRemoteServer', priority: .foreground, response: MessageKind.m_ack }
		}
		.m_stage {
			MessageDescriptor{ kind: .m_stage, name: 'Stage', priority: .background, response: MessageKind.m_ack, entity: .project }
		}
		.m_start_language_server {
			MessageDescriptor{ kind: .m_start_language_server, name: 'StartLanguageServer', priority: .foreground, entity: .project }
		}
		.m_subscribe_to_channels {
			MessageDescriptor{ kind: .m_subscribe_to_channels, name: 'SubscribeToChannels', priority: .foreground }
		}
		.m_sync_extensions {
			MessageDescriptor{ kind: .m_sync_extensions, name: 'SyncExtensions', priority: .background, response: MessageKind.m_sync_extensions_response }
		}
		.m_sync_extensions_response {
			MessageDescriptor{ kind: .m_sync_extensions_response, name: 'SyncExtensionsResponse', priority: .background }
		}
		.m_breakpoints_for_file {
			MessageDescriptor{ kind: .m_breakpoints_for_file, name: 'BreakpointsForFile', priority: .background, entity: .project }
		}
		.m_toggle_breakpoint {
			MessageDescriptor{ kind: .m_toggle_breakpoint, name: 'ToggleBreakpoint', priority: .foreground, response: MessageKind.m_ack, entity: .project }
		}
		.m_synchronize_buffers {
			MessageDescriptor{ kind: .m_synchronize_buffers, name: 'SynchronizeBuffers', priority: .foreground, response: MessageKind.m_synchronize_buffers_response, entity: .project }
		}
		.m_synchronize_buffers_response {
			MessageDescriptor{ kind: .m_synchronize_buffers_response, name: 'SynchronizeBuffersResponse', priority: .foreground }
		}
		.m_task_context {
			MessageDescriptor{ kind: .m_task_context, name: 'TaskContext', priority: .background }
		}
		.m_task_context_for_location {
			MessageDescriptor{ kind: .m_task_context_for_location, name: 'TaskContextForLocation', priority: .background, response: MessageKind.m_task_context, entity: .project }
		}
		.m_telemetry_event {
			MessageDescriptor{ kind: .m_telemetry_event, name: 'TelemetryEvent', priority: .background, entity: .project }
		}
		.m_test {
			MessageDescriptor{ kind: .m_test, name: 'Test', priority: .foreground, response: MessageKind.m_test }
		}
		.m_toast {
			MessageDescriptor{ kind: .m_toast, name: 'Toast', priority: .background, entity: .project }
		}
		.m_unfollow {
			MessageDescriptor{ kind: .m_unfollow, name: 'Unfollow', priority: .foreground }
		}
		.m_unshare_project {
			MessageDescriptor{ kind: .m_unshare_project, name: 'UnshareProject', priority: .foreground, entity: .project }
		}
		.m_unstage {
			MessageDescriptor{ kind: .m_unstage, name: 'Unstage', priority: .background, response: MessageKind.m_ack, entity: .project }
		}
		.m_stash {
			MessageDescriptor{ kind: .m_stash, name: 'Stash', priority: .background, response: MessageKind.m_ack, entity: .project }
		}
		.m_stash_pop {
			MessageDescriptor{ kind: .m_stash_pop, name: 'StashPop', priority: .background, response: MessageKind.m_ack, entity: .project }
		}
		.m_stash_apply {
			MessageDescriptor{ kind: .m_stash_apply, name: 'StashApply', priority: .background, response: MessageKind.m_ack, entity: .project }
		}
		.m_stash_drop {
			MessageDescriptor{ kind: .m_stash_drop, name: 'StashDrop', priority: .background, response: MessageKind.m_ack, entity: .project }
		}
		.m_update_buffer {
			MessageDescriptor{ kind: .m_update_buffer, name: 'UpdateBuffer', priority: .foreground, response: MessageKind.m_ack, entity: .project }
		}
		.m_update_buffer_file {
			MessageDescriptor{ kind: .m_update_buffer_file, name: 'UpdateBufferFile', priority: .foreground, entity: .project }
		}
		.m_update_channel_buffer {
			MessageDescriptor{ kind: .m_update_channel_buffer, name: 'UpdateChannelBuffer', priority: .foreground, entity: .channel }
		}
		.m_update_channel_buffer_collaborators {
			MessageDescriptor{ kind: .m_update_channel_buffer_collaborators, name: 'UpdateChannelBufferCollaborators', priority: .foreground, entity: .channel }
		}
		.m_update_channel_message {
			MessageDescriptor{ kind: .m_update_channel_message, name: 'UpdateChannelMessage', priority: .foreground, response: MessageKind.m_ack, entity: .channel }
		}
		.m_update_channels {
			MessageDescriptor{ kind: .m_update_channels, name: 'UpdateChannels', priority: .foreground }
		}
		.m_update_contacts {
			MessageDescriptor{ kind: .m_update_contacts, name: 'UpdateContacts', priority: .foreground }
		}
		.m_update_diagnostic_summary {
			MessageDescriptor{ kind: .m_update_diagnostic_summary, name: 'UpdateDiagnosticSummary', priority: .foreground, entity: .project }
		}
		.m_update_diff_bases {
			MessageDescriptor{ kind: .m_update_diff_bases, name: 'UpdateDiffBases', priority: .foreground, entity: .project }
		}
		.m_update_followers {
			MessageDescriptor{ kind: .m_update_followers, name: 'UpdateFollowers', priority: .foreground }
		}
		.m_update_git_branch {
			MessageDescriptor{ kind: .m_update_git_branch, name: 'UpdateGitBranch', priority: .background, response: MessageKind.m_ack, entity: .project }
		}
		.m_update_language_server {
			MessageDescriptor{ kind: .m_update_language_server, name: 'UpdateLanguageServer', priority: .foreground, entity: .project }
		}
		.m_update_notification {
			MessageDescriptor{ kind: .m_update_notification, name: 'UpdateNotification', priority: .foreground }
		}
		.m_update_participant_location {
			MessageDescriptor{ kind: .m_update_participant_location, name: 'UpdateParticipantLocation', priority: .foreground, response: MessageKind.m_ack }
		}
		.m_update_project {
			MessageDescriptor{ kind: .m_update_project, name: 'UpdateProject', priority: .foreground, response: MessageKind.m_ack, entity: .project }
		}
		.m_update_project_collaborator {
			MessageDescriptor{ kind: .m_update_project_collaborator, name: 'UpdateProjectCollaborator', priority: .foreground, entity: .project }
		}
		.m_update_user_channels {
			MessageDescriptor{ kind: .m_update_user_channels, name: 'UpdateUserChannels', priority: .foreground }
		}
		.m_update_worktree {
			MessageDescriptor{ kind: .m_update_worktree, name: 'UpdateWorktree', priority: .foreground, response: MessageKind.m_ack, entity: .project }
		}
		.m_update_worktree_settings {
			MessageDescriptor{ kind: .m_update_worktree_settings, name: 'UpdateWorktreeSettings', priority: .foreground, entity: .project }
		}
		.m_update_user_settings {
			MessageDescriptor{ kind: .m_update_user_settings, name: 'UpdateUserSettings', priority: .background, entity: .project }
		}
		.m_update_repository {
			MessageDescriptor{ kind: .m_update_repository, name: 'UpdateRepository', priority: .foreground, response: MessageKind.m_ack, entity: .project }
		}
		.m_remove_repository {
			MessageDescriptor{ kind: .m_remove_repository, name: 'RemoveRepository', priority: .foreground, response: MessageKind.m_ack, entity: .project }
		}
		.m_users_response {
			MessageDescriptor{ kind: .m_users_response, name: 'UsersResponse', priority: .foreground }
		}
		.m_git_reset {
			MessageDescriptor{ kind: .m_git_reset, name: 'GitReset', priority: .background, response: MessageKind.m_ack, entity: .project }
		}
		.m_git_delete_branch {
			MessageDescriptor{ kind: .m_git_delete_branch, name: 'GitDeleteBranch', priority: .background, response: MessageKind.m_ack, entity: .project }
		}
		.m_git_checkout_files {
			MessageDescriptor{ kind: .m_git_checkout_files, name: 'GitCheckoutFiles', priority: .background, response: MessageKind.m_ack, entity: .project }
		}
		.m_git_add_path_to_gitignore {
			MessageDescriptor{ kind: .m_git_add_path_to_gitignore, name: 'GitAddPathToGitignore', priority: .background, response: MessageKind.m_ack, entity: .project }
		}
		.m_git_add_path_to_git_info_exclude {
			MessageDescriptor{ kind: .m_git_add_path_to_git_info_exclude, name: 'GitAddPathToGitInfoExclude', priority: .background, response: MessageKind.m_ack, entity: .project }
		}
		.m_git_show {
			MessageDescriptor{ kind: .m_git_show, name: 'GitShow', priority: .background, response: MessageKind.m_git_commit_details, entity: .project }
		}
		.m_git_commit_details {
			MessageDescriptor{ kind: .m_git_commit_details, name: 'GitCommitDetails', priority: .background }
		}
		.m_git_create_archive_checkpoint {
			MessageDescriptor{ kind: .m_git_create_archive_checkpoint, name: 'GitCreateArchiveCheckpoint', priority: .background, response: MessageKind.m_git_create_archive_checkpoint_response, entity: .project }
		}
		.m_git_create_archive_checkpoint_response {
			MessageDescriptor{ kind: .m_git_create_archive_checkpoint_response, name: 'GitCreateArchiveCheckpointResponse', priority: .background }
		}
		.m_git_restore_archive_checkpoint {
			MessageDescriptor{ kind: .m_git_restore_archive_checkpoint, name: 'GitRestoreArchiveCheckpoint', priority: .background, response: MessageKind.m_ack, entity: .project }
		}
		.m_set_index_text {
			MessageDescriptor{ kind: .m_set_index_text, name: 'SetIndexText', priority: .background, response: MessageKind.m_ack, entity: .project }
		}
		.m_push {
			MessageDescriptor{ kind: .m_push, name: 'Push', priority: .background, response: MessageKind.m_remote_message_response, entity: .project }
		}
		.m_fetch {
			MessageDescriptor{ kind: .m_fetch, name: 'Fetch', priority: .background, response: MessageKind.m_remote_message_response, entity: .project }
		}
		.m_get_remotes {
			MessageDescriptor{ kind: .m_get_remotes, name: 'GetRemotes', priority: .background, response: MessageKind.m_get_remotes_response, entity: .project }
		}
		.m_get_remotes_response {
			MessageDescriptor{ kind: .m_get_remotes_response, name: 'GetRemotesResponse', priority: .background }
		}
		.m_pull {
			MessageDescriptor{ kind: .m_pull, name: 'Pull', priority: .background, response: MessageKind.m_remote_message_response, entity: .project }
		}
		.m_remote_message_response {
			MessageDescriptor{ kind: .m_remote_message_response, name: 'RemoteMessageResponse', priority: .background }
		}
		.m_ask_pass_request {
			MessageDescriptor{ kind: .m_ask_pass_request, name: 'AskPassRequest', priority: .background, response: MessageKind.m_ask_pass_response, entity: .project }
		}
		.m_ask_pass_response {
			MessageDescriptor{ kind: .m_ask_pass_response, name: 'AskPassResponse', priority: .background }
		}
		.m_git_create_remote {
			MessageDescriptor{ kind: .m_git_create_remote, name: 'GitCreateRemote', priority: .background, response: MessageKind.m_ack, entity: .project }
		}
		.m_git_remove_remote {
			MessageDescriptor{ kind: .m_git_remove_remote, name: 'GitRemoveRemote', priority: .background, response: MessageKind.m_ack, entity: .project }
		}
		.m_git_create_branch {
			MessageDescriptor{ kind: .m_git_create_branch, name: 'GitCreateBranch', priority: .background, response: MessageKind.m_ack, entity: .project }
		}
		.m_git_change_branch {
			MessageDescriptor{ kind: .m_git_change_branch, name: 'GitChangeBranch', priority: .background, response: MessageKind.m_ack, entity: .project }
		}
		.m_git_rename_branch {
			MessageDescriptor{ kind: .m_git_rename_branch, name: 'GitRenameBranch', priority: .background, response: MessageKind.m_ack, entity: .project }
		}
		.m_trust_worktrees {
			MessageDescriptor{ kind: .m_trust_worktrees, name: 'TrustWorktrees', priority: .background, response: MessageKind.m_ack, entity: .project }
		}
		.m_restrict_worktrees {
			MessageDescriptor{ kind: .m_restrict_worktrees, name: 'RestrictWorktrees', priority: .background, response: MessageKind.m_ack, entity: .project }
		}
		.m_check_for_pushed_commits {
			MessageDescriptor{ kind: .m_check_for_pushed_commits, name: 'CheckForPushedCommits', priority: .background, response: MessageKind.m_check_for_pushed_commits_response, entity: .project }
		}
		.m_check_for_pushed_commits_response {
			MessageDescriptor{ kind: .m_check_for_pushed_commits_response, name: 'CheckForPushedCommitsResponse', priority: .background }
		}
		.m_git_diff {
			MessageDescriptor{ kind: .m_git_diff, name: 'GitDiff', priority: .background, response: MessageKind.m_git_diff_response, entity: .project }
		}
		.m_git_diff_response {
			MessageDescriptor{ kind: .m_git_diff_response, name: 'GitDiffResponse', priority: .background }
		}
		.m_git_init {
			MessageDescriptor{ kind: .m_git_init, name: 'GitInit', priority: .background, response: MessageKind.m_ack, entity: .project }
		}
		.m_get_debug_adapter_binary {
			MessageDescriptor{ kind: .m_get_debug_adapter_binary, name: 'GetDebugAdapterBinary', priority: .background, response: MessageKind.m_debug_adapter_binary, entity: .project }
		}
		.m_debug_adapter_binary {
			MessageDescriptor{ kind: .m_debug_adapter_binary, name: 'DebugAdapterBinary', priority: .background }
		}
		.m_run_debug_locators {
			MessageDescriptor{ kind: .m_run_debug_locators, name: 'RunDebugLocators', priority: .background, response: MessageKind.m_debug_request, entity: .project }
		}
		.m_debug_request {
			MessageDescriptor{ kind: .m_debug_request, name: 'DebugRequest', priority: .background }
		}
		.m_log_to_debug_console {
			MessageDescriptor{ kind: .m_log_to_debug_console, name: 'LogToDebugConsole', priority: .background, entity: .project }
		}
		.m_get_document_diagnostics {
			MessageDescriptor{ kind: .m_get_document_diagnostics, name: 'GetDocumentDiagnostics', priority: .background, response: MessageKind.m_get_document_diagnostics_response, entity: .project, lsp_request: true, lsp_response: MessageKind.m_get_document_diagnostics_response, stop_previous_requests: true, requires_write: false }
		}
		.m_get_document_diagnostics_response {
			MessageDescriptor{ kind: .m_get_document_diagnostics_response, name: 'GetDocumentDiagnosticsResponse', priority: .background }
		}
		.m_pull_workspace_diagnostics {
			MessageDescriptor{ kind: .m_pull_workspace_diagnostics, name: 'PullWorkspaceDiagnostics', priority: .background, response: MessageKind.m_ack, entity: .project }
		}
		.m_get_default_branch {
			MessageDescriptor{ kind: .m_get_default_branch, name: 'GetDefaultBranch', priority: .background, response: MessageKind.m_get_default_branch_response, entity: .project }
		}
		.m_get_default_branch_response {
			MessageDescriptor{ kind: .m_get_default_branch_response, name: 'GetDefaultBranchResponse', priority: .background }
		}
		.m_get_tree_diff {
			MessageDescriptor{ kind: .m_get_tree_diff, name: 'GetTreeDiff', priority: .background, response: MessageKind.m_get_tree_diff_response, entity: .project }
		}
		.m_get_tree_diff_response {
			MessageDescriptor{ kind: .m_get_tree_diff_response, name: 'GetTreeDiffResponse', priority: .background }
		}
		.m_get_blob_content {
			MessageDescriptor{ kind: .m_get_blob_content, name: 'GetBlobContent', priority: .background, response: MessageKind.m_get_blob_content_response, entity: .project }
		}
		.m_get_blob_content_response {
			MessageDescriptor{ kind: .m_get_blob_content_response, name: 'GetBlobContentResponse', priority: .background }
		}
		.m_blame_buffer_at_revision {
			MessageDescriptor{ kind: .m_blame_buffer_at_revision, name: 'BlameBufferAtRevision', priority: .background, response: MessageKind.m_blame_buffer_at_revision_response, entity: .project }
		}
		.m_blame_buffer_at_revision_response {
			MessageDescriptor{ kind: .m_blame_buffer_at_revision_response, name: 'BlameBufferAtRevisionResponse', priority: .background }
		}
		.m_load_commit_template {
			MessageDescriptor{ kind: .m_load_commit_template, name: 'LoadCommitTemplate', priority: .background, response: MessageKind.m_load_commit_template_response, entity: .project }
		}
		.m_load_commit_template_response {
			MessageDescriptor{ kind: .m_load_commit_template_response, name: 'LoadCommitTemplateResponse', priority: .background }
		}
		.m_git_clone {
			MessageDescriptor{ kind: .m_git_clone, name: 'GitClone', priority: .background, response: MessageKind.m_git_clone_response, entity: .project }
		}
		.m_git_clone_response {
			MessageDescriptor{ kind: .m_git_clone_response, name: 'GitCloneResponse', priority: .background }
		}
		.m_toggle_lsp_logs {
			MessageDescriptor{ kind: .m_toggle_lsp_logs, name: 'ToggleLspLogs', priority: .foreground, entity: .project }
		}
		.m_get_directory_environment {
			MessageDescriptor{ kind: .m_get_directory_environment, name: 'GetDirectoryEnvironment', priority: .background, response: MessageKind.m_directory_environment, entity: .project }
		}
		.m_directory_environment {
			MessageDescriptor{ kind: .m_directory_environment, name: 'DirectoryEnvironment', priority: .background }
		}
		.m_get_agent_server_command {
			MessageDescriptor{ kind: .m_get_agent_server_command, name: 'GetAgentServerCommand', priority: .background, response: MessageKind.m_agent_server_command, entity: .project }
		}
		.m_agent_server_command {
			MessageDescriptor{ kind: .m_agent_server_command, name: 'AgentServerCommand', priority: .background }
		}
		.m_get_context_server_command {
			MessageDescriptor{ kind: .m_get_context_server_command, name: 'GetContextServerCommand', priority: .background, response: MessageKind.m_context_server_command, entity: .project }
		}
		.m_context_server_command {
			MessageDescriptor{ kind: .m_context_server_command, name: 'ContextServerCommand', priority: .background }
		}
		.m_external_agents_updated {
			MessageDescriptor{ kind: .m_external_agents_updated, name: 'ExternalAgentsUpdated', priority: .background, entity: .project }
		}
		.m_external_extension_agents_updated {
			MessageDescriptor{ kind: .m_external_extension_agents_updated, name: 'ExternalExtensionAgentsUpdated', priority: .background, entity: .project }
		}
		.m_external_agent_loading_status_updated {
			MessageDescriptor{ kind: .m_external_agent_loading_status_updated, name: 'ExternalAgentLoadingStatusUpdated', priority: .background, entity: .project }
		}
		.m_new_external_agent_version_available {
			MessageDescriptor{ kind: .m_new_external_agent_version_available, name: 'NewExternalAgentVersionAvailable', priority: .background, entity: .project }
		}
		.m_remote_started {
			MessageDescriptor{ kind: .m_remote_started, name: 'RemoteStarted', priority: .background, response: MessageKind.m_ack }
		}
		.m_git_get_worktrees {
			MessageDescriptor{ kind: .m_git_get_worktrees, name: 'GitGetWorktrees', priority: .background, response: MessageKind.m_git_worktrees_response, entity: .project }
		}
		.m_git_get_head_sha {
			MessageDescriptor{ kind: .m_git_get_head_sha, name: 'GitGetHeadSha', priority: .background, response: MessageKind.m_git_get_head_sha_response, entity: .project }
		}
		.m_git_get_head_sha_response {
			MessageDescriptor{ kind: .m_git_get_head_sha_response, name: 'GitGetHeadShaResponse', priority: .background }
		}
		.m_git_edit_ref {
			MessageDescriptor{ kind: .m_git_edit_ref, name: 'GitEditRef', priority: .background, response: MessageKind.m_ack, entity: .project }
		}
		.m_git_repair_worktrees {
			MessageDescriptor{ kind: .m_git_repair_worktrees, name: 'GitRepairWorktrees', priority: .background, response: MessageKind.m_ack, entity: .project }
		}
		.m_get_commit_data {
			MessageDescriptor{ kind: .m_get_commit_data, name: 'GetCommitData', priority: .background, response: MessageKind.m_get_commit_data_response, entity: .project }
		}
		.m_get_commit_data_response {
			MessageDescriptor{ kind: .m_get_commit_data_response, name: 'GetCommitDataResponse', priority: .background }
		}
		.m_get_initial_graph_data {
			MessageDescriptor{ kind: .m_get_initial_graph_data, name: 'GetInitialGraphData', priority: .background, response: MessageKind.m_get_initial_graph_data_response, entity: .project }
		}
		.m_get_initial_graph_data_response {
			MessageDescriptor{ kind: .m_get_initial_graph_data_response, name: 'GetInitialGraphDataResponse', priority: .background }
		}
		.m_search_commits {
			MessageDescriptor{ kind: .m_search_commits, name: 'SearchCommits', priority: .background, response: MessageKind.m_search_commits_response, entity: .project }
		}
		.m_search_commits_response {
			MessageDescriptor{ kind: .m_search_commits_response, name: 'SearchCommitsResponse', priority: .background }
		}
		.m_git_worktrees_response {
			MessageDescriptor{ kind: .m_git_worktrees_response, name: 'GitWorktreesResponse', priority: .background }
		}
		.m_git_create_worktree {
			MessageDescriptor{ kind: .m_git_create_worktree, name: 'GitCreateWorktree', priority: .background, response: MessageKind.m_ack, entity: .project }
		}
		.m_git_remove_worktree {
			MessageDescriptor{ kind: .m_git_remove_worktree, name: 'GitRemoveWorktree', priority: .background, response: MessageKind.m_ack, entity: .project }
		}
		.m_git_rename_worktree {
			MessageDescriptor{ kind: .m_git_rename_worktree, name: 'GitRenameWorktree', priority: .background, response: MessageKind.m_ack, entity: .project }
		}
		.m_git_worktree_created_at {
			MessageDescriptor{ kind: .m_git_worktree_created_at, name: 'GitWorktreeCreatedAt', priority: .background, response: MessageKind.m_git_worktree_created_at_response, entity: .project }
		}
		.m_git_worktree_created_at_response {
			MessageDescriptor{ kind: .m_git_worktree_created_at_response, name: 'GitWorktreeCreatedAtResponse', priority: .background }
		}
		.m_find_search_candidates_chunk {
			MessageDescriptor{ kind: .m_find_search_candidates_chunk, name: 'FindSearchCandidatesChunk', priority: .background, response: MessageKind.m_ack, entity: .project }
		}
		.m_find_search_candidates_cancelled {
			MessageDescriptor{ kind: .m_find_search_candidates_cancelled, name: 'FindSearchCandidatesCancelled', priority: .background, entity: .project }
		}
		.m_spawn_kernel {
			MessageDescriptor{ kind: .m_spawn_kernel, name: 'SpawnKernel', priority: .background, response: MessageKind.m_spawn_kernel_response, entity: .project }
		}
		.m_spawn_kernel_response {
			MessageDescriptor{ kind: .m_spawn_kernel_response, name: 'SpawnKernelResponse', priority: .background }
		}
		.m_kill_kernel {
			MessageDescriptor{ kind: .m_kill_kernel, name: 'KillKernel', priority: .background, response: MessageKind.m_ack, entity: .project }
		}
		.m_get_remote_profiling_data {
			MessageDescriptor{ kind: .m_get_remote_profiling_data, name: 'GetRemoteProfilingData', priority: .background, response: MessageKind.m_get_remote_profiling_data_response, entity: .project }
		}
		.m_get_remote_profiling_data_response {
			MessageDescriptor{ kind: .m_get_remote_profiling_data_response, name: 'GetRemoteProfilingDataResponse', priority: .background }
		}
		.unknown { return none }
	}
}

pub fn message_kind(name &string) ?MessageKind {
	return match *name {
		'Ack' { MessageKind.m_ack }
		'AckBufferOperation' { MessageKind.m_ack_buffer_operation }
		'AckChannelMessage' { MessageKind.m_ack_channel_message }
		'ActivateToolchain' { MessageKind.m_activate_toolchain }
		'ActiveToolchain' { MessageKind.m_active_toolchain }
		'ActiveToolchainResponse' { MessageKind.m_active_toolchain_response }
		'ResolveToolchain' { MessageKind.m_resolve_toolchain }
		'ResolveToolchainResponse' { MessageKind.m_resolve_toolchain_response }
		'AddNotification' { MessageKind.m_add_notification }
		'AddProjectCollaborator' { MessageKind.m_add_project_collaborator }
		'AddWorktree' { MessageKind.m_add_worktree }
		'AddWorktreeResponse' { MessageKind.m_add_worktree_response }
		'AllocateWorktreeId' { MessageKind.m_allocate_worktree_id }
		'AllocateWorktreeIdResponse' { MessageKind.m_allocate_worktree_id_response }
		'ApplyCodeAction' { MessageKind.m_apply_code_action }
		'ApplyCodeActionResponse' { MessageKind.m_apply_code_action_response }
		'ApplyCompletionAdditionalEdits' { MessageKind.m_apply_completion_additional_edits }
		'ApplyCompletionAdditionalEditsResponse' {
			MessageKind.m_apply_completion_additional_edits_response
		}
		'BlameBuffer' { MessageKind.m_blame_buffer }
		'BlameBufferResponse' { MessageKind.m_blame_buffer_response }
		'BufferReloaded' { MessageKind.m_buffer_reloaded }
		'BufferSaved' { MessageKind.m_buffer_saved }
		'Call' { MessageKind.m_call }
		'CallCanceled' { MessageKind.m_call_canceled }
		'CancelCall' { MessageKind.m_cancel_call }
		'CancelLanguageServerWork' { MessageKind.m_cancel_language_server_work }
		'ChannelMessageSent' { MessageKind.m_channel_message_sent }
		'ChannelMessageUpdate' { MessageKind.m_channel_message_update }
		'CloseBuffer' { MessageKind.m_close_buffer }
		'Commit' { MessageKind.m_commit }
		'RunGitHook' { MessageKind.m_run_git_hook }
		'CopyProjectEntry' { MessageKind.m_copy_project_entry }
		'CreateBufferForPeer' { MessageKind.m_create_buffer_for_peer }
		'CreateImageForPeer' { MessageKind.m_create_image_for_peer }
		'CreateFileForPeer' { MessageKind.m_create_file_for_peer }
		'CreateChannel' { MessageKind.m_create_channel }
		'CreateChannelResponse' { MessageKind.m_create_channel_response }
		'CreateProjectEntry' { MessageKind.m_create_project_entry }
		'CreateRoom' { MessageKind.m_create_room }
		'CreateRoomResponse' { MessageKind.m_create_room_response }
		'DeclineCall' { MessageKind.m_decline_call }
		'DeleteChannel' { MessageKind.m_delete_channel }
		'DeleteNotification' { MessageKind.m_delete_notification }
		'DeleteProjectEntry' { MessageKind.m_delete_project_entry }
		'TrashProjectEntry' { MessageKind.m_trash_project_entry }
		'TrashProjectEntryResponse' { MessageKind.m_trash_project_entry_response }
		'RestoreProjectEntry' { MessageKind.m_restore_project_entry }
		'RestoreProjectEntryResponse' { MessageKind.m_restore_project_entry_response }
		'DownloadFileByPath' { MessageKind.m_download_file_by_path }
		'DownloadFileResponse' { MessageKind.m_download_file_response }
		'EndStream' { MessageKind.m_end_stream }
		'Error' { MessageKind.m_error }
		'ExpandProjectEntry' { MessageKind.m_expand_project_entry }
		'ExpandProjectEntryResponse' { MessageKind.m_expand_project_entry_response }
		'FindSearchCandidates' { MessageKind.m_find_search_candidates }
		'FlushBufferedMessages' { MessageKind.m_flush_buffered_messages }
		'ExpandAllForProjectEntry' { MessageKind.m_expand_all_for_project_entry }
		'ExpandAllForProjectEntryResponse' { MessageKind.m_expand_all_for_project_entry_response }
		'Follow' { MessageKind.m_follow }
		'FollowResponse' { MessageKind.m_follow_response }
		'ApplyCodeActionKind' { MessageKind.m_apply_code_action_kind }
		'ApplyCodeActionKindResponse' { MessageKind.m_apply_code_action_kind_response }
		'FormatBuffers' { MessageKind.m_format_buffers }
		'FormatBuffersResponse' { MessageKind.m_format_buffers_response }
		'FuzzySearchUsers' { MessageKind.m_fuzzy_search_users }
		'GetChannelMembers' { MessageKind.m_get_channel_members }
		'GetChannelMembersResponse' { MessageKind.m_get_channel_members_response }
		'GetChannelMessages' { MessageKind.m_get_channel_messages }
		'GetChannelMessagesById' { MessageKind.m_get_channel_messages_by_id }
		'GetChannelMessagesResponse' { MessageKind.m_get_channel_messages_response }
		'GetCodeActions' { MessageKind.m_get_code_actions }
		'GetCodeActionsResponse' { MessageKind.m_get_code_actions_response }
		'GetCompletions' { MessageKind.m_get_completions }
		'GetCompletionsResponse' { MessageKind.m_get_completions_response }
		'GetDeclaration' { MessageKind.m_get_declaration }
		'GetDeclarationResponse' { MessageKind.m_get_declaration_response }
		'GetDefinition' { MessageKind.m_get_definition }
		'GetDefinitionResponse' { MessageKind.m_get_definition_response }
		'GetEditPredictionDefinition' { MessageKind.m_get_edit_prediction_definition }
		'GetEditPredictionDefinitionResponse' {
			MessageKind.m_get_edit_prediction_definition_response
		}
		'GetEditPredictionTypeDefinition' { MessageKind.m_get_edit_prediction_type_definition }
		'GetEditPredictionTypeDefinitionResponse' {
			MessageKind.m_get_edit_prediction_type_definition_response
		}
		'GetDocumentHighlights' { MessageKind.m_get_document_highlights }
		'GetDocumentHighlightsResponse' { MessageKind.m_get_document_highlights_response }
		'GetDocumentSymbols' { MessageKind.m_get_document_symbols }
		'GetDocumentSymbolsResponse' { MessageKind.m_get_document_symbols_response }
		'GetHover' { MessageKind.m_get_hover }
		'GetHoverResponse' { MessageKind.m_get_hover_response }
		'GetNotifications' { MessageKind.m_get_notifications }
		'GetNotificationsResponse' { MessageKind.m_get_notifications_response }
		'GetCrashFiles' { MessageKind.m_get_crash_files }
		'GetCrashFilesResponse' { MessageKind.m_get_crash_files_response }
		'GetFilePermalink' { MessageKind.m_get_file_permalink }
		'GetFilePermalinkResponse' { MessageKind.m_get_file_permalink_response }
		'GetPathMetadata' { MessageKind.m_get_path_metadata }
		'GetPathMetadataResponse' { MessageKind.m_get_path_metadata_response }
		'GetPermalinkToLine' { MessageKind.m_get_permalink_to_line }
		'GetProcesses' { MessageKind.m_get_processes }
		'GetProcessesResponse' { MessageKind.m_get_processes_response }
		'GetPermalinkToLineResponse' { MessageKind.m_get_permalink_to_line_response }
		'GetProjectSymbols' { MessageKind.m_get_project_symbols }
		'GetProjectSymbolsResponse' { MessageKind.m_get_project_symbols_response }
		'GetReferences' { MessageKind.m_get_references }
		'GetReferencesResponse' { MessageKind.m_get_references_response }
		'GetSignatureHelp' { MessageKind.m_get_signature_help }
		'GetSignatureHelpResponse' { MessageKind.m_get_signature_help_response }
		'GetTerminalShell' { MessageKind.m_get_terminal_shell }
		'GetTerminalShellResponse' { MessageKind.m_get_terminal_shell_response }
		'GetGlobalSkills' { MessageKind.m_get_global_skills }
		'GetGlobalSkillsResponse' { MessageKind.m_get_global_skills_response }
		'GlobalSkillsChanged' { MessageKind.m_global_skills_changed }
		'CreateGlobalSkill' { MessageKind.m_create_global_skill }
		'CreateGlobalSkillResponse' { MessageKind.m_create_global_skill_response }
		'TrashGlobalSkill' { MessageKind.m_trash_global_skill }
		'ResolveGlobalSkillPath' { MessageKind.m_resolve_global_skill_path }
		'ResolveGlobalSkillPathResponse' { MessageKind.m_resolve_global_skill_path_response }
		'ApplyGlobalSkillFileOperation' { MessageKind.m_apply_global_skill_file_operation }
		'GetTypeDefinition' { MessageKind.m_get_type_definition }
		'GetTypeDefinitionResponse' { MessageKind.m_get_type_definition_response }
		'GetImplementation' { MessageKind.m_get_implementation }
		'GetImplementationResponse' { MessageKind.m_get_implementation_response }
		'GetIncomingCalls' { MessageKind.m_get_incoming_calls }
		'GetIncomingCallsResponse' { MessageKind.m_get_incoming_calls_response }
		'GetOutgoingCalls' { MessageKind.m_get_outgoing_calls }
		'GetOutgoingCallsResponse' { MessageKind.m_get_outgoing_calls_response }
		'OpenUnstagedDiff' { MessageKind.m_open_unstaged_diff }
		'OpenUnstagedDiffResponse' { MessageKind.m_open_unstaged_diff_response }
		'OpenUncommittedDiff' { MessageKind.m_open_uncommitted_diff }
		'OpenUncommittedDiffResponse' { MessageKind.m_open_uncommitted_diff_response }
		'GetUsers' { MessageKind.m_get_users }
		'GitGetBranches' { MessageKind.m_git_get_branches }
		'GitBranchesResponse' { MessageKind.m_git_branches_response }
		'Hello' { MessageKind.m_hello }
		'HideToast' { MessageKind.m_hide_toast }
		'IncomingCall' { MessageKind.m_incoming_call }
		'InlayHints' { MessageKind.m_inlay_hints }
		'InlayHintsResponse' { MessageKind.m_inlay_hints_response }
		'SemanticTokens' { MessageKind.m_semantic_tokens }
		'SemanticTokensResponse' { MessageKind.m_semantic_tokens_response }
		'InstallExtension' { MessageKind.m_install_extension }
		'InviteChannelMember' { MessageKind.m_invite_channel_member }
		'JoinChannel' { MessageKind.m_join_channel }
		'JoinChannelBuffer' { MessageKind.m_join_channel_buffer }
		'JoinChannelBufferResponse' { MessageKind.m_join_channel_buffer_response }
		'JoinChannelChat' { MessageKind.m_join_channel_chat }
		'JoinChannelChatResponse' { MessageKind.m_join_channel_chat_response }
		'JoinProject' { MessageKind.m_join_project }
		'JoinProjectResponse' { MessageKind.m_join_project_response }
		'JoinRoom' { MessageKind.m_join_room }
		'JoinRoomResponse' { MessageKind.m_join_room_response }
		'LanguageServerLog' { MessageKind.m_language_server_log }
		'LanguageServerPromptRequest' { MessageKind.m_language_server_prompt_request }
		'LanguageServerPromptResponse' { MessageKind.m_language_server_prompt_response }
		'LanguageServerShowDocumentRequest' { MessageKind.m_language_server_show_document_request }
		'LeaveChannelBuffer' { MessageKind.m_leave_channel_buffer }
		'LeaveChannelChat' { MessageKind.m_leave_channel_chat }
		'LeaveProject' { MessageKind.m_leave_project }
		'LeaveRoom' { MessageKind.m_leave_room }
		'LinkedEditingRange' { MessageKind.m_linked_editing_range }
		'LinkedEditingRangeResponse' { MessageKind.m_linked_editing_range_response }
		'ListRemoteDirectory' { MessageKind.m_list_remote_directory }
		'ListRemoteDirectoryResponse' { MessageKind.m_list_remote_directory_response }
		'ListToolchains' { MessageKind.m_list_toolchains }
		'ListToolchainsResponse' { MessageKind.m_list_toolchains_response }
		'LoadCommitDiff' { MessageKind.m_load_commit_diff }
		'LoadCommitDiffResponse' { MessageKind.m_load_commit_diff_response }
		'LspExtExpandMacro' { MessageKind.m_lsp_ext_expand_macro }
		'LspExtExpandMacroResponse' { MessageKind.m_lsp_ext_expand_macro_response }
		'LspExtExpandAbbreviation' { MessageKind.m_lsp_ext_expand_abbreviation }
		'LspExtExpandAbbreviationResponse' { MessageKind.m_lsp_ext_expand_abbreviation_response }
		'LspExtOpenDocs' { MessageKind.m_lsp_ext_open_docs }
		'LspExtOpenDocsResponse' { MessageKind.m_lsp_ext_open_docs_response }
		'LspExtRunnables' { MessageKind.m_lsp_ext_runnables }
		'LspExtRunnablesResponse' { MessageKind.m_lsp_ext_runnables_response }
		'LspExtSwitchSourceHeader' { MessageKind.m_lsp_ext_switch_source_header }
		'LspExtSwitchSourceHeaderResponse' { MessageKind.m_lsp_ext_switch_source_header_response }
		'LspExtGoToParentModule' { MessageKind.m_lsp_ext_go_to_parent_module }
		'LspExtGoToParentModuleResponse' { MessageKind.m_lsp_ext_go_to_parent_module_response }
		'ExecuteLspCommand' { MessageKind.m_execute_lsp_command }
		'ExecuteLspCommandResponse' { MessageKind.m_execute_lsp_command_response }
		'LspExtCancelFlycheck' { MessageKind.m_lsp_ext_cancel_flycheck }
		'LspExtRunFlycheck' { MessageKind.m_lsp_ext_run_flycheck }
		'LspExtClearFlycheck' { MessageKind.m_lsp_ext_clear_flycheck }
		'MarkNotificationRead' { MessageKind.m_mark_notification_read }
		'MoveChannel' { MessageKind.m_move_channel }
		'ReorderChannel' { MessageKind.m_reorder_channel }
		'LspQuery' { MessageKind.m_lsp_query }
		'LspQueryResponse' { MessageKind.m_lsp_query_response }
		'OnTypeFormatting' { MessageKind.m_on_type_formatting }
		'OnTypeFormattingResponse' { MessageKind.m_on_type_formatting_response }
		'OpenBufferById' { MessageKind.m_open_buffer_by_id }
		'OpenBufferByPath' { MessageKind.m_open_buffer_by_path }
		'OpenImageByPath' { MessageKind.m_open_image_by_path }
		'OpenBufferForSymbol' { MessageKind.m_open_buffer_for_symbol }
		'OpenBufferForSymbolResponse' { MessageKind.m_open_buffer_for_symbol_response }
		'OpenBufferResponse' { MessageKind.m_open_buffer_response }
		'OpenImageResponse' { MessageKind.m_open_image_response }
		'OpenCommitMessageBuffer' { MessageKind.m_open_commit_message_buffer }
		'OpenNewBuffer' { MessageKind.m_open_new_buffer }
		'OpenServerSettings' { MessageKind.m_open_server_settings }
		'PerformRename' { MessageKind.m_perform_rename }
		'PerformRenameResponse' { MessageKind.m_perform_rename_response }
		'Ping' { MessageKind.m_ping }
		'PrepareCallHierarchy' { MessageKind.m_prepare_call_hierarchy }
		'PrepareCallHierarchyResponse' { MessageKind.m_prepare_call_hierarchy_response }
		'PrepareRename' { MessageKind.m_prepare_rename }
		'PrepareRenameResponse' { MessageKind.m_prepare_rename_response }
		'ProjectEntryResponse' { MessageKind.m_project_entry_response }
		'RefreshInlayHints' { MessageKind.m_refresh_inlay_hints }
		'RefreshSemanticTokens' { MessageKind.m_refresh_semantic_tokens }
		'RefreshDocumentColors' { MessageKind.m_refresh_document_colors }
		'RefreshDocumentLinks' { MessageKind.m_refresh_document_links }
		'RefreshDocumentHighlights' { MessageKind.m_refresh_document_highlights }
		'RefreshFoldingRanges' { MessageKind.m_refresh_folding_ranges }
		'RefreshDocumentSymbols' { MessageKind.m_refresh_document_symbols }
		'RegisterBufferWithLanguageServers' { MessageKind.m_register_buffer_with_language_servers }
		'RejoinChannelBuffers' { MessageKind.m_rejoin_channel_buffers }
		'RejoinChannelBuffersResponse' { MessageKind.m_rejoin_channel_buffers_response }
		'RejoinRemoteProjects' { MessageKind.m_rejoin_remote_projects }
		'RejoinRemoteProjectsResponse' { MessageKind.m_rejoin_remote_projects_response }
		'RejoinRoom' { MessageKind.m_rejoin_room }
		'RejoinRoomResponse' { MessageKind.m_rejoin_room_response }
		'ReloadBuffers' { MessageKind.m_reload_buffers }
		'ReloadBuffersResponse' { MessageKind.m_reload_buffers_response }
		'RemoveChannelMember' { MessageKind.m_remove_channel_member }
		'RemoveChannelMessage' { MessageKind.m_remove_channel_message }
		'RemoveContact' { MessageKind.m_remove_contact }
		'RemoveProjectCollaborator' { MessageKind.m_remove_project_collaborator }
		'RemoveWorktree' { MessageKind.m_remove_worktree }
		'RenameChannel' { MessageKind.m_rename_channel }
		'RenameChannelResponse' { MessageKind.m_rename_channel_response }
		'RenameProjectEntry' { MessageKind.m_rename_project_entry }
		'RequestContact' { MessageKind.m_request_contact }
		'ResolveCompletionDocumentation' { MessageKind.m_resolve_completion_documentation }
		'ResolveCompletionDocumentationResponse' {
			MessageKind.m_resolve_completion_documentation_response
		}
		'ResolveInlayHint' { MessageKind.m_resolve_inlay_hint }
		'ResolveInlayHintResponse' { MessageKind.m_resolve_inlay_hint_response }
		'GetDocumentColor' { MessageKind.m_get_document_color }
		'GetDocumentColorResponse' { MessageKind.m_get_document_color_response }
		'GetColorPresentation' { MessageKind.m_get_color_presentation }
		'GetColorPresentationResponse' { MessageKind.m_get_color_presentation_response }
		'GetDocumentLinks' { MessageKind.m_get_document_links }
		'GetDocumentLinksResponse' { MessageKind.m_get_document_links_response }
		'ResolveDocumentLink' { MessageKind.m_resolve_document_link }
		'ResolveDocumentLinkResponse' { MessageKind.m_resolve_document_link_response }
		'GetFoldingRanges' { MessageKind.m_get_folding_ranges }
		'GetFoldingRangesResponse' { MessageKind.m_get_folding_ranges_response }
		'RefreshCodeLens' { MessageKind.m_refresh_code_lens }
		'GetCodeLens' { MessageKind.m_get_code_lens }
		'GetCodeLensResponse' { MessageKind.m_get_code_lens_response }
		'ResolveCodeAction' { MessageKind.m_resolve_code_action }
		'ResolveCodeActionResponse' { MessageKind.m_resolve_code_action_response }
		'RespondToChannelInvite' { MessageKind.m_respond_to_channel_invite }
		'RespondToContactRequest' { MessageKind.m_respond_to_contact_request }
		'RestartLanguageServers' { MessageKind.m_restart_language_servers }
		'StopLanguageServers' { MessageKind.m_stop_language_servers }
		'RoomUpdated' { MessageKind.m_room_updated }
		'SaveBuffer' { MessageKind.m_save_buffer }
		'SendChannelMessage' { MessageKind.m_send_channel_message }
		'SendChannelMessageResponse' { MessageKind.m_send_channel_message_response }
		'SetChannelMemberRole' { MessageKind.m_set_channel_member_role }
		'SetChannelVisibility' { MessageKind.m_set_channel_visibility }
		'SetRoomParticipantRole' { MessageKind.m_set_room_participant_role }
		'ShareProject' { MessageKind.m_share_project }
		'ShareProjectResponse' { MessageKind.m_share_project_response }
		'ShowContacts' { MessageKind.m_show_contacts }
		'ShutdownRemoteServer' { MessageKind.m_shutdown_remote_server }
		'Stage' { MessageKind.m_stage }
		'StartLanguageServer' { MessageKind.m_start_language_server }
		'SubscribeToChannels' { MessageKind.m_subscribe_to_channels }
		'SyncExtensions' { MessageKind.m_sync_extensions }
		'SyncExtensionsResponse' { MessageKind.m_sync_extensions_response }
		'BreakpointsForFile' { MessageKind.m_breakpoints_for_file }
		'ToggleBreakpoint' { MessageKind.m_toggle_breakpoint }
		'SynchronizeBuffers' { MessageKind.m_synchronize_buffers }
		'SynchronizeBuffersResponse' { MessageKind.m_synchronize_buffers_response }
		'TaskContext' { MessageKind.m_task_context }
		'TaskContextForLocation' { MessageKind.m_task_context_for_location }
		'TelemetryEvent' { MessageKind.m_telemetry_event }
		'Test' { MessageKind.m_test }
		'Toast' { MessageKind.m_toast }
		'Unfollow' { MessageKind.m_unfollow }
		'UnshareProject' { MessageKind.m_unshare_project }
		'Unstage' { MessageKind.m_unstage }
		'Stash' { MessageKind.m_stash }
		'StashPop' { MessageKind.m_stash_pop }
		'StashApply' { MessageKind.m_stash_apply }
		'StashDrop' { MessageKind.m_stash_drop }
		'UpdateBuffer' { MessageKind.m_update_buffer }
		'UpdateBufferFile' { MessageKind.m_update_buffer_file }
		'UpdateChannelBuffer' { MessageKind.m_update_channel_buffer }
		'UpdateChannelBufferCollaborators' { MessageKind.m_update_channel_buffer_collaborators }
		'UpdateChannelMessage' { MessageKind.m_update_channel_message }
		'UpdateChannels' { MessageKind.m_update_channels }
		'UpdateContacts' { MessageKind.m_update_contacts }
		'UpdateDiagnosticSummary' { MessageKind.m_update_diagnostic_summary }
		'UpdateDiffBases' { MessageKind.m_update_diff_bases }
		'UpdateFollowers' { MessageKind.m_update_followers }
		'UpdateGitBranch' { MessageKind.m_update_git_branch }
		'UpdateLanguageServer' { MessageKind.m_update_language_server }
		'UpdateNotification' { MessageKind.m_update_notification }
		'UpdateParticipantLocation' { MessageKind.m_update_participant_location }
		'UpdateProject' { MessageKind.m_update_project }
		'UpdateProjectCollaborator' { MessageKind.m_update_project_collaborator }
		'UpdateUserChannels' { MessageKind.m_update_user_channels }
		'UpdateWorktree' { MessageKind.m_update_worktree }
		'UpdateWorktreeSettings' { MessageKind.m_update_worktree_settings }
		'UpdateUserSettings' { MessageKind.m_update_user_settings }
		'UpdateRepository' { MessageKind.m_update_repository }
		'RemoveRepository' { MessageKind.m_remove_repository }
		'UsersResponse' { MessageKind.m_users_response }
		'GitReset' { MessageKind.m_git_reset }
		'GitDeleteBranch' { MessageKind.m_git_delete_branch }
		'GitCheckoutFiles' { MessageKind.m_git_checkout_files }
		'GitAddPathToGitignore' { MessageKind.m_git_add_path_to_gitignore }
		'GitAddPathToGitInfoExclude' { MessageKind.m_git_add_path_to_git_info_exclude }
		'GitShow' { MessageKind.m_git_show }
		'GitCommitDetails' { MessageKind.m_git_commit_details }
		'GitCreateArchiveCheckpoint' { MessageKind.m_git_create_archive_checkpoint }
		'GitCreateArchiveCheckpointResponse' {
			MessageKind.m_git_create_archive_checkpoint_response
		}
		'GitRestoreArchiveCheckpoint' { MessageKind.m_git_restore_archive_checkpoint }
		'SetIndexText' { MessageKind.m_set_index_text }
		'Push' { MessageKind.m_push }
		'Fetch' { MessageKind.m_fetch }
		'GetRemotes' { MessageKind.m_get_remotes }
		'GetRemotesResponse' { MessageKind.m_get_remotes_response }
		'Pull' { MessageKind.m_pull }
		'RemoteMessageResponse' { MessageKind.m_remote_message_response }
		'AskPassRequest' { MessageKind.m_ask_pass_request }
		'AskPassResponse' { MessageKind.m_ask_pass_response }
		'GitCreateRemote' { MessageKind.m_git_create_remote }
		'GitRemoveRemote' { MessageKind.m_git_remove_remote }
		'GitCreateBranch' { MessageKind.m_git_create_branch }
		'GitChangeBranch' { MessageKind.m_git_change_branch }
		'GitRenameBranch' { MessageKind.m_git_rename_branch }
		'TrustWorktrees' { MessageKind.m_trust_worktrees }
		'RestrictWorktrees' { MessageKind.m_restrict_worktrees }
		'CheckForPushedCommits' { MessageKind.m_check_for_pushed_commits }
		'CheckForPushedCommitsResponse' { MessageKind.m_check_for_pushed_commits_response }
		'GitDiff' { MessageKind.m_git_diff }
		'GitDiffResponse' { MessageKind.m_git_diff_response }
		'GitInit' { MessageKind.m_git_init }
		'GetDebugAdapterBinary' { MessageKind.m_get_debug_adapter_binary }
		'DebugAdapterBinary' { MessageKind.m_debug_adapter_binary }
		'RunDebugLocators' { MessageKind.m_run_debug_locators }
		'DebugRequest' { MessageKind.m_debug_request }
		'LogToDebugConsole' { MessageKind.m_log_to_debug_console }
		'GetDocumentDiagnostics' { MessageKind.m_get_document_diagnostics }
		'GetDocumentDiagnosticsResponse' { MessageKind.m_get_document_diagnostics_response }
		'PullWorkspaceDiagnostics' { MessageKind.m_pull_workspace_diagnostics }
		'GetDefaultBranch' { MessageKind.m_get_default_branch }
		'GetDefaultBranchResponse' { MessageKind.m_get_default_branch_response }
		'GetTreeDiff' { MessageKind.m_get_tree_diff }
		'GetTreeDiffResponse' { MessageKind.m_get_tree_diff_response }
		'GetBlobContent' { MessageKind.m_get_blob_content }
		'GetBlobContentResponse' { MessageKind.m_get_blob_content_response }
		'BlameBufferAtRevision' { MessageKind.m_blame_buffer_at_revision }
		'BlameBufferAtRevisionResponse' { MessageKind.m_blame_buffer_at_revision_response }
		'LoadCommitTemplate' { MessageKind.m_load_commit_template }
		'LoadCommitTemplateResponse' { MessageKind.m_load_commit_template_response }
		'GitClone' { MessageKind.m_git_clone }
		'GitCloneResponse' { MessageKind.m_git_clone_response }
		'ToggleLspLogs' { MessageKind.m_toggle_lsp_logs }
		'GetDirectoryEnvironment' { MessageKind.m_get_directory_environment }
		'DirectoryEnvironment' { MessageKind.m_directory_environment }
		'GetAgentServerCommand' { MessageKind.m_get_agent_server_command }
		'AgentServerCommand' { MessageKind.m_agent_server_command }
		'GetContextServerCommand' { MessageKind.m_get_context_server_command }
		'ContextServerCommand' { MessageKind.m_context_server_command }
		'ExternalAgentsUpdated' { MessageKind.m_external_agents_updated }
		'ExternalExtensionAgentsUpdated' { MessageKind.m_external_extension_agents_updated }
		'ExternalAgentLoadingStatusUpdated' { MessageKind.m_external_agent_loading_status_updated }
		'NewExternalAgentVersionAvailable' { MessageKind.m_new_external_agent_version_available }
		'RemoteStarted' { MessageKind.m_remote_started }
		'GitGetWorktrees' { MessageKind.m_git_get_worktrees }
		'GitGetHeadSha' { MessageKind.m_git_get_head_sha }
		'GitGetHeadShaResponse' { MessageKind.m_git_get_head_sha_response }
		'GitEditRef' { MessageKind.m_git_edit_ref }
		'GitRepairWorktrees' { MessageKind.m_git_repair_worktrees }
		'GetCommitData' { MessageKind.m_get_commit_data }
		'GetCommitDataResponse' { MessageKind.m_get_commit_data_response }
		'GetInitialGraphData' { MessageKind.m_get_initial_graph_data }
		'GetInitialGraphDataResponse' { MessageKind.m_get_initial_graph_data_response }
		'SearchCommits' { MessageKind.m_search_commits }
		'SearchCommitsResponse' { MessageKind.m_search_commits_response }
		'GitWorktreesResponse' { MessageKind.m_git_worktrees_response }
		'GitCreateWorktree' { MessageKind.m_git_create_worktree }
		'GitRemoveWorktree' { MessageKind.m_git_remove_worktree }
		'GitRenameWorktree' { MessageKind.m_git_rename_worktree }
		'GitWorktreeCreatedAt' { MessageKind.m_git_worktree_created_at }
		'GitWorktreeCreatedAtResponse' { MessageKind.m_git_worktree_created_at_response }
		'FindSearchCandidatesChunk' { MessageKind.m_find_search_candidates_chunk }
		'FindSearchCandidatesCancelled' { MessageKind.m_find_search_candidates_cancelled }
		'SpawnKernel' { MessageKind.m_spawn_kernel }
		'SpawnKernelResponse' { MessageKind.m_spawn_kernel_response }
		'KillKernel' { MessageKind.m_kill_kernel }
		'GetRemoteProfilingData' { MessageKind.m_get_remote_profiling_data }
		'GetRemoteProfilingDataResponse' { MessageKind.m_get_remote_profiling_data_response }
		else { return none }
	}
}
