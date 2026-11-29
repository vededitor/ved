// SPDX-License-Identifier: GPL-3.0-or-later
module workspace

pub fn remote_connection_key(connection &RemoteConnectionOptions) string {
	return match connection.kind {
		'ssh' { 'ssh:${connection.user}@${connection.host}:${connection.port}' }
		'wsl' { 'wsl:${connection.distro_name}' }
		'docker' { 'docker:${connection.container_id}' }
		else { connection.kind.clone() }
	}
}

pub fn deserialize_remote_project(connection &RemoteConnectionOptions, paths []string, mut cx WorkspaceContext) !(WorkspaceId, ?SerializedWorkspace) {
	key := remote_connection_key(connection)
	cx.emit('database.get_or_create_remote_connection', 0, {
		'connection': key
	})
	mut requested_paths := paths.clone()
	requested_paths.sort()
	for _, saved in cx.persistence.workspaces {
		if remote := saved.location.remote {
			mut saved_paths := saved.paths.clone()
			saved_paths.sort()
			if matches_remote_location(remote, connection) && saved_paths == requested_paths {
				return saved.id, saved.clone()
			}
		}
	}
	id := WorkspaceId{ value: cx.persistence.next_database_id }
	cx.persistence.next_database_id++
	cx.emit('database.next_id', 0, {
		'database_id': id.value.str()
	})
	return id, none
}

pub struct RemoteOpenResult implements IClone {
pub mut:
	workspace_id ?u64
	items        []?Item
	cancelled    bool
}

pub fn open_remote_project_with_new_connection(window_id u64, connection RemoteConnectionOptions, paths []string, app_state AppState, mut cx WorkspaceContext) !RemoteOpenResult {
	id, serialized := deserialize_remote_project(connection, paths, mut cx)!
	key := remote_connection_key(connection)
	if cx.persistence.remote_connect_cancelled[key] { return RemoteOpenResult{ cancelled: true } }
	if message := cx.persistence.remote_connect_errors[key] {
		if message != '' { return error(message) }
	}
	project := cx.persistence.remote_projects[key] or {
		cx.emit('remote_client.connect', window_id, {
			'connection':  key
			'database_id': id.value.str()
		})
		cx.persistence.pending_flows << PendingPersistenceFlow{ id: cx.allocate_id(), kind: 'remote_new', stage: 'connect', window_id: window_id, paths: paths.clone(), connection: connection.clone(), app_state: app_state.clone() }
		return error('pending: remote connection')
	}
	return open_remote_project_inner(project, paths, id, serialized, app_state, window_id, none, none, mut cx)
}

pub fn open_remote_project_with_existing_connection(connection RemoteConnectionOptions, project Project, paths []string, app_state AppState, window_id u64, provisional_key ?ProjectGroupKey, source_workspace ?u64, mut cx WorkspaceContext) !RemoteOpenResult {
	id, serialized := deserialize_remote_project(connection, paths, mut cx)!
	return open_remote_project_inner(project, paths, id, serialized, app_state, window_id, provisional_key, source_workspace, mut cx)
}

pub fn open_remote_project_inner(project Project, paths []string, id WorkspaceId, serialized ?SerializedWorkspace, app_state AppState, window_id u64, provisional_key ?ProjectGroupKey, source_workspace ?u64, mut cx WorkspaceContext) !RemoteOpenResult {
	mut resolved_project := project.clone()
	mut paths_to_open := []ResolvedOpenPath{}
	mut last_path_error := ''
	mut errors := map[string]string{}
	for path in paths {
		if message := cx.persistence.remote_path_errors[path] {
			errors[path] = message.clone()
			last_path_error = message.clone()
			continue
		}
		if resolved := project_path_for_path(mut resolved_project, path.clone(), true, mut cx) {
			paths_to_open << ResolvedOpenPath{ abs_path: path.clone(), project_path: resolved.clone() }
		} else {
			if err.msg().contains('pending') {
				return error('pending: remote project path ${path}')
			}
			errors[path] = err.msg()
			last_path_error = err.msg()
		}
	}
	if paths_to_open.len == 0 {
		if errors.len > 0 { return error(last_path_error) }
		return error('no paths given')
	}
	window_index := cx.window_index(window_id)
	if window_index < 0 { return error('remote target window no longer exists') }
	mut window := cx.windows[window_index].clone()
	mut self := Workspace.new(id, resolved_project, app_state, mut window, mut cx)
	self.update_history(mut cx)
	self.multi_workspace = window.id
	if saved := serialized { self.centered_layout = saved.centered_layout }
	if key := provisional_key {
		cx.emit('multi_workspace.activate_provisional', window_id, {
			'workspace_id':  self.id.str()
			'project_group': project_group_key_string(key)
		})
	} else {
		cx.emit('multi_workspace.activate', window_id, {
			'workspace_id':     self.id.str()
			'source_workspace': (source_workspace or { u64(0) }).str()
		})
	}
	for saved_toolchain in cx.persistence.toolchains[id.value] {
		for tree in self.project.worktrees {
			if tree.abs_path == saved_toolchain.worktree_path {
				cx.emit('project.activate_toolchain', self.project.id, {
					'worktree_id': tree.id.str()
					'path':        saved_toolchain.path
					'toolchain':   saved_toolchain.toolchain.id
				})
				break
			}
		}
	}
	window.active = true
	window.workspace_id = self.id
	retain_workspace_state(self, window, mut cx)
	spec := PendingWorkspaceOpen{ workspace_id: self.id, window_id: window.id, kind: 'remote', remote_errors: errors.clone() }
	opened := open_items(mut self, serialized, paths_to_open, mut window, mut cx) or {
		if err.msg().contains('pending') {
			retain_workspace_open(self, window, spec.clone(), mut cx)
		} else {
			retain_workspace_state(self, window, mut cx)
		}
		return error(err.msg())
	}
	if opened.any(it.pending) {
		retain_workspace_open(self, window, spec, mut cx)
		return error('pending: workspace opening')
	}
	finish_remote_workspace_open(mut self, spec, opened.clone(), mut window, mut cx)
	mut items := []?Item{}
	for result in opened {
		if result.error == '' { items << result.item } else { items << ?Item(none) }
	}
	retain_workspace_state(self, window, mut cx)
	return RemoteOpenResult{ workspace_id: self.id, items: items }
}

pub fn join_in_room_project(project_id u64, follow_user_id u64, app_state AppState, mut cx WorkspaceContext) ! {
	mut target := ?WorkspaceOpenTarget(none)
	for window in cx.windows {
		if window.removed { continue }
		for self in cx.workspaces {
			if !workspace_belongs_to_window(self, window.id, cx) { continue }
			if id := self.project.remote_id {
				if id == project_id {
					target = WorkspaceOpenTarget{ window_id: window.id, workspace_id: self.id }
					break
				}
			}
		}
		if target != none { break }
	}
	if target == none {
		project := cx.persistence.room_projects[project_id] or {
			cx.emit('active_call.join_project', project_id, {
				'languages_id': app_state.languages_id.str()
				'fs_id':        app_state.fs_id.str()
			})
			return error('pending: join room project')
		}
		mut window := Window{ id: cx.allocate_id() }
		if bounds := window_bounds_env_override(cx) { window.bounds = bounds }
		mut self := Workspace.new(none, project, app_state, mut window, mut cx)
		self.multi_workspace = window.id
		window.workspace_id = self.id
		cx.persistence.window_workspace_ids[window.id] << self.id
		cx.persistence.active_workspace_ids[window.id] = self.id
		target = WorkspaceOpenTarget{ window_id: window.id, workspace_id: self.id }
		cx.windows << window.clone()
		cx.workspaces << self.clone()
		cx.emit('window.open', window.id, {
			'workspace_id': self.id.str()
		})
	}
	if existing := target {
		activate_workspace_target(existing, mut cx)
		cx.emit('application.activate', 0, {
			'ignoring_other_apps': 'true'
		})
		wi := cx.workspace_index(existing.workspace_id)
		window_index := cx.window_index(existing.window_id)
		if wi < 0 || window_index < 0 { return error('joined project workspace disappeared') }
		mut self := cx.workspaces[wi].clone()
		mut window := cx.windows[window_index].clone()
		// The active workspace was selected above, so this is the correct one.
		mut peer := ?u64(none)
		if call := cx.active_call {
			for participant in call.remote_participants {
				if participant.user_id == follow_user_id {
					peer = participant.peer_id
					break
				}
			}
		}
		// If the requested user cannot be followed, follow the host instead.
		if peer == none {
			if host := cx.persistence.project_host_peers[self.project.id] { peer = host }
		}
		if id := peer { self.follow(CollaboratorId.from_peer(id), mut window, mut cx) }
		cx.workspaces[wi] = self.clone()
		cx.windows[window_index] = window.clone()
	}
}

pub fn join_channel_internal(channel_id u64, app_state AppState, requesting_window ?u64, requesting_workspace ?u64, call ActiveCall, mut cx WorkspaceContext) !bool {
	mut state := cx.persistence.channel_joins[channel_id] or { ChannelJoinState{} }
	if state.phase == 'preflight' {
		already_in_channel := call.in_room && call.channel_id == ?u64(channel_id)
		should_prompt := call.in_room && call.sharing_project && call.remote_participants.len > 0 && !already_in_channel
		if already_in_channel {
			state.project = call.most_active_project
			state.phase = 'join_existing_project'
		} else {
			if should_prompt {
				window_id := requesting_window or { return false }
				key := 'join_channel:${channel_id}:${window_id}'
				answer := cx.persistence.prompt_answers[key] or {
					cx.emit('window.prompt', window_id, {
						'key':     key
						'level':   'warning'
						'message': 'Do you want to switch channels?'
						'detail':  'Leaving this call will unshare your current project.'
						'answers': 'Yes, Join Channel|Cancel'
					})
					cx.persistence.channel_joins[channel_id] = state.clone()
					return error('pending: channel switch prompt')
				}
				if answer == 1 {
					cx.persistence.channel_joins.delete(channel_id)
					return false
				}
			}
			state.phase = 'connecting'
		}
	}
	if state.phase == 'connecting' {
		// The status stream terminates within the client's connection timeout.
		mut connected := false
		for status in cx.persistence.client_statuses {
			match status {
				'connecting', 'authenticating', 'authenticated', 'reconnecting', 'reauthenticating',
				'reauthenticated' {
					continue
				}
				'connected' {
					connected = true
					break
				}
				'signed_out', 'authentication_error' { return error('SignedOut') }
				'upgrade_required' { return error('UpgradeRequired') }
				'connection_error', 'connection_lost', 'reconnection_error' {
					return error('Disconnected')
				}
				'closed' { return error('error connecting') }
				else {}
			}
		}
		if !connected {
			cx.emit('client.await_connected', call.id, {})
			cx.persistence.channel_joins[channel_id] = state.clone()
			return error('pending: client connection')
		}
		state.phase = 'joining'
		state.task_id = call.join_channel(channel_id, mut cx)
	}
	if state.phase == 'joining' {
		if cx.persistence.join_channel_error != '' {
			return error(cx.persistence.join_channel_error)
		}
		joined := cx.persistence.join_channel_result or {
			cx.persistence.channel_joins[channel_id] = state.clone()
			return error('pending: join channel')
		}
		if !joined {
			cx.persistence.channel_joins.delete(channel_id)
			return true
		}
		state.phase = 'room_update'
		state.task_id = call.room_update_completed(mut cx)
	}
	if state.phase == 'room_update' {
		if !cx.persistence.room_update_completed && state.task_id !in cx.persistence.completed_task_ids {
			cx.persistence.channel_joins[channel_id] = state.clone()
			return error('pending: room update')
		}
		// Read the refreshed call snapshot after the asynchronous room update.
		state.project = call.most_active_project
		if state.project != none {
			state.phase = 'join_existing_project'
		} else {
			state.phase = 'maybe_share'
		}
	}
	if state.phase == 'join_existing_project' {
		if project := state.project {
			join_in_room_project(project.project_id, project.user_id, app_state, mut cx) or {
				cx.persistence.channel_joins[channel_id] = state.clone()
				return error(err.msg())
			}
		}
		cx.persistence.channel_joins.delete(channel_id)
		return true
	}
	if state.phase == 'maybe_share' {
		// The first channel participant may share their project automatically.
		if call.remote_participants.len == 0 && !call.local_guest && call.share_on_join {
			if id := requesting_workspace {
				index := cx.workspace_index(id)
				if index >= 0 {
					project := cx.workspaces[index].project.clone()
					if project.local || project.via_remote_server {
						for tree in project.worktrees {
							if tree.visible && tree.entries.any(it.path == '' && it.is_dir) {
								state.phase = 'sharing'
								state.task_id = call.share_project(project.id, mut cx)
								break
							}
						}
					}
				}
			}
		}
		if state.phase != 'sharing' {
			cx.persistence.channel_joins.delete(channel_id)
			return false
		}
	}
	if state.phase == 'sharing' {
		if message := cx.persistence.task_errors[state.task_id] { return error(message) }
		if state.task_id !in cx.persistence.completed_task_ids {
			cx.persistence.channel_joins[channel_id] = state.clone()
			return error('pending: share project')
		}
		cx.persistence.channel_joins.delete(channel_id)
		return true
	}
	return false
}

pub fn join_channel(channel_id u64, app_state AppState, requesting_window ?u64, requesting_workspace ?u64, mut cx WorkspaceContext) ! {
	call := cx.active_call or { return error('active call is not available') }
	mut failure := ''
	mut succeeded := false
	if result := join_channel_internal(channel_id, app_state.clone(), requesting_window, requesting_workspace, call, mut cx) {
		succeeded = result
	} else {
		failure = err.msg()
		if failure.starts_with('pending:') {
			cx.persistence.pending_flows << PendingPersistenceFlow{ id: cx.allocate_id(), kind: 'join_channel', stage: failure.clone(), window_id: requesting_window, workspace_id: requesting_workspace, channel_id: channel_id, app_state: app_state.clone() }
			return error(failure)
		}
	}
	if failure != '' { cx.persistence.channel_joins.delete(channel_id) }
	// A successful join that opened a window needs no fallback UI.
	if succeeded { return }
	// Find a workspace to show call controls or the error.
	mut active_window := requesting_window
	if active_window == none { active_window = activate_any_workspace_window(mut cx) }
	if active_window == none {
		// With no workspaces, create one to present the error.
		result := Workspace.new_local([], app_state, requesting_window, {}, .activate, mut cx)!
		active_window = result.window_id
		cx.emit('window.activate', result.window_id, {})
		if failure == '' {
			cx.emit('application.dispatch_action', 0, {
				'action': 'OpenChannelNotes'
			})
		}
	}
	if failure != '' {
		cx.log_error('failed to join channel: ${failure}')
		if id := active_window {
			detail := match failure {
				'SignedOut' { 'Please sign in to continue.' }
				'UpgradeRequired' {
					'Your are running an unsupported version of Zed. Please update to continue.'
				}
				'NoSuchChannel' {
					'No matching channel was found. Please check the link and try again.'
				}
				'Forbidden' {
					'This channel is private, and you do not have access. Please ask someone to add you and try again.'
				}
				'Disconnected' { 'Please check your internet connection and try again.' }
				else { '${failure}\n\nPlease try again.' }
			}
			cx.emit('window.prompt', id, {
				'level':   'critical'
				'message': 'Failed to join channel'
				'detail':  detail
				'answers': 'OK'
			})
		}
	}
	// Return success after the error has been presented to the user.
}

pub fn complete_persistence_flow(flow_id u64, mut cx WorkspaceContext) ! {
	mut index := -1
	for i, flow in cx.persistence.pending_flows {
		if flow.id == flow_id {
			index = i
			break
		}
	}
	if index < 0 { return error('pending persistence flow not found') }
	flow := cx.persistence.pending_flows[index].clone()
	cx.persistence.pending_flows.delete(index)
	match flow.kind {
		'join_channel' {
			join_channel(flow.channel_id, flow.app_state, flow.window_id, flow.workspace_id, mut cx)!
		}
		'remote_new' {
			open_remote_project_with_new_connection(flow.window_id or { return error('remote window missing') }, flow.connection, flow.paths, flow.app_state, mut cx)!
		}
		'reload' { reload(mut cx) }
		'clear_trusted' { clear_trusted_worktrees(mut cx) }
		else { return error('unknown persistence continuation ${flow.kind}') }
	}
}
