// SPDX-License-Identifier: GPL-3.0-or-later
module workspace

pub fn last_opened_workspace_location(cx &WorkspaceContext) ?SessionWorkspace {
	if saved := cx.persistence.last_workspace { return saved.clone() }
	return none
}

pub fn last_session_workspace_locations(session_id string, window_stack ?[]u64, cx &WorkspaceContext) ?[]SessionWorkspace {
	mut locations := cx.persistence.session_workspaces[session_id] or { return none }
	if stack := window_stack {
		mut sorted := []SessionWorkspace{}
		mut seen := map[i64]bool{}
		for window_id in stack {
			for location in locations {
				if saved := cx.persistence.workspaces[location.workspace_id.value] {
					if saved_window := saved.window_id {
						if saved_window == window_id && !seen[location.workspace_id.value] {
							sorted << location.clone()
							seen[location.workspace_id.value] = true
						}
					}
				}
			}
		}
		for location in locations {
			if !seen[location.workspace_id.value] { sorted << location.clone() }
		}
		locations = sorted.clone()
	}
	return locations.clone()
}

pub fn restore_multiworkspace(saved SerializedMultiWorkspace, app_state AppState, mut cx WorkspaceContext) !u64 {
	mut window_id := u64(0)
	mut original_error := ''
	if opened := open_saved_workspace(saved.active_workspace, app_state.clone(), false, mut cx) {
		window_id = opened
		restore_native_window_state(opened, saved.active_workspace.workspace_id, mut cx)
		cx.emit('window.activate', opened, {})
	} else {
		original_error = err.msg()
		cx.log_error('Failed to restore active workspace: ${original_error}')
		for group in saved.state.project_groups {
			if fallback := Workspace.new_local(group.key.paths, app_state, none, {}, .activate, mut cx) {
				window_id = fallback.window_id
				break
			} else {
				cx.log_error('Fallback project group also failed: ${err.msg()}')
			}
		}
		if window_id == 0 { return error(original_error) }
	}
	apply_restored_multiworkspace_state(window_id, saved.state, mut cx)
	for mut window in cx.windows { if window.id == window_id { window.active = true } }
	cx.emit('window.activate', window_id, {})
	return window_id
}

pub fn open_saved_workspace(saved SessionWorkspace, app_state AppState, keeps_saved_state bool, mut cx WorkspaceContext) !u64 {
	if saved.paths.len == 0 {
		return open_workspace_by_id(saved.workspace_id, app_state, none, keeps_saved_state, mut cx)
	}
	if keeps_saved_state { cx.local_open_inputs.init_action = 'keep_saved_state_while_restoring' }
	result := Workspace.new_local(saved.paths, app_state, none, {}, .add, mut cx)!
	return result.window_id
}

fn project_group_key_string(key &ProjectGroupKey) string {
	mut host := 'local'
	if remote := key.host { host = remote_connection_key(remote) }
	mut paths := key.paths.clone()
	paths.sort()
	return host + ':' + paths.join('\n')
}

pub fn apply_restored_multiworkspace_state(window_id u64, saved MultiWorkspaceState, mut cx WorkspaceContext) {
	mut result := saved.clone()
	if saved.project_groups.len > 0 {
		mut resolved_groups := []SerializedProjectGroupState{}
		mut keys := map[string]bool{}
		for group in saved.project_groups {
			if group.key.paths.len == 0 { continue }
			// Resolve linked worktrees to their main-repository paths, normalizing
			// and deduplicating stale project-group keys from previous sessions.
			mut paths := []string{}
			for path in group.key.paths {
				mut resolved := path.clone()
				if group.key.host == none {
					if common := cx.persistence.repo_common_dirs[path] {
						if !cx.persistence.submodule_git_dirs[common] {
							if main_path := cx.persistence.repo_identity_paths[common] {
								resolved = main_path.clone()
							}
						}
					}
				}
				if resolved !in paths { paths << resolved.clone() }
			}
			key := ProjectGroupKey{ host: group.key.host, paths: paths }
			serialized_key := project_group_key_string(key)
			if !keys[serialized_key] {
				resolved_groups << SerializedProjectGroupState{ key: key, expanded: group.expanded }
				keys[serialized_key] = true
			}
		}
		result.project_groups = resolved_groups.clone()
		cx.emit('multi_workspace.restore_project_groups', window_id, {
			'count': resolved_groups.len.str()
		})
	}
	if saved.sidebar_open { cx.emit('multi_workspace.restore_open_sidebar', window_id, {}) }
	if sidebar := saved.sidebar_state {
		cx.emit('sidebar.restore_serialized_state', window_id, {
			'state': sidebar
		})
		cx.emit('multi_workspace.serialize', window_id, {})
	}
	cx.persistence.window_states[window_id] = result.clone()
}

pub fn restore_native_window_state(window_id u64, id WorkspaceId, mut cx WorkspaceContext) {
	if cx.bounds_env_override || window_bounds_env_override(cx) != none { return }
	saved := cx.persistence.native_windows[id.value] or { return }
	display := saved.display or { return }
	state := saved.state or { return }
	if display !in cx.display_ids { return }
	for mut window in cx.windows {
		if window.id == window_id { window.native_state = state.clone() }
	}
	cx.emit('window.restore_native_state', window_id, {
		'state': state
	})
}

pub fn get_any_active_multi_workspace(app_state AppState, mut cx WorkspaceContext) !u64 {
	// Find an existing workspace to focus and show the call controls.
	if active := activate_any_workspace_window(mut cx) { return active }
	Workspace.new_local([], app_state, none, {}, .activate, mut cx)!
	return activate_any_workspace_window(mut cx) or { return error('could not open zed') }
}

pub fn activate_any_workspace_window(mut cx WorkspaceContext) ?u64 {
	for window in cx.windows {
		if window.active && !window.removed && ordered_workspace_ids(window.id, cx).len > 0 {
			return window.id
		}
	}
	for i, window in cx.windows {
		if !window.removed && ordered_workspace_ids(window.id, cx).len > 0 {
			cx.windows[i].active = true
			cx.emit('window.activate', window.id, {})
			return window.id
		}
	}
	return none
}

pub fn reload(mut cx WorkspaceContext) {
	// Prompt an active window first when several windows have unsaved changes.
	ids := ordered_window_ids(cx)
	if cx.persistence.confirm_quit && ids.len > 0 {
		key := 'restart:${ids[0]}'
		answer := cx.persistence.prompt_answers[key] or {
			cx.emit('window.prompt', ids[0], {
				'key':     key
				'level':   'info'
				'message': 'Are you sure you want to restart?'
				'answers': 'Restart|Cancel'
			})
			if !cx.persistence.pending_flows.any(it.kind == 'reload') {
				cx.persistence.pending_flows << PendingPersistenceFlow{ id: cx.allocate_id(), kind: 'reload', stage: 'confirm_restart', window_id: ids[0] }
			}
			return
		}
		if answer != 0 { return }
	}
	cx.persistence.reload_requested = true
	if !prepare_windows_to_quit(ids, mut cx) {
		if cx.persistence.quit_preparation == none { cx.persistence.reload_requested = false }
		return
	}
	cx.persistence.reload_requested = false
	cx.emit('application.restart', 0, {})
}

pub fn prepare_windows_to_quit(window_ids []u64, mut cx WorkspaceContext) bool {
	// A cancelled save prompt keeps the application open. Pending prompts keep
	// their continuation, instead of being mistaken for cancellation.
	mut state := QuitPreparation{ window_ids: window_ids.clone() }
	if existing := cx.persistence.quit_preparation {
		if existing.window_ids == window_ids { state = existing.clone() }
	}
	if !state.flushing {
		for state.index < state.window_ids.len {
			id := state.window_ids[state.index]
			if prepared := prepare_window_to_close(id, .quit, mut cx) {
				if prepared {
					state.prepared << id
					state.index++
				} else {
					state.cancelled = true
					break
				}
			} else {
				if err.msg().starts_with('pending:') {
					cx.persistence.quit_preparation = state.clone()
					return false
				}
				cx.log_error('failed to prepare window ${id} to close before quitting: ${err.msg()}')
				state.cancelled = true
				break
			}
		}
		// Flush before removal or exit so session/window identities reach the DB.
		state.tasks = flush_windows_serialization(if state.cancelled {
			state.prepared.clone()
		} else {
			state.window_ids.clone()
		}, mut cx)
		state.flushing = true
	}
	if !state.tasks.all(it in cx.persistence.completed_task_ids) {
		cx.persistence.quit_preparation = state.clone()
		return false
	}
	cx.persistence.quit_preparation = none
	if state.cancelled {
		for id in state.prepared {
			for mut window in cx.windows { if window.id == id { window.removed = true } }
			cx.emit('window.remove', id, {})
		}
		return false
	}
	return true
}

pub fn prepare_window_to_close(window_id u64, close_intent CloseIntent, mut cx WorkspaceContext) !bool {
	index := cx.window_index(window_id)
	if index < 0 || cx.windows[index].removed { return true }
	mut window := cx.windows[index].clone()
	if close_intent == .quit { window.active = true }
	mut state := cx.persistence.window_preparations[window_id] or {
		WindowPreparation{
			window_id:         window_id
			intent:            close_intent
			originally_active: cx.persistence.active_workspace_ids[window_id]
			workspace_ids:     ordered_workspace_ids(window_id, cx)
		}
	}
	if state.completed {
		if state.error_message != '' { return error(state.error_message) }
		return state.allowed
	}
	for state.index < state.workspace_ids.len {
		id := state.workspace_ids[state.index]
		wi := cx.workspace_index(id)
		if wi < 0 {
			state.index++
			continue
		}
		mut view := cx.workspaces[wi].clone()
		if message := cx.persistence.prepare_errors[id] {
			state.error_message = 'preparing workspace ${id} to close: ${message}'
			state.allowed = false
			break
		}
		if answer := cx.persistence.prepare_results[id] {
			state.allowed = answer
		} else {
			mut operation_id := state.pending_close_id or { u64(0) }
			if operation_id == 0 {
				operation_id = view.prepare_to_close(close_intent, mut window, mut cx)
				state.pending_close_id = operation_id
			}
			cx.workspaces[wi] = view.clone()
			pending := view.item_ops.closes[operation_id] or {
				cx.persistence.window_preparations[window_id] = state.clone()
				cx.windows[index] = window.clone()
				return error('pending: preparing window ${window_id}')
			}
			if !pending.completed {
				cx.persistence.window_preparations[window_id] = state.clone()
				cx.windows[index] = window.clone()
				return error('pending: preparing window ${window_id}')
			}
			state.allowed = pending.allowed
		}
		state.pending_close_id = none
		if !state.allowed { break }
		state.index++
	}
	// Restore the workspace the user focused, rather than the last prepared one.
	// A failed preparation clears every workspace's removing flag.
	if !state.allowed {
		for mut view in cx.workspaces {
			if view.id in state.workspace_ids { view.removing = false }
		}
	}
	cx.persistence.active_workspace_ids[window_id] = state.originally_active
	window.workspace_id = state.originally_active
	cx.windows[index] = window.clone()
	cx.emit('multi_workspace.activate', window_id, {
		'workspace_id': state.originally_active.str()
	})
	state.completed = true
	cx.persistence.window_preparations[window_id] = state.clone()
	if state.error_message != '' { return error(state.error_message) }
	return state.allowed
}

// The host calls this after a real serialization task completes. Exit/restart
// and removal continue only after all collected writes have completed.
pub fn complete_persistence_task(task_id u64, failure string, mut cx WorkspaceContext) {
	if task_id !in cx.persistence.completed_task_ids {
		cx.persistence.completed_task_ids << task_id
	}
	if failure != '' {
		cx.persistence.task_errors[task_id] = failure.clone()
		cx.log_error(failure)
	}
	resume_quit_preparation(mut cx)
}

// Also call after completing an item/call prompt in an owned Workspace value.
pub fn resume_quit_preparation(mut cx WorkspaceContext) {
	state := cx.persistence.quit_preparation or { return }
	ready := prepare_windows_to_quit(state.window_ids, mut cx)
	if ready && cx.persistence.reload_requested {
		cx.persistence.reload_requested = false
		cx.emit('application.restart', 0, {})
	} else if cx.persistence.quit_preparation == none {
		cx.persistence.reload_requested = false
	}
}

pub fn flush_windows_serialization(window_ids []u64, mut cx WorkspaceContext) []u64 {
	tasks := collect_flush_tasks(window_ids, mut cx)
	if tasks.len > 0 {
		cx.emit('tasks.join_all', 0, {
			'tasks': tasks.map(it.str()).join(',')
		})
	}
	return tasks
}

pub fn flush_windows_serialization_on_quit(mut cx WorkspaceContext) []u64 {
	ids := ordered_window_ids(cx)
	return flush_windows_serialization(ids, mut cx)
}

pub fn collect_flush_tasks(window_ids []u64, mut cx WorkspaceContext) []u64 {
	mut tasks := []u64{}
	for window_id in window_ids {
		index := cx.window_index(window_id)
		if index < 0 {
			cx.log_error('flushing pending serialization for window ${window_id}: window not available')
			continue
		}
		mut window := cx.windows[index].clone()
		ids := ordered_workspace_ids(window_id, cx)
		for id in ids {
			wi := cx.workspace_index(id)
			if wi < 0 { continue }
			mut self := cx.workspaces[wi].clone()
			tasks << self.flush_serialization(mut window, mut cx)
			cx.workspaces[wi] = self.clone()
		}
		cx.windows[index] = window.clone()
		cx.emit('multi_workspace.flush_serialization', window_id, {})
	}
	return tasks
}
