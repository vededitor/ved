// SPDX-License-Identifier: GPL-3.0-or-later
module workspace

import json2

pub struct StopRestoringOnDrop {}

// V's explicit deferred cleanup replaces the Rust guard's Drop implementation.
pub fn (guard StopRestoringOnDrop) drop(mut view Workspace) {
	view.restoring_workspace = false
	view.restoring_from = none
}

pub struct PendingOpenItems implements IClone {
pub mut:
	serialized ?SerializedWorkspace
	paths      []ResolvedOpenPath
	results    []PathOpenResult
}

pub fn open_items(mut view Workspace, serialized ?SerializedWorkspace, paths []ResolvedOpenPath, mut window Window, mut cx WorkspaceContext) ![]PathOpenResult {
	guard := StopRestoringOnDrop{}
	mut project_paths := []?ProjectPath{}
	for path in paths { project_paths << path.project_path }
	mut batch := PendingOpenItems{ results: []PathOpenResult{len: paths.len} }
	mut restored_paths := map[string]bool{}
	if saved := serialized {
		if view.keeps_saved_state_while_restoring {
			view.restoring_workspace = true
			view.restoring_from = saved.clone()
		}
		batch.results = view.load_workspace(saved.clone(), project_paths, mut window, mut cx) or {
			if err.msg().contains('pending') {
				view.ui.open_items_request = PendingOpenItems{ serialized: saved.clone(), paths: paths.clone() }
			} else {
				guard.drop(mut view)
			}
			return err
		}
		for result in batch.results.clone() {
			if item := result.item {
				if path := item.project_path { restored_paths[path.key()] = true }
			}
		}
	}
	if batch.results.len != paths.len {
		guard.drop(mut view)
		return error('restored item count does not match requested paths')
	}
	mut pending := false
	for index, path in paths {
		if project_path := path.project_path {
			if project_path.key() in restored_paths { continue }
		}
		result := open_requested_item(mut view, path, mut window, mut cx)
		pending = pending || result.pending
		batch.results[index] = result.clone()
	}
	if pending {
		view.ui.open_items_request = PendingOpenItems{ paths: paths.clone(), results: batch.results.clone() }
	} else {
		view.ui.open_items_request = none
		guard.drop(mut view)
	}
	return batch.results.clone()
}

pub fn (mut self Workspace) resume_open_items(mut window Window, mut cx WorkspaceContext) ![]PathOpenResult {
	request := self.ui.open_items_request or { return error('no pending open-items operation') }
	if request.serialized != none {
		return open_items(mut self, request.serialized, request.paths.clone(), mut window, mut cx)
	}
	mut resumed := request.clone()
	// Completed tasks keep their original indexed results. Resumption must not
	// reopen or refocus files that already finished while another task waited.
	for index, previous in request.results {
		if previous.pending {
			resumed.results[index] = open_requested_item(mut self, request.paths[index], mut window, mut cx)
		}
	}
	if resumed.results.any(it.pending) {
		self.ui.open_items_request = resumed.clone()
	} else {
		self.ui.open_items_request = none
		StopRestoringOnDrop{}.drop(mut self)
	}
	return resumed.results.clone()
}

fn open_requested_item(mut view Workspace, path ResolvedOpenPath, mut window Window, mut cx WorkspaceContext) PathOpenResult {
	mut maybe_path := path.project_path
	if path.pending && maybe_path == none {
		maybe_path = view.project.project_path_for_absolute_path(path.abs_path)
		if maybe_path == none {
			return PathOpenResult{ path: path.abs_path.clone(), pending: true }
		}
	}
	file_path := maybe_path or { return PathOpenResult{ path: path.abs_path.clone() } }
	// Directories already became worktrees. This stage opens files only.
	mut is_dir := false
	if metadata := view.project.metadata[path.abs_path] {
		is_dir = metadata.is_dir
	} else if metadata := cx.persistence.metadata[path.abs_path] {
		is_dir = metadata.is_dir
	}
	if is_dir { return PathOpenResult{ path: path.abs_path.clone(), directory: true } }
	item := view.open_path(file_path.clone(), none, true, mut window, mut cx) or {
		pending := err.msg().contains('pending')
		return PathOpenResult{
			path:    path.abs_path.clone()
			error:   if pending {
				''
			} else {
				err.msg()
			}
			pending: pending
		}
	}
	return PathOpenResult{ path: path.abs_path.clone(), item: item.clone() }
}

pub fn notify_if_database_failed(window_id u64, mut cx WorkspaceContext) {
	if !cx.all_file_databases_failed { return }
	window_index := cx.window_index(window_id)
	if window_index < 0 { return }
	index := cx.workspace_index(cx.windows[window_index].workspace_id)
	if index < 0 { return }
	mut view := cx.workspaces[index].clone()
	if !view.notifications.any(it.id == 'database_failed') {
		id := cx.allocate_id()
		view.notifications << WorkspaceNotification{ id: 'database_failed', view_id: id, message: 'Failed to load the database file.', severity: 'error' }
		cx.emit('notification.configure_action', id, {
			'label':  'File an Issue'
			'icon':   'plus'
			'action': 'FileBugReport'
		})
		cx.workspaces[index] = view
	}
}

pub struct WorkspacePosition {
pub mut:
	window_bounds   ?Bounds
	display         ?string
	centered_layout bool
}

pub fn remote_workspace_position_from_db(connection RemoteConnectionOptions, paths []string, mut cx WorkspaceContext) !WorkspacePosition {
	key := remote_connection_key(connection)
	if message := cx.database_errors[key] {
		return error('fetching serialized ssh project: ${message}')
	}
	cx.emit('database.get_or_create_remote_connection', 0, {
		'connection': key.clone()
	})
	mut requested := paths.clone()
	requested.sort()
	mut saved := ?SerializedWorkspace(none)
	for _, record in cx.persistence.workspaces {
		if remote := record.location.remote {
			mut roots := record.paths.clone()
			roots.sort()
			if matches_remote_location(remote, connection) && roots == requested {
				saved = record.clone()
				break
			}
		}
	}
	mut result := WorkspacePosition{}
	mut restored_bounds := ?Bounds(none)
	mut restored_display := ?string(none)
	if record := saved {
		result.centered_layout = record.centered_layout
		if display := record.display {
			if bounds := record.window_bounds {
				restored_bounds = bounds
				restored_display = display.clone()
			}
		}
	}
	if bounds := window_bounds_env_override(cx) {
		result.window_bounds = bounds
		return result
	}
	if bounds := restored_bounds {
		result.window_bounds = bounds
		result.display = restored_display
		return result
	}
	if display := cx.persistence.default_display {
		if bounds := cx.persistence.default_bounds {
			result.window_bounds = bounds
			result.display = display.clone()
		}
	}
	return result
}

pub fn with_active_or_new_workspace(callback string, mut cx WorkspaceContext) {
	if active := cx.active_window_id {
		index := cx.window_index(active)
		if index >= 0 && cx.windows[index].multi_workspace {
			task := cx.allocate_id()
			cx.deferred_workspace_callbacks[task] = DeferredWorkspaceCallback{ window_id: active, callback: callback.clone() }
			cx.emit('ui.defer_workspace_callback', cx.windows[index].workspace_id, {
				'task_id':   task.str()
				'callback':  callback.clone()
				'window_id': active.str()
			})
			return
		}
	}
	app := AppState.global(cx) or {
		cx.log_error(err.msg())
		return
	}
	open_new(OpenOptions.default(), app.clone(), callback, mut cx) or { cx.log_error(err.msg()) }
}

pub struct DeferredWorkspaceCallback implements IClone {
pub mut:
	window_id u64
	callback  string
}

pub fn complete_deferred_workspace_callback(task_id u64, mut cx WorkspaceContext) {
	request := cx.deferred_workspace_callbacks[task_id] or { return }
	cx.deferred_workspace_callbacks.delete(task_id)
	index := cx.window_index(request.window_id)
	if index < 0 || cx.windows[index].removed { return }
	// The Rust deferred closure reads MultiWorkspace when it executes. Resolve
	// the current workspace now, since activation may have changed meanwhile.
	workspace_id := cx.windows[index].workspace_id
	if cx.workspace_index(workspace_id) < 0 { return }
	cx.emit('workspace.callback', workspace_id, {
		'callback':  request.callback.clone()
		'window_id': request.window_id.str()
	})
}

pub struct LegacyPanelState {
pub mut:
	width  ?f64
	height ?f64
}

// Read a panel's legacy pixel size and delete its old key. The migration runs
// once per panel per workspace; invalid JSON or a missing dimension stays put.
pub fn load_legacy_panel_size(panel_key string, position DockPosition, view &Workspace, mut cx WorkspaceContext) ?f64 {
	mut workspace_id := ''
	if id := view.database_id {
		workspace_id = id.value.str()
	} else {
		workspace_id = view.session_id or { return none }
	}
	key := match panel_key {
		'ProjectPanel', 'OutlinePanel', 'GitPanel' { '${panel_key}-"${workspace_id}"' }
		'TerminalPanel' { '"TerminalPanel"-"${workspace_id}"' }
		else { return none }
	}
	text := cx.legacy_kvp[key] or { return none }
	state := json2.decode[LegacyPanelState](text) or {
		cx.log_error(err.msg())
		return none
	}
	size := if position == .bottom {
		state.height or { return none }
	} else {
		state.width or { return none }
	}
	cx.legacy_kvp.delete(key)
	cx.emit('database.delete_legacy_kvp', view.id, {
		'key': key
	})
	return size
}
