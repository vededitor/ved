// SPDX-License-Identifier: GPL-3.0-or-later
module collabrpc

pub fn registrations() []Registration {
	return [
		Registration{ message: 'Ping', handler: 'ping', kind: .request },
		Registration{ message: 'CreateRoom', handler: 'create_room', kind: .request },
		Registration{ message: 'JoinRoom', handler: 'join_room', kind: .request },
		Registration{ message: 'RejoinRoom', handler: 'rejoin_room', kind: .request },
		Registration{ message: 'LeaveRoom', handler: 'leave_room', kind: .request },
		Registration{ message: 'SetRoomParticipantRole', handler: 'set_room_participant_role', kind: .request },
		Registration{ message: 'Call', handler: 'call', kind: .request },
		Registration{ message: 'CancelCall', handler: 'cancel_call', kind: .request },
		Registration{ message: 'DeclineCall', handler: 'decline_call', kind: .message },
		Registration{ message: 'UpdateParticipantLocation', handler: 'update_participant_location', kind: .request },
		Registration{ message: 'ShareProject', handler: 'share_project', kind: .request },
		Registration{ message: 'UnshareProject', handler: 'unshare_project', kind: .message },
		Registration{ message: 'JoinProject', handler: 'join_project', kind: .request },
		Registration{ message: 'LeaveProject', handler: 'leave_project', kind: .message },
		Registration{ message: 'UpdateProject', handler: 'update_project', kind: .request },
		Registration{ message: 'UpdateWorktree', handler: 'update_worktree', kind: .request },
		Registration{ message: 'UpdateRepository', handler: 'update_repository', kind: .request },
		Registration{ message: 'RemoveRepository', handler: 'remove_repository', kind: .request },
		Registration{ message: 'StartLanguageServer', handler: 'start_language_server', kind: .message },
		Registration{ message: 'UpdateLanguageServer', handler: 'update_language_server', kind: .message },
		Registration{ message: 'UpdateDiagnosticSummary', handler: 'update_diagnostic_summary', kind: .message },
		Registration{ message: 'UpdateWorktreeSettings', handler: 'update_worktree_settings', kind: .message },
		Registration{ message: 'FindSearchCandidates', handler: 'forward_read_only_project_request', kind: .request },
		Registration{ message: 'GetDocumentHighlights', handler: 'forward_read_only_project_request', kind: .request },
		Registration{ message: 'GetDocumentSymbols', handler: 'forward_read_only_project_request', kind: .request },
		Registration{ message: 'GetProjectSymbols', handler: 'forward_read_only_project_request', kind: .request },
		Registration{ message: 'OpenBufferForSymbol', handler: 'forward_read_only_project_request', kind: .request },
		Registration{ message: 'OpenBufferById', handler: 'forward_read_only_project_request', kind: .request },
		Registration{ message: 'SynchronizeBuffers', handler: 'forward_read_only_project_request', kind: .request },
		Registration{ message: 'ResolveInlayHint', handler: 'forward_read_only_project_request', kind: .request },
		Registration{ message: 'ResolveCodeAction', handler: 'forward_read_only_project_request', kind: .request },
		Registration{ message: 'ResolveDocumentLink', handler: 'forward_read_only_project_request', kind: .request },
		Registration{ message: 'GetColorPresentation', handler: 'forward_read_only_project_request', kind: .request },
		Registration{ message: 'OpenBufferByPath', handler: 'forward_read_only_project_request', kind: .request },
		Registration{ message: 'OpenImageByPath', handler: 'forward_read_only_project_request', kind: .request },
		Registration{ message: 'DownloadFileByPath', handler: 'forward_read_only_project_request', kind: .request },
		Registration{ message: 'GitGetBranches', handler: 'forward_read_only_project_request', kind: .request },
		Registration{ message: 'GetDefaultBranch', handler: 'forward_read_only_project_request', kind: .request },
		Registration{ message: 'BlameBufferAtRevision', handler: 'forward_read_only_project_request', kind: .request },
		Registration{ message: 'OpenUnstagedDiff', handler: 'forward_read_only_project_request', kind: .request },
		Registration{ message: 'OpenUncommittedDiff', handler: 'forward_read_only_project_request', kind: .request },
		Registration{ message: 'LspExtExpandMacro', handler: 'forward_read_only_project_request', kind: .request },
		Registration{ message: 'LspExtExpandAbbreviation', handler: 'forward_read_only_project_request', kind: .request },
		Registration{ message: 'LspExtOpenDocs', handler: 'forward_read_only_project_request', kind: .request },
		Registration{ message: 'LspExtRunnables', handler: 'forward_mutating_project_request', kind: .request },
		Registration{ message: 'LspExtSwitchSourceHeader', handler: 'forward_read_only_project_request', kind: .request },
		Registration{ message: 'LspExtGoToParentModule', handler: 'forward_read_only_project_request', kind: .request },
		Registration{ message: 'LspExtCancelFlycheck', handler: 'forward_read_only_project_request', kind: .request },
		Registration{ message: 'LspExtRunFlycheck', handler: 'forward_read_only_project_request', kind: .request },
		Registration{ message: 'LspExtClearFlycheck', handler: 'forward_read_only_project_request', kind: .request },
		Registration{ message: 'RegisterBufferWithLanguageServers', handler: 'forward_mutating_project_request', kind: .request },
		Registration{ message: 'UpdateGitBranch', handler: 'forward_mutating_project_request', kind: .request },
		Registration{ message: 'GetCompletions', handler: 'forward_mutating_project_request', kind: .request },
		Registration{ message: 'ApplyCompletionAdditionalEdits', handler: 'forward_mutating_project_request', kind: .request },
		Registration{ message: 'OpenNewBuffer', handler: 'forward_mutating_project_request', kind: .request },
		Registration{ message: 'ResolveCompletionDocumentation', handler: 'forward_mutating_project_request', kind: .request },
		Registration{ message: 'ApplyCodeAction', handler: 'forward_mutating_project_request', kind: .request },
		Registration{ message: 'ExecuteLspCommand', handler: 'forward_mutating_project_request', kind: .request },
		Registration{ message: 'PrepareRename', handler: 'forward_mutating_project_request', kind: .request },
		Registration{ message: 'PerformRename', handler: 'forward_mutating_project_request', kind: .request },
		Registration{ message: 'ReloadBuffers', handler: 'forward_mutating_project_request', kind: .request },
		Registration{ message: 'ApplyCodeActionKind', handler: 'forward_mutating_project_request', kind: .request },
		Registration{ message: 'FormatBuffers', handler: 'forward_mutating_project_request', kind: .request },
		Registration{ message: 'CreateProjectEntry', handler: 'forward_mutating_project_request', kind: .request },
		Registration{ message: 'RenameProjectEntry', handler: 'forward_mutating_project_request', kind: .request },
		Registration{ message: 'CopyProjectEntry', handler: 'forward_mutating_project_request', kind: .request },
		Registration{ message: 'DeleteProjectEntry', handler: 'forward_mutating_project_request', kind: .request },
		Registration{ message: 'TrashProjectEntry', handler: 'forward_mutating_project_request', kind: .request },
		Registration{ message: 'RestoreProjectEntry', handler: 'forward_mutating_project_request', kind: .request },
		Registration{ message: 'ExpandProjectEntry', handler: 'forward_mutating_project_request', kind: .request },
		Registration{ message: 'ExpandAllForProjectEntry', handler: 'forward_mutating_project_request', kind: .request },
		Registration{ message: 'OnTypeFormatting', handler: 'forward_mutating_project_request', kind: .request },
		Registration{ message: 'SaveBuffer', handler: 'forward_mutating_project_request', kind: .request },
		Registration{ message: 'BlameBuffer', handler: 'forward_mutating_project_request', kind: .request },
		Registration{ message: 'LspQuery', handler: 'lsp_query', kind: .request },
		Registration{ message: 'LspQueryResponse', handler: 'forward_lsp_query_response', kind: .message },
		Registration{ message: 'RestartLanguageServers', handler: 'forward_mutating_project_request', kind: .request },
		Registration{ message: 'StopLanguageServers', handler: 'forward_mutating_project_request', kind: .request },
		Registration{ message: 'LinkedEditingRange', handler: 'forward_mutating_project_request', kind: .request },
		Registration{ message: 'CreateBufferForPeer', handler: 'create_buffer_for_peer', kind: .message },
		Registration{ message: 'CreateImageForPeer', handler: 'create_image_for_peer', kind: .message },
		Registration{ message: 'UpdateBuffer', handler: 'update_buffer', kind: .request },
		Registration{ message: 'RefreshInlayHints', handler: 'broadcast_project_message_from_host', kind: .message },
		Registration{ message: 'RefreshSemanticTokens', handler: 'broadcast_project_message_from_host', kind: .message },
		Registration{ message: 'RefreshCodeLens', handler: 'broadcast_project_message_from_host', kind: .message },
		Registration{ message: 'RefreshDocumentColors', handler: 'broadcast_project_message_from_host', kind: .message },
		Registration{ message: 'RefreshDocumentLinks', handler: 'broadcast_project_message_from_host', kind: .message },
		Registration{ message: 'RefreshDocumentHighlights', handler: 'broadcast_project_message_from_host', kind: .message },
		Registration{ message: 'RefreshFoldingRanges', handler: 'broadcast_project_message_from_host', kind: .message },
		Registration{ message: 'RefreshDocumentSymbols', handler: 'broadcast_project_message_from_host', kind: .message },
		Registration{ message: 'UpdateBufferFile', handler: 'broadcast_project_message_from_host', kind: .message },
		Registration{ message: 'BufferReloaded', handler: 'broadcast_project_message_from_host', kind: .message },
		Registration{ message: 'BufferSaved', handler: 'broadcast_project_message_from_host', kind: .message },
		Registration{ message: 'UpdateDiffBases', handler: 'broadcast_project_message_from_host', kind: .message },
		Registration{ message: 'PullWorkspaceDiagnostics', handler: 'broadcast_project_message_from_host', kind: .message },
		Registration{ message: 'GetUsers', handler: 'get_users', kind: .request },
		Registration{ message: 'FuzzySearchUsers', handler: 'fuzzy_search_users', kind: .request },
		Registration{ message: 'RequestContact', handler: 'request_contact', kind: .request },
		Registration{ message: 'RemoveContact', handler: 'remove_contact', kind: .request },
		Registration{ message: 'RespondToContactRequest', handler: 'respond_to_contact_request', kind: .request },
		Registration{ message: 'SubscribeToChannels', handler: 'subscribe_to_channels', kind: .message },
		Registration{ message: 'CreateChannel', handler: 'create_channel', kind: .request },
		Registration{ message: 'DeleteChannel', handler: 'delete_channel', kind: .request },
		Registration{ message: 'InviteChannelMember', handler: 'invite_channel_member', kind: .request },
		Registration{ message: 'RemoveChannelMember', handler: 'remove_channel_member', kind: .request },
		Registration{ message: 'SetChannelMemberRole', handler: 'set_channel_member_role', kind: .request },
		Registration{ message: 'SetChannelVisibility', handler: 'set_channel_visibility', kind: .request },
		Registration{ message: 'RenameChannel', handler: 'rename_channel', kind: .request },
		Registration{ message: 'JoinChannelBuffer', handler: 'join_channel_buffer', kind: .request },
		Registration{ message: 'LeaveChannelBuffer', handler: 'leave_channel_buffer', kind: .request },
		Registration{ message: 'UpdateChannelBuffer', handler: 'update_channel_buffer', kind: .message },
		Registration{ message: 'RejoinChannelBuffers', handler: 'rejoin_channel_buffers', kind: .request },
		Registration{ message: 'GetChannelMembers', handler: 'get_channel_members', kind: .request },
		Registration{ message: 'RespondToChannelInvite', handler: 'respond_to_channel_invite', kind: .request },
		Registration{ message: 'JoinChannel', handler: 'join_channel', kind: .request },
		Registration{ message: 'JoinChannelChat', handler: 'join_channel_chat', kind: .request },
		Registration{ message: 'LeaveChannelChat', handler: 'leave_channel_chat', kind: .message },
		Registration{ message: 'SendChannelMessage', handler: 'send_channel_message', kind: .request },
		Registration{ message: 'RemoveChannelMessage', handler: 'remove_channel_message', kind: .request },
		Registration{ message: 'UpdateChannelMessage', handler: 'update_channel_message', kind: .request },
		Registration{ message: 'GetChannelMessages', handler: 'get_channel_messages', kind: .request },
		Registration{ message: 'GetChannelMessagesById', handler: 'get_channel_messages_by_id', kind: .request },
		Registration{ message: 'GetNotifications', handler: 'get_notifications', kind: .request },
		Registration{ message: 'MarkNotificationRead', handler: 'mark_notification_as_read', kind: .request },
		Registration{ message: 'MoveChannel', handler: 'move_channel', kind: .request },
		Registration{ message: 'ReorderChannel', handler: 'reorder_channel', kind: .request },
		Registration{ message: 'Follow', handler: 'follow', kind: .request },
		Registration{ message: 'Unfollow', handler: 'unfollow', kind: .message },
		Registration{ message: 'UpdateFollowers', handler: 'update_followers', kind: .message },
		Registration{ message: 'AckChannelMessage', handler: 'acknowledge_channel_message', kind: .message },
		Registration{ message: 'AckBufferOperation', handler: 'acknowledge_buffer_version', kind: .message },
		Registration{ message: 'Stage', handler: 'forward_mutating_project_request', kind: .request },
		Registration{ message: 'Unstage', handler: 'forward_mutating_project_request', kind: .request },
		Registration{ message: 'Stash', handler: 'forward_mutating_project_request', kind: .request },
		Registration{ message: 'StashPop', handler: 'forward_mutating_project_request', kind: .request },
		Registration{ message: 'StashDrop', handler: 'forward_mutating_project_request', kind: .request },
		Registration{ message: 'Commit', handler: 'forward_mutating_project_request', kind: .request },
		Registration{ message: 'RunGitHook', handler: 'forward_mutating_project_request', kind: .request },
		Registration{ message: 'GitInit', handler: 'forward_mutating_project_request', kind: .request },
		Registration{ message: 'GetFilePermalink', handler: 'forward_read_only_project_request', kind: .request },
		Registration{ message: 'GetRemotes', handler: 'forward_read_only_project_request', kind: .request },
		Registration{ message: 'GitShow', handler: 'forward_read_only_project_request', kind: .request },
		Registration{ message: 'LoadCommitDiff', handler: 'forward_read_only_project_request', kind: .request },
		Registration{ message: 'GitReset', handler: 'forward_mutating_project_request', kind: .request },
		Registration{ message: 'GitCheckoutFiles', handler: 'forward_mutating_project_request', kind: .request },
		Registration{ message: 'GitAddPathToGitignore', handler: 'forward_mutating_project_request', kind: .request },
		Registration{ message: 'GitAddPathToGitInfoExclude', handler: 'forward_mutating_project_request', kind: .request },
		Registration{ message: 'SetIndexText', handler: 'forward_mutating_project_request', kind: .request },
		Registration{ message: 'ToggleBreakpoint', handler: 'forward_mutating_project_request', kind: .request },
		Registration{ message: 'BreakpointsForFile', handler: 'broadcast_project_message_from_host', kind: .message },
		Registration{ message: 'OpenCommitMessageBuffer', handler: 'forward_mutating_project_request', kind: .request },
		Registration{ message: 'GitDiff', handler: 'forward_mutating_project_request', kind: .request },
		Registration{ message: 'GetTreeDiff', handler: 'forward_mutating_project_request', kind: .request },
		Registration{ message: 'GetBlobContent', handler: 'forward_mutating_project_request', kind: .request },
		Registration{ message: 'GitCreateBranch', handler: 'forward_mutating_project_request', kind: .request },
		Registration{ message: 'GitChangeBranch', handler: 'forward_mutating_project_request', kind: .request },
		Registration{ message: 'GitCreateRemote', handler: 'forward_mutating_project_request', kind: .request },
		Registration{ message: 'GitRemoveRemote', handler: 'forward_mutating_project_request', kind: .request },
		Registration{ message: 'GitGetWorktrees', handler: 'forward_read_only_project_request', kind: .request },
		Registration{ message: 'GitWorktreeCreatedAt', handler: 'forward_read_only_project_request', kind: .request },
		Registration{ message: 'GitGetHeadSha', handler: 'forward_read_only_project_request', kind: .request },
		Registration{ message: 'GetCommitData', handler: 'forward_read_only_project_request', kind: .request },
		Registration{ message: 'GetInitialGraphData', handler: 'forward_read_only_project_stream_request', kind: .stream },
		Registration{ message: 'SearchCommits', handler: 'forward_read_only_project_stream_request', kind: .stream },
		Registration{ message: 'GitCreateWorktree', handler: 'forward_mutating_project_request', kind: .request },
		Registration{ message: 'GitRemoveWorktree', handler: 'disallow_guest_request', kind: .request },
		Registration{ message: 'GitRenameWorktree', handler: 'disallow_guest_request', kind: .request },
		Registration{ message: 'GitEditRef', handler: 'forward_mutating_project_request', kind: .request },
		Registration{ message: 'GitRepairWorktrees', handler: 'forward_mutating_project_request', kind: .request },
		Registration{ message: 'GitCreateArchiveCheckpoint', handler: 'disallow_guest_request', kind: .request },
		Registration{ message: 'GitRestoreArchiveCheckpoint', handler: 'disallow_guest_request', kind: .request },
		Registration{ message: 'CheckForPushedCommits', handler: 'forward_mutating_project_request', kind: .request },
		Registration{ message: 'ToggleLspLogs', handler: 'forward_toggle_lsp_logs', kind: .message },
		Registration{ message: 'LanguageServerLog', handler: 'broadcast_project_message_from_host', kind: .message },
		Registration{ message: 'FindSearchCandidatesChunk', handler: 'forward_project_search_chunk', kind: .request },
		Registration{ message: 'LoadCommitTemplate', handler: 'forward_read_only_project_request', kind: .request },
	]
}

pub fn dispatch_request(handler string, request Packet, response Response, session &Session) ! {
	match handler {
		'ping' { ping(request, response, session)! }
		'create_room' { create_room(request, response, session)! }
		'join_room' { join_room(request, response, session)! }
		'rejoin_room' { rejoin_room(request, response, session)! }
		'leave_room' { leave_room(request, response, session)! }
		'set_room_participant_role' { set_room_participant_role(request, response, session)! }
		'call' { call(request, response, session)! }
		'cancel_call' { cancel_call(request, response, session)! }
		'update_participant_location' { update_participant_location(request, response, session)! }
		'share_project' { share_project(request, response, session)! }
		'join_project' { join_project(request, response, session)! }
		'update_project' { update_project(request, response, session)! }
		'update_worktree' { update_worktree(request, response, session)! }
		'update_repository' { update_repository(request, response, session)! }
		'remove_repository' { remove_repository(request, response, session)! }
		'forward_read_only_project_request' {
			forward_read_only_project_request(request, response, session)!
		}
		'forward_mutating_project_request' {
			forward_mutating_project_request(request, response, session)!
		}
		'lsp_query' { lsp_query(request, response, session)! }
		'update_buffer' { update_buffer(request, response, session)! }
		'get_users' { get_users(request, response, session)! }
		'fuzzy_search_users' { fuzzy_search_users(request, response, session)! }
		'request_contact' { request_contact(request, response, session)! }
		'remove_contact' { remove_contact(request, response, session)! }
		'respond_to_contact_request' { respond_to_contact_request(request, response, session)! }
		'create_channel' { create_channel(request, response, session)! }
		'delete_channel' { delete_channel(request, response, session)! }
		'invite_channel_member' { invite_channel_member(request, response, session)! }
		'remove_channel_member' { remove_channel_member(request, response, session)! }
		'set_channel_member_role' { set_channel_member_role(request, response, session)! }
		'set_channel_visibility' { set_channel_visibility(request, response, session)! }
		'rename_channel' { rename_channel(request, response, session)! }
		'join_channel_buffer' { join_channel_buffer(request, response, session)! }
		'leave_channel_buffer' { leave_channel_buffer(request, response, session)! }
		'rejoin_channel_buffers' { rejoin_channel_buffers(request, response, session)! }
		'get_channel_members' { get_channel_members(request, response, session)! }
		'respond_to_channel_invite' { respond_to_channel_invite(request, response, session)! }
		'join_channel' { join_channel(request, response, session)! }
		'join_channel_chat' { join_channel_chat(request, response, session)! }
		'send_channel_message' { send_channel_message(request, response, session)! }
		'remove_channel_message' { remove_channel_message(request, response, session)! }
		'update_channel_message' { update_channel_message(request, response, session)! }
		'get_channel_messages' { get_channel_messages(request, response, session)! }
		'get_channel_messages_by_id' { get_channel_messages_by_id(request, response, session)! }
		'get_notifications' { get_notifications(request, response, session)! }
		'mark_notification_as_read' { mark_notification_as_read(request, response, session)! }
		'move_channel' { move_channel(request, response, session)! }
		'reorder_channel' { reorder_channel(request, response, session)! }
		'follow' { follow(request, response, session)! }
		'disallow_guest_request' { disallow_guest_request(request, response, session)! }
		'forward_project_search_chunk' { forward_project_search_chunk(request, response, session)! }
		else { return error('unregistered handler: ${handler}') }
	}
}

pub fn dispatch_message(handler string, request Packet, session &Session) ! {
	match handler {
		'decline_call' { decline_call(request, session)! }
		'unshare_project' { unshare_project(request, session)! }
		'leave_project' { leave_project(request, session)! }
		'start_language_server' { start_language_server(request, session)! }
		'update_language_server' { update_language_server(request, session)! }
		'update_diagnostic_summary' { update_diagnostic_summary(request, session)! }
		'update_worktree_settings' { update_worktree_settings(request, session)! }
		'forward_lsp_query_response' { forward_lsp_query_response(request, session)! }
		'create_buffer_for_peer' { create_buffer_for_peer(request, session)! }
		'create_image_for_peer' { create_image_for_peer(request, session)! }
		'broadcast_project_message_from_host' {
			broadcast_project_message_from_host(request, session)!
		}
		'subscribe_to_channels' { subscribe_to_channels(request, session)! }
		'update_channel_buffer' { update_channel_buffer(request, session)! }
		'leave_channel_chat' { leave_channel_chat(request, session)! }
		'unfollow' { unfollow(request, session)! }
		'update_followers' { update_followers(request, session)! }
		'acknowledge_channel_message' { acknowledge_channel_message(request, session)! }
		'acknowledge_buffer_version' { acknowledge_buffer_version(request, session)! }
		'forward_toggle_lsp_logs' { forward_toggle_lsp_logs(request, session)! }
		else { return error('unregistered handler: ${handler}') }
	}
}
