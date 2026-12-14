// SPDX-License-Identifier: GPL-3.0-or-later
module workspace

import strconv

pub fn matches_remote_location(connection &RemoteConnectionOptions, requested &RemoteConnectionOptions) bool {
	if connection.kind != requested.kind { return false }
	return match connection.kind {
		'ssh' {
			connection.host == requested.host && connection.user == requested.user && connection.port == requested.port
		}
		// The WSL username is not consistently populated; ignore it here.
		'wsl' { connection.distro_name == requested.distro_name }
		'docker' { connection.container_id == requested.container_id }
		else { false }
	}
}

pub fn matches_requested_host(project &Project, requested &ProjectHost) bool {
	if requested_remote := requested.remote {
		connection := project.remote_connection or { return false }
		if !matches_remote_location(connection, requested_remote) { return false }
		return match connection.kind {
			// SSH args may override host/user; an absent list equals an empty one.
			'ssh' { connection.args == requested_remote.args }
			'docker' { connection.remote_user == requested_remote.remote_user }
			else { true }
		}
	}
	return project.local
}

pub fn workspace_windows_for_location(location SerializedWorkspaceLocation, cx &WorkspaceContext) []u64 {
	mut ids := []u64{}
	for window in cx.windows {
		if window.removed { continue }
		for ws in cx.workspaces {
			if !workspace_belongs_to_window(ws, window.id, cx) { continue }
			if remote := location.remote {
				if connection := ws.project.remote_connection {
					if matches_remote_location(connection, remote) {
						ids << window.id
						break
					}
				}
			} else if ws.project.local && ws.project.remote_connection == none {
				ids << window.id
				break
			}
		}
	}
	return ids
}

fn workspace_belongs_to_window(self &Workspace, window_id u64, cx &WorkspaceContext) bool {
	if ids := cx.persistence.window_workspace_ids[window_id] { return self.id in ids }
	if id := self.multi_workspace { return id == window_id }
	for window in cx.windows { if window.id == window_id { return window.workspace_id == self.id } }
	return false
}

fn ordered_window_ids(cx &WorkspaceContext) []u64 {
	mut ids := []u64{}
	for window in cx.windows {
		if window.active && !window.removed {
			ids << window.id
			break
		}
	}
	for window in cx.windows { if !window.removed && window.id !in ids { ids << window.id } }
	return ids
}

fn ordered_workspace_ids(window_id u64, cx &WorkspaceContext) []u64 {
	mut ids := []u64{}
	active := cx.persistence.active_workspace_ids[window_id]
	if active != 0 { ids << active }
	for ws in cx.workspaces {
		if ws.id !in ids && workspace_belongs_to_window(ws, window_id, cx) { ids << ws.id }
	}
	return ids
}

pub fn preferred_workspace_target(host &ProjectHost, visible OpenVisible, cx &WorkspaceContext) ?WorkspaceOpenTarget {
	for window_id in ordered_window_ids(cx) {
		for workspace_id in ordered_workspace_ids(window_id, cx) {
			index := cx.workspace_index(workspace_id)
			if index >= 0 && matches_requested_host(cx.workspaces[index].project, host) {
				return WorkspaceOpenTarget{ window_id: window_id, workspace_id: workspace_id, visible: visible }
			}
		}
	}
	return none
}

// ssh:// paths arrive unconverted because remote path styles differ. Convert
// each candidate's own copy; a fresh connection receives the original paths.
pub fn paths_for_candidate(paths []string, host &ProjectHost, path_style string) []string {
	mut result := []string{}
	for path in paths {
		if host.remote != none && path_style == 'windows' {
			mut converted := path.clone()
			if converted.len >= 3 && converted[0] == `/` && converted[2] == `:` {
				converted = converted[1..].clone()
			}
			result << converted.replace('/', '\\')
		} else {
			result << path.clone()
		}
	}
	return result
}

fn project_path_visibility(project &Project, paths []string, matching WorkspaceMatching) ?bool {
	if paths.len == 0 { return none }
	mut all_visible := true
	for path in paths {
		mut matched := false
		mut visible := false
		for tree in project.worktrees {
			if relative := strip_path_prefix(path, tree.abs_path) {
				if matching == .match_subpaths && relative == '' { continue }
				mut accepted := true
				if matching == .match_exact && relative != '' {
					entry := tree.entry_for_path(relative) or { continue }
					accepted = !entry.is_dir
				}
				if accepted {
					matched = true
					visible = visible || tree.visible
				}
			}
		}
		if !matched { return none }
		all_visible = all_visible && visible
	}
	return all_visible
}

pub fn find_existing_workspace(abs_paths []string, options &OpenOptions, host &ProjectHost, mut cx WorkspaceContext) ?WorkspaceOpenTarget {
	if options.workspace_matching == .none { return none }
	mut existing := ?WorkspaceOpenTarget(none)
	mut best_priority := -1
	for window_id in ordered_window_ids(cx) {
		window_index := cx.window_index(window_id)
		active := window_index >= 0 && cx.windows[window_index].active
		for workspace_id in ordered_workspace_ids(window_id, cx) {
			index := cx.workspace_index(workspace_id)
			if index < 0 { continue }
			project := cx.workspaces[index].project.clone()
			if !matches_requested_host(project, host) { continue }
			paths := paths_for_candidate(abs_paths, host, project.path_style)
			if visible := project_path_visibility(project, paths, options.workspace_matching) {
				priority := (if visible { 2 } else { 0 }) + (if active { 1 } else { 0 })
				if priority > best_priority {
					existing = WorkspaceOpenTarget{ window_id: window_id, workspace_id: workspace_id, visible: .all }
					best_priority = priority
				}
			}
		}
	}
	if existing == none && options.workspace_matching == .match_subdirectory {
		existing = preferred_workspace_target(host, .all, cx)
	}
	mut all_files := false
	if target := existing {
		index := cx.workspace_index(target.workspace_id)
		if index >= 0 {
			project := cx.workspaces[index].project.clone()
			paths := paths_for_candidate(abs_paths, host, project.path_style)
			all_files = true
			for path in paths {
				for tree in project.worktrees {
					if relative := strip_path_prefix(path, tree.abs_path) {
						if entry := tree.entry_for_path(relative) {
							if entry.is_dir { all_files = false }
						}
					}
				}
			}
		}
	}
	if options.wait && existing != none && all_files {
		if preferred := preferred_workspace_target(host, .none, cx) { existing = preferred.clone() }
	}
	return existing
}

fn activate_workspace_target(target WorkspaceOpenTarget, mut cx WorkspaceContext) {
	cx.persistence.active_workspace_ids[target.window_id] = target.workspace_id
	for mut window in cx.windows {
		window.active = window.id == target.window_id
		if window.active { window.workspace_id = target.workspace_id }
	}
	cx.emit('multi_workspace.activate', target.window_id, {
		'workspace_id': target.workspace_id.str()
	})
}

// Opens a workspace by its DB ID, including empty workspaces with unsaved content.
pub fn open_workspace_by_id(id WorkspaceId, app_state AppState, requesting_window ?u64, keeps_saved_state bool, mut cx WorkspaceContext) !u64 {
	serialized := cx.persistence.workspaces[id.value] or {
		cx.emit('database.workspace_for_id', 0, {
			'database_id': id.value.str()
		})
		return error('Workspace ${id.value} not found')
	}
	mut window := Window{}
	if requested := requesting_window {
		index := cx.window_index(requested)
		if index < 0 { return error('requesting window no longer exists') }
		window = cx.windows[index].clone()
	} else {
		window = Window{ id: cx.allocate_id() }
		if bounds := window_bounds_env_override(cx) {
			window.bounds = bounds
		} else if display := serialized.display {
			if bounds := serialized.window_bounds {
				window.bounds = bounds
				window.display_uuid = display.clone()
			} else if bounds := cx.persistence.default_bounds {
				window.bounds = bounds
				window.display_uuid = cx.persistence.default_display
			}
		} else if bounds := cx.persistence.default_bounds {
			window.bounds = bounds
			window.display_uuid = cx.persistence.default_display
		}
		cx.emit('window.open', window.id, {
			'source': 'saved_workspace'
		})
	}
	project := Project{ id: cx.allocate_id(), local: true }
	cx.emit('project.create_local', project.id, {
		'init_worktree_trust': 'true'
	})
	mut self := Workspace.new(id, project, app_state, mut window, mut cx)
	self.centered_layout = serialized.centered_layout
	self.keeps_saved_state_while_restoring = keeps_saved_state
	self.multi_workspace = window.id
	window.workspace_id = self.id
	// Keep the entity alive while serialized items are loading.
	retain_workspace_state(self, window, mut cx)
	notify_if_database_failed(window.id, mut cx)
	spec := PendingWorkspaceOpen{ workspace_id: self.id, window_id: window.id, kind: 'saved' }
	// Restore the items from the serialized workspace.
	opened := open_items(mut self, serialized.clone(), []ResolvedOpenPath{}, mut window, mut cx) or {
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
	self.serialize_workspace(mut window, mut cx)
	retain_workspace_state(self, window, mut cx)
	return window.id
}

pub fn open_paths(abs_paths []string, app_state AppState, options OpenOptions, mut cx WorkspaceContext) !OpenResult {
	return open_paths_ready(abs_paths, app_state, options, [], false, mut cx)
}

fn open_paths_ready(abs_paths []string, app_state AppState, options OpenOptions, completed_metadata []FileMetadata, metadata_complete bool, mut cx WorkspaceContext) !OpenResult {
	mut target := if metadata_complete {
		?WorkspaceOpenTarget(none)
	} else {
		find_existing_workspace(abs_paths, options, ProjectHost{}, mut cx)
	}
	mut creation_window := options.requesting_window
	// If nothing contains the paths and all successful metadata reads are files,
	// prefer an existing local workspace, starting with the active window.
	if options.should_reuse_existing_window() && target == none {
		mut metadata_results := completed_metadata.clone()
		if !metadata_complete {
			metadata_results = []FileMetadata{len: abs_paths.len}
			mut missing := []int{}
			for index, path in abs_paths {
				if metadata := cx.persistence.metadata[path] {
					metadata_results[index] = metadata.clone()
				} else {
					missing << index
				}
			}
			if missing.len > 0 {
				id := cx.allocate_id()
				mut operation := OpenPathsMetadataOperation{ id: id, paths: abs_paths.clone(), app_state: app_state.clone(), options: options.clone(), results: metadata_results.clone() }
				for index in missing {
					request_id := cx.allocate_id()
					operation.requests[request_id] = index
					cx.emit('filesystem.metadata', app_state.fs_id, {
						'path':         abs_paths[index].clone()
						'operation_id': id.str()
						'request_id':   request_id.str()
					})
				}
				cx.persistence.open_paths_metadata[id] = operation.clone()
				return error('pending: open paths metadata ${id}')
			}
		}
		mut all_files := true
		// Completed error/missing results are filtered as in join_all.filter_map;
		// an absent response is never treated as a completed missing-file result.
		for metadata in metadata_results {
			if metadata.error_message == '' && metadata.exists && metadata.is_dir {
				all_files = false
			}
		}
		if all_files { target = preferred_workspace_target(ProjectHost{}, .none, cx) }
	}
	// Directory fallback follows the sidebar setting. A requesting_window was
	// already chosen by the caller, so do not open its sidebar as a side effect.
	if options.should_reuse_existing_window() && target == none && creation_window == none && options.add_dirs_to_sidebar {
		candidates := workspace_windows_for_location(SerializedWorkspaceLocation{}, cx)
		for id in ordered_window_ids(cx) {
			if id in candidates && cx.persistence.multi_workspace_enabled[id] {
				creation_window = id
				break
			}
		}
		if id := creation_window {
			if cx.persistence.threads_sidebar_auto_open {
				cx.emit('multi_workspace.open_sidebar', id, {})
			} else {
				// Opening the sidebar pins the workspace being left; retain it when
				// the sidebar stays closed, so it remains in the window.
				cx.emit('multi_workspace.retain_active_workspace', id, {})
			}
		}
	}
	if reuse := target {
		activate_workspace_target(reuse, mut cx)
		wi := cx.workspace_index(reuse.workspace_id)
		window_index := cx.window_index(reuse.window_id)
		if wi < 0 || window_index < 0 { return error('workspace target no longer exists') }
		mut self := cx.workspaces[wi].clone()
		mut window := cx.windows[window_index].clone()
		if options.open_in_dev_container { self.open_in_dev_container = true }
		items := self.open_paths(abs_paths, OpenOptions{ visible: reuse.visible }, none, mut window, mut cx)
		for result in items {
			if result.error != '' && !result.pending {
				cx.emit('notification.error', self.id, {
					'message': 'Error: ${result.error}'
				})
			}
		}
		cx.workspaces[wi] = self.clone()
		cx.windows[window_index] = window.clone()
		return OpenResult{ window_id: window.id, workspace_id: self.id, opened_items: items }
	}
	if options.open_in_dev_container {
		cx.local_open_inputs.init_action = 'set_open_in_dev_container'
	}
	environment := (options.env or { map[string]string{} }).clone()
	result := Workspace.new_local(abs_paths, app_state, creation_window, environment, options.open_mode, mut cx)!
	for mut window in cx.windows { if window.id == result.window_id { window.active = true } }
	cx.emit('window.activate', result.window_id, {})
	return result
}

// Metadata reads launched together retain their original positions, including
// repeated paths, and the fallback decision waits for every completion.
pub fn complete_open_paths_metadata(operation_id u64, request_id u64, metadata FileMetadata, mut cx WorkspaceContext) !OpenResult {
	mut operation := cx.persistence.open_paths_metadata[operation_id] or { return error('open paths metadata operation not found') }
	index := operation.requests[request_id] or { return error('stale open paths metadata completion') }
	operation.results[index] = metadata.clone()
	operation.requests.delete(request_id)
	cx.persistence.metadata[operation.paths[index]] = metadata.clone()
	cx.persistence.open_paths_metadata[operation_id] = operation.clone()
	return resume_open_paths_metadata(operation_id, mut cx)
}

pub fn resume_open_paths_metadata(operation_id u64, mut cx WorkspaceContext) !OpenResult {
	mut operation := cx.persistence.open_paths_metadata[operation_id] or { return error('open paths metadata operation not found') }
	if operation.stage == 'failed' { return error(operation.error) }
	if operation.stage == 'complete' {
		return operation.result or { return error('completed path opening has no result') }
	}
	if operation.requests.len > 0 { return error('pending: open paths metadata ${operation_id}') }
	if operation.stage == 'metadata' {
		previous_ids := cx.workspaces.map(it.id)
		opened := open_paths_ready(operation.paths.clone(), operation.app_state.clone(), operation.options.clone(), operation.results.clone(), true, mut cx) or {
			if err.msg().contains('pending') {
				for candidate in cx.workspaces {
					if candidate.id !in previous_ids {
						if pending := cx.persistence.pending_workspace_opens[candidate.id] {
							operation.workspace_id = candidate.id
							operation.window_id = pending.window_id
							operation.stage = 'workspace'
							break
						}
					}
				}
				cx.persistence.open_paths_metadata[operation_id] = operation.clone()
				return error(err.msg())
			}
			operation.stage = 'failed'
			operation.error = err.msg()
			cx.persistence.open_paths_metadata[operation_id] = operation.clone()
			return error(operation.error)
		}
		operation.result = opened.clone()
		operation.workspace_id = opened.workspace_id
		operation.window_id = opened.window_id
		if opened.opened_items.any(it.pending) {
			operation.stage = 'items'
			wi := cx.workspace_index(opened.workspace_id)
			if wi >= 0 {
				mut latest := u64(0)
				for batch_id, batch in cx.workspaces[wi].item_ops.open_batches {
					if batch.paths == operation.paths && batch_id > latest { latest = batch_id }
				}
				if latest > 0 { operation.open_batch_id = latest }
			}
		} else {
			operation.stage = 'complete'
		}
		cx.persistence.open_paths_metadata[operation_id] = operation.clone()
		return opened
	}
	if operation.stage == 'workspace' {
		id := operation.workspace_id or { return error('pending path-opening workspace identity is missing') }
		opened := complete_workspace_open(id, mut cx) or {
			if !err.msg().contains('pending') {
				operation.stage = 'failed'
				operation.error = err.msg()
				cx.persistence.open_paths_metadata[operation_id] = operation.clone()
			}
			return error(err.msg())
		}
		operation.result = opened.clone()
		if !opened.opened_items.any(it.pending) {
			operation.stage = 'complete'
			for mut window in cx.windows {
				if window.id == opened.window_id { window.active = true }
			}
			cx.emit('window.activate', opened.window_id, {})
		}
		cx.persistence.open_paths_metadata[operation_id] = operation.clone()
		return opened
	}
	workspace_id := operation.workspace_id or { return error('path-opening workspace identity is missing') }
	window_id := operation.window_id or { return error('path-opening window identity is missing') }
	wi := cx.workspace_index(workspace_id)
	window_index := cx.window_index(window_id)
	if wi < 0 || window_index < 0 { return error('path-opening target was closed') }
	mut view := cx.workspaces[wi].clone()
	mut window := cx.windows[window_index].clone()
	view.resume_open_batches(mut window, mut cx)
	retain_workspace_state(view, window, mut cx)
	batch_id := operation.open_batch_id or { return error('pending path-opening batch identity is missing') }
	batch := view.item_ops.open_batches[batch_id] or { return error('pending path-opening batch was released') }
	opened := OpenResult{ workspace_id: workspace_id, window_id: window_id, opened_items: batch.results.clone() }
	operation.result = opened.clone()
	if batch.completed && !batch.results.any(it.pending) {
		operation.stage = 'complete'
		active_id := cx.persistence.active_workspace_ids[window_id]
		for result in batch.results {
			if result.error != '' {
				cx.emit('notification.error', active_id, {
					'message': 'Error: ${result.error}'
				})
			}
		}
	}
	cx.persistence.open_paths_metadata[operation_id] = operation.clone()
	return opened
}

pub fn open_new(options OpenOptions, app_state AppState, init_action string, mut cx WorkspaceContext) ! {
	cx.local_open_inputs.init_action = init_action.clone()
	environment := (options.env or { map[string]string{} }).clone()
	result := Workspace.new_local([], app_state, options.requesting_window, environment, options.open_mode, mut cx)!
	for mut window in cx.windows { if window.id == result.window_id { window.active = true } }
	cx.emit('window.activate', result.window_id, {})
}

// Each external await retains its own request identity. A queued create or save
// is not a completed write, and a late completion cannot advance another stage.
pub fn create_and_open_local_file(mut self Workspace, path string, default_content string, mut window Window, mut cx WorkspaceContext) !Item {
	id := cx.allocate_id()
	cx.persistence.local_file_opens[id] = LocalFileOpenOperation{
		id:                  id
		source_workspace_id: self.id
		source_window_id:    window.id
		workspace_id:        self.id
		window_id:           window.id
		fs_id:               self.app_state.fs_id
		path:                path.clone()
		resolved_path:       path.clone()
		default_content:     default_content.clone()
	}
	retain_workspace_state(self, window, mut cx)
	item := resume_create_and_open_local_file(id, mut cx) or {
		sync_local_file_source(mut self, mut window, cx)
		return error(err.msg())
	}
	sync_local_file_source(mut self, mut window, cx)
	return item
}

fn sync_local_file_source(mut self Workspace, mut window Window, cx &WorkspaceContext) {
	wi := cx.workspace_index(self.id)
	window_index := cx.window_index(window.id)
	if wi >= 0 { self = cx.workspaces[wi].clone() }
	if window_index >= 0 { window = cx.windows[window_index].clone() }
}

fn local_file_target(mut view Workspace, mut window Window, mut cx WorkspaceContext) LocalFileOpenTarget {
	return LocalFileOpenTarget{ workspace_id: view.id, window_id: window.id }
}

fn request_local_file_host(mut operation LocalFileOpenOperation, kind string, target u64, values map[string]string, mut cx WorkspaceContext) {
	operation.request_id = cx.allocate_id()
	operation.awaiting_host = true
	mut payload := values.clone()
	payload['operation_id'] = operation.id.str()
	payload['request_id'] = operation.request_id.str()
	payload['stage'] = operation.stage.str()
	cx.persistence.local_file_opens[operation.id] = operation.clone()
	cx.emit(kind, target, payload)
}

fn fail_local_file_open(mut operation LocalFileOpenOperation, message string, mut cx WorkspaceContext) {
	operation.stage = .failed
	operation.awaiting_host = false
	operation.error = message.clone()
	cx.persistence.local_file_opens[operation.id] = operation.clone()
}

// Resume after an externally created local workspace, worktree, or item load
// has completed. Host filesystem results use the completion method below.
pub fn resume_create_and_open_local_file(operation_id u64, mut cx WorkspaceContext) !Item {
	mut operation := cx.persistence.local_file_opens[operation_id] or { return error('local file open operation not found') }
	if operation.stage == .failed { return error(operation.error) }
	if operation.stage == .complete {
		return operation.item or { return error('completed local file operation has no item') }
	}
	if operation.awaiting_host { return error('pending: local file open ${operation_id}') }
	if operation.stage == .checking_file {
		if metadata := cx.persistence.metadata[operation.path] {
			operation.stage = if metadata.exists && !metadata.is_dir && metadata.error_message == '' {
				LocalFileOpenStage.selecting_workspace
			} else {
				LocalFileOpenStage.creating
			}
		} else {
			request_local_file_host(mut operation, 'filesystem.is_file', operation.fs_id, {
				'path': operation.path.clone()
			}, mut cx)
			return error('pending: local file existence ${operation_id}')
		}
	}
	if operation.stage == .creating {
		// Default CreateOptions refuses to overwrite an existing file or directory.
		// A race after is_file therefore fails creation and cannot reach save.
		request_local_file_host(mut operation, 'filesystem.create_file', operation.fs_id,
			{
				'path':             operation.path.clone()
				'overwrite':        'false'
				'ignore_if_exists': 'false'
			}, mut cx)
		return error('pending: local file creation ${operation_id}')
	}
	if operation.stage == .saving {
		request_local_file_host(mut operation, 'filesystem.save', operation.fs_id,
			{
				'path':        operation.path.clone()
				'content':     operation.default_content.clone()
				'line_ending': if cx.platform_os == 'windows' { 'windows' } else { 'unix' }
			}, mut cx)
		return error('pending: local file save ${operation_id}')
	}
	if operation.stage == .selecting_workspace {
		source_index := cx.workspace_index(operation.source_workspace_id)
		source_window_index := cx.window_index(operation.source_window_id)
		if source_index < 0 || source_window_index < 0 {
			fail_local_file_open(mut operation, 'workspace closed while opening local file', mut cx)
			return error(operation.error)
		}
		mut view := cx.workspaces[source_index].clone()
		mut source_window := cx.windows[source_window_index].clone()
		previous_ids := cx.workspaces.map(it.id)
		target := view.with_local_or_wsl_workspace[LocalFileOpenTarget](local_file_target, mut source_window, mut cx) or {
			retain_workspace_state(view, source_window, mut cx)
			if err.msg().contains('pending') {
				// A new local workspace can itself be restoring. Keep its identity
				// and wait for it rather than constructing another on resumption.
				for candidate in cx.workspaces {
					if candidate.id !in previous_ids && candidate.project.local {
						operation.workspace_id = candidate.id
						if pending := cx.persistence.pending_workspace_opens[candidate.id] {
							operation.window_id = pending.window_id
						}
						operation.stage = .waiting_workspace
						break
					}
				}
				cx.persistence.local_file_opens[operation_id] = operation.clone()
				return error('pending: local workspace ${operation_id}')
			}
			fail_local_file_open(mut operation, err.msg(), mut cx)
			return error(operation.error)
		}
		retain_workspace_state(view, source_window, mut cx)
		operation.workspace_id = target.workspace_id
		operation.window_id = target.window_id
		operation.stage = .converting_path
	}
	if operation.stage == .waiting_workspace {
		if operation.workspace_id in cx.persistence.pending_workspace_opens {
			return error('pending: local workspace ${operation_id}')
		}
		operation.stage = .converting_path
	}
	wi := cx.workspace_index(operation.workspace_id)
	window_index := cx.window_index(operation.window_id)
	if wi < 0 || window_index < 0 || cx.windows[window_index].removed {
		fail_local_file_open(mut operation, 'workspace closed while opening local file', mut cx)
		return error(operation.error)
	}
	mut view := cx.workspaces[wi].clone()
	mut target_window := cx.windows[window_index].clone()
	if operation.stage == .converting_path {
		if cx.platform_os == 'windows' && view.project.via_wsl {
			if converted := cx.persistence.canonical_paths['wsl:${operation.path}'] {
				operation.resolved_path = converted.clone()
			} else {
				request_local_file_host(mut operation, 'project.windows_path_to_wsl', view.project.id, {
					'path': operation.path.clone()
				}, mut cx)
				return error('pending: WSL path conversion ${operation_id}')
			}
		}
		operation.stage = .canonicalizing
	}
	if operation.stage == .canonicalizing {
		if canonical := cx.persistence.canonical_paths[operation.resolved_path] {
			operation.resolved_path = canonical.clone()
			operation.stage = .opening
		} else {
			request_local_file_host(mut operation, 'filesystem.canonicalize', operation.fs_id, {
				'path': operation.resolved_path.clone()
			}, mut cx)
			return error('pending: local path canonicalization ${operation_id}')
		}
	}
	mut results := []PathOpenResult{}
	if operation.stage == .opening {
		previous_batches := view.item_ops.open_batches.keys()
		results = view.open_paths([operation.resolved_path.clone()], OpenOptions{ visible: .none }, none, mut target_window, mut cx)
		if results.any(it.pending) {
			for batch_id, _ in view.item_ops.open_batches {
				if batch_id !in previous_batches {
					operation.open_batch_id = batch_id
					break
				}
			}
			operation.stage = .waiting_item
		}
		retain_workspace_state(view, target_window, mut cx)
	}
	if operation.stage == .waiting_item {
		view.resume_open_batches(mut target_window, mut cx)
		retain_workspace_state(view, target_window, mut cx)
		batch_id := operation.open_batch_id or {
			fail_local_file_open(mut operation, 'local file open batch was not retained', mut cx)
			return error(operation.error)
		}
		batch := view.item_ops.open_batches[batch_id] or {
			fail_local_file_open(mut operation, 'local file open batch is no longer available', mut cx)
			return error(operation.error)
		}
		if !batch.completed || batch.results.any(it.pending) {
			cx.persistence.local_file_opens[operation_id] = operation.clone()
			return error('pending: local file item ${operation_id}')
		}
		results = batch.results.clone()
	}
	if results.len == 0 {
		fail_local_file_open(mut operation, 'path ${operation.resolved_path} is not a file', mut cx)
		return error(operation.error)
	}
	last := results.last()
	if last.error != '' {
		fail_local_file_open(mut operation, last.error, mut cx)
		return error(operation.error)
	}
	item := last.item or {
		fail_local_file_open(mut operation, 'path ${operation.resolved_path} is not a file', mut cx)
		return error(operation.error)
	}
	operation.item = item.clone()
	operation.stage = .complete
	cx.persistence.local_file_opens[operation_id] = operation.clone()
	return item
}

// Deliver only the completion for the emitted request ID. Existence errors
// behave as Fs.is_file(false); creation/save/conversion errors propagate, while
// canonicalization errors deliberately retain the uncanonicalized path.
pub fn complete_create_and_open_local_file(operation_id u64, request_id u64, result LocalFileHostResult, mut cx WorkspaceContext) !Item {
	mut operation := cx.persistence.local_file_opens[operation_id] or { return error('local file open operation not found') }
	if !operation.awaiting_host || operation.request_id != request_id {
		return error('stale local file operation completion')
	}
	operation.awaiting_host = false
	match operation.stage {
		.checking_file {
			operation.stage = if result.error == '' && result.is_file {
				LocalFileOpenStage.selecting_workspace
			} else {
				LocalFileOpenStage.creating
			}
		}
		.creating, .saving {
			if result.error != '' {
				fail_local_file_open(mut operation, result.error, mut cx)
				return error(operation.error)
			}
			if operation.stage == .creating {
				operation.stage = .saving
			} else {
				cx.persistence.metadata[operation.path] = FileMetadata{ exists: true }
				operation.stage = .selecting_workspace
			}
		}
		.converting_path {
			if result.error != '' {
				fail_local_file_open(mut operation, result.error, mut cx)
				return error(operation.error)
			}
			operation.resolved_path = result.path or {
				fail_local_file_open(mut operation, 'WSL path conversion did not return a path', mut cx)
				return error(operation.error)
			}
			operation.stage = .canonicalizing
		}
		.canonicalizing {
			if result.error == '' {
				if path := result.path { operation.resolved_path = path.clone() }
			}
			operation.stage = .opening
		}
		else { return error('local file operation is not awaiting this host result') }
	}
	cx.persistence.local_file_opens[operation_id] = operation.clone()
	return resume_create_and_open_local_file(operation_id, mut cx)
}

pub fn parse_pixel_position_env_var(value string) ?Point {
	parts := value.split(',')
	if parts.len < 2 { return none }
	x := strconv.parse_uint(parts[0], 10, 64) or { return none }
	y := strconv.parse_uint(parts[1], 10, 64) or { return none }
	return Point{ x: f32(x), y: f32(y) }
}
