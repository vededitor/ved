module lspstore

import json2

pub fn (mut store LspStore) shutdown_language_server(state ?LanguageServerState, name string, mut cx LspContext) u64 {
	id := cx.allocate_id()
	mut task := ShutdownTask{ id: id, name: name }
	if current := state {
		task.state = current.clone()
		task.server_id = current.server.id
		if current.kind == .starting {
			task.waiting_startup = true
			task.deadline_ms = cx.now_ms + server_launching_before_shutdown_timeout_ms
		} else if current.server.shutdown_requested {
			task.complete = true
		} else {
			task.request_id = cx.begin_request(current.server.id, 'shutdown', '{}')
		}
	} else {
		task.complete = true
	}
	store.shutdown_tasks[id] = task
	return id
}

pub fn (mut store LspStore) resume_shutdown_language_server(id u64, mut cx LspContext) bool {
	mut task := store.shutdown_tasks[id] or { return true }
	if task.complete {
		if !task.reported {
			cx.emit('binary.status', task.server_id, {
				'name':   task.name.clone()
				'status': 'stopped'
			})
			cx.emit('LanguageServerRemoved', task.server_id, {})
			cx.notify()
			task.reported = true
			store.shutdown_tasks[id] = task
		}
		return true
	}
	if task.waiting_startup {
		state := task.state or { return true }
		if cx.now_ms >= task.deadline_ms {
			cx.emit('log.info', task.server_id, {
				'message': 'timeout waiting for language server ${task.name} to finish launching before stopping'
			})
			task.complete = true
		} else {
			mut startup_error := ''
			server := (store.local.resume_start_language_server(state.startup, mut cx) or {
				startup_error = err.msg()
				Pending[LanguageServer]{}
			}).value
			if startup_error != '' { task.complete = true }
			if started := server {
				task.waiting_startup = false
				task.server_id = started.id
				task.request_id = cx.begin_request(started.id, 'shutdown', '{}')
			}
		}
	}
	if !task.waiting_startup && !task.complete && task.request_id != 0 {
		mut finished_error := false
		result := (cx.request_result(task.request_id) or {
			finished_error = true
			Pending[string]{}
		}).value
		if finished_error || result != none {
			task.complete = true
			cx.emit('lsp.exit', task.server_id, {})
		}
	}
	if task.complete {
		task.reported = true
		cx.emit('binary.status', task.server_id, {
			'name':   task.name.clone()
			'status': 'stopped'
		})
		cx.emit('LanguageServerRemoved', task.server_id, {})
		cx.notify()
	}
	store.shutdown_tasks[id] = task.clone()
	return task.complete
}

pub fn (mut store LspStore) stop_local_language_server(server_id u64, mut cx LspContext) u64 {
	if store.mode != .local { return 0 }
	for key, state in store.local.language_server_ids.clone() {
		if state.id == server_id {
			store.local.language_server_ids.delete(key.clone())
			store.local.language_server_seeds.delete(key)
		}
	}
	for buffer_id, original in cx.buffers.clone() {
		mut buffer := original.clone()
		buffer.diagnostics[server_id] = []DiagnosticEntry{}
		buffer.completion_triggers[server_id] = []string{}
		cx.buffers[buffer_id] = buffer
	}
	mut cleared_paths := []ProjectPath{}
	for worktree_id, original in store.diagnostic_summaries.clone() {
		mut by_path := map[string]map[u64]DiagnosticSummary{}
		for path, original_summaries in original {
			mut summaries := original_summaries.clone()
			if server_id !in summaries {
				by_path[path.clone()] = summaries
				continue
			}
			summaries.delete(server_id)
			if store.downstream_client_connected {
				cx.emit('proto.UpdateDiagnosticSummary', store.downstream_project_id, {
					'worktree_id': worktree_id.str()
					'summary':     json2.encode(ProtoDiagnosticSummary{ path: path.clone(), language_server_id: server_id })
				})
			}
			cleared_paths << ProjectPath{ worktree_id: worktree_id, path: path.clone() }
			if summaries.len > 0 { by_path[path] = summaries }
		}
		store.diagnostic_summaries[worktree_id] = by_path
	}
	if cleared_paths.len > 0 {
		cx.emit('DiagnosticsUpdated', server_id, {
			'paths': json2.encode(cleared_paths)
		})
	}
	for worktree_id, original in store.local.diagnostics.clone() {
		mut by_path := map[string][]ServerDiagnostics{}
		for path, original_entries in original {
			mut entries := original_entries.clone()
			for i := entries.len - 1; i >= 0; i-- {
				if entries[i].server_id == server_id { entries.delete(i) }
			}
			if entries.len > 0 { by_path[path] = entries }
		}
		store.local.diagnostics[worktree_id] = by_path
	}
	store.local.language_server_watched_paths.delete(server_id)
	store.local.language_server_paths_watched_for_rename.delete(server_id)
	store.local.language_server_dynamic_registrations.delete(server_id)
	store.local.initial_server_capabilities.delete(server_id)
	if dropping := store.local.language_servers[server_id] {
		store.drop_workspace_refresh_tasks(&dropping, mut cx)
	}
	state := if value := store.local.language_servers[server_id] {
		?LanguageServerState(value.clone())
	} else {
		?LanguageServerState(none)
	}
	store.cleanup_lsp_data(server_id)
	mut name := ?string(none)
	if status := store.language_server_statuses[server_id] { name = status.name.clone() }
	store.language_server_statuses.delete(server_id)
	if name == none {
		if current := store.local.language_servers[server_id] {
			if current.kind == .running { name = current.adapter.name.clone() }
		}
	}
	store.local.language_servers.delete(server_id)
	if server_name := name {
		cx.emit('binary.status', server_id, {
			'name':   server_name.clone()
			'status': 'stopping'
		})
		cx.notify()
		id := store.shutdown_language_server(state, server_name, mut cx)
		mut task := store.shutdown_tasks[id]
		task.server_id = server_id
		store.shutdown_tasks[id] = task
		return id
	}
	if state != none { cx.emit('LanguageServerRemoved', server_id, {}) }
	return 0
}

pub fn (mut store LspStore) stop_all_language_servers(mut cx LspContext) {
	if store.mode == .local {
		store.local.auto_start_language_servers = false
		store.local.language_server_start_overrides.clear()
	}
	store.shutdown_all_language_servers(mut cx)
}

pub fn (mut store LspStore) shutdown_all_language_servers(mut cx LspContext) []u64 {
	if upstream := store.upstream_client() {
		return [cx.begin_request(0, 'proto.StopLanguageServers', json2.encode({
			'project_id':   upstream.project_id.str()
			'all':          'true'
			'buffer_ids':   '[]'
			'also_servers': '[]'
		}))]
	}
	if store.mode != .local { return []u64{} }
	store.local.language_server_restart_tasks.clear()
	store.restart_tasks.clear()
	mut ids := map[u64]bool{}
	for _, state in store.local.language_server_ids { ids[state.id] = true }
	for i := store.local.lsp_tree.len - 1; i >= 0; i-- {
		if id := store.local.lsp_tree[i].server_id {
			if id in ids { store.local.lsp_tree.delete(i) }
		}
	}
	mut tasks := []u64{}
	for id, _ in ids {
		task := store.stop_local_language_server(id, mut cx)
		if task != 0 { tasks << task }
	}
	return tasks
}

pub fn (mut store LspStore) restart_all_language_servers(mut cx LspContext) {
	if store.mode == .local {
		store.local.auto_start_language_servers = true
		store.local.language_server_start_overrides.clear()
	}
	store.restart_language_servers_for_buffers(cx.buffers.keys(), []LanguageServerSelector{}, mut cx)
}

pub fn (mut store LspStore) restart_language_servers_for_buffers(buffers []u64, selectors []LanguageServerSelector, mut cx LspContext) {
	if upstream := store.upstream_client() {
		cx.begin_request(0, 'proto.RestartLanguageServers', json2.encode({
			'project_id':   upstream.project_id.str()
			'buffer_ids':   json2.encode(buffers)
			'only_servers': json2.encode(selectors)
			'all':          'false'
		}))
	} else {
		store.restart_local_language_servers_for_buffers(buffers, selectors, .explicit, mut cx)
	}
}

pub fn (mut store LspStore) stop_language_servers_for_buffers(buffers []u64, selectors []LanguageServerSelector, mut cx LspContext) []u64 {
	if upstream := store.upstream_client() {
		return [cx.begin_request(0, 'proto.StopLanguageServers', json2.encode({
			'project_id':   upstream.project_id.str()
			'buffer_ids':   json2.encode(buffers)
			'also_servers': json2.encode(selectors)
			'all':          'false'
		}))]
	}
	names, tasks := store.stop_local_language_servers_for_buffers(buffers, selectors, mut cx)
	if store.mode == .local {
		for name in names { store.local.language_server_start_overrides[name] = false }
	}
	return tasks
}

pub fn (mut store LspStore) restart_local_language_servers_for_buffers(buffers []u64, selectors []LanguageServerSelector, mode LanguageServerStartMode, mut cx LspContext) u64 {
	if store.mode != .local { return 0 }
	for id, task in store.restart_tasks.clone() {
		if task.complete { store.restart_tasks.delete(id) }
	}
	_, stops := store.stop_local_language_servers_for_buffers(if selectors.len == 0 {
		buffers.clone()
	} else {
		[]u64{}
	}, selectors.clone(), mut cx)
	id := cx.allocate_id()
	store.restart_tasks[id] = RestartTask{ id: id, shutdown_ids: stops, buffer_ids: buffers, selectors: selectors, start_mode: mode }
	store.local.language_server_restart_tasks << id
	return id
}

pub fn (mut store LspStore) resume_restart_language_servers(id u64, mut cx LspContext) bool {
	mut task := store.restart_tasks[id] or { return true }
	if task.complete { return true }
	for stop in task.shutdown_ids {
		if !store.resume_shutdown_language_server(stop, mut cx) { return false }
	}
	if store.mode == .local {
		for buffer_id in task.buffer_ids {
			if buffer_id in store.local.registered_buffers {
				store.local.register_buffer_with_language_servers(buffer_id, task.selectors.clone(), task.start_mode, mut cx)
			}
		}
	}
	task.complete = true
	store.restart_tasks[id] = task
	return true
}

pub fn (mut store LspStore) stop_local_language_servers_for_buffers(buffers []u64, selectors []LanguageServerSelector, mut cx LspContext) ([]string, []u64) {
	if store.mode != .local { return []string{}, []u64{} }
	mut ids := map[u64]bool{}
	mut requested_names := map[string]bool{}
	for selector in selectors {
		if id := selector.id { ids[id] = true }
		if name := selector.name { requested_names[name] = true }
	}
	for buffer in buffers {
		for id in store.local.language_server_ids_for_buffer(buffer, cx) { ids[id] = true }
	}
	for key, entry in store.local.language_server_ids {
		if seed := store.local.language_server_seeds[key] {
			if seed.name in requested_names { ids[entry.id] = true }
		}
	}
	mut names := map[string]bool{}
	for key, entry in store.local.language_server_ids {
		if entry.id in ids {
			if seed := store.local.language_server_seeds[key] { names[seed.name.clone()] = true }
		}
	}
	for i := store.local.lsp_tree.len - 1; i >= 0; i-- {
		if id := store.local.lsp_tree[i].server_id {
			if id in ids { store.local.lsp_tree.delete(i) }
		}
	}
	mut ordered := ids.keys()
	ordered.sort()
	mut tasks := []u64{}
	for id in ordered {
		task := store.stop_local_language_server(id, mut cx)
		if task != 0 { tasks << task }
	}
	return names.keys(), tasks
}

pub fn (store &LspStore) language_server_for_id(id u64) ?LanguageServer {
	if store.mode != .local { return none }
	return store.local.language_server_for_id(id)
}

pub fn (store &LspStore) language_server_adapter_for_id(id u64) ?CachedLspAdapter {
	if store.mode == .local {
		if state := store.local.language_servers[id] {
			if state.kind == .running { return state.adapter.clone() }
		}
	}
	status := store.language_server_statuses[id] or { return none }
	return store.local.adapters[status.name] or { return none }
}

pub fn (mut store LspStore) register_supplementary_language_server(id u64, name string, server LanguageServer, mut cx LspContext) {
	if store.mode != .local { return }
	store.local.initial_server_capabilities[id] = server.capabilities.clone()
	store.local.supplementary_language_servers[id] = server
	cx.emit('SupplementaryLanguageServerAdded', id, {
		'name': name
	})
}

pub fn (mut store LspStore) unregister_supplementary_language_server(id u64, mut cx LspContext) {
	if store.mode != .local { return }
	store.local.supplementary_language_servers.delete(id)
	store.local.initial_server_capabilities.delete(id)
	cx.emit('SupplementaryLanguageServerRemoved', id, {})
}

pub fn (mut store LspStore) insert_newly_running_language_server(adapter CachedLspAdapter, server LanguageServer, server_id u64, key LanguageServerSeed, language_name string, workspace_folders map[string]bool, mut cx LspContext) {
	if store.mode != .local { return }
	if expected := store.local.language_server_ids[key.key()] {
		if expected.id != server_id { return }
	}
	mut running := server.clone()
	running.workspace_folders = workspace_folders
	store.local.initial_server_capabilities[server_id] = running.capabilities.clone()
	mut refreshers := map[string]WorkspaceRefreshTask{}
	if provider := running.capabilities.diagnostic_provider {
		if refresher := lsp_workspace_diagnostics_refresh(none, provider, running.clone(), mut cx) {
			refreshers['0'] = refresher
		}
	}
	store.local.language_servers[server_id] = LanguageServerState{ kind: .running, server: running.clone(), adapter: adapter.clone(), workspace_diagnostics_refresh_tasks: refreshers }
	cx.servers[server_id] = running.clone()
	store.local.update_binary_status(adapter.name.clone(), BinaryStatus{}, mut cx)
	if running.capabilities.did_rename_files != none || running.capabilities.will_rename_files != none {
		watcher := RenamePathsWatchedForServer{}.with_did_rename_patterns(running.clone().capabilities.did_rename_files).with_will_rename_patterns(running.clone().capabilities.will_rename_files)
		store.local.language_server_paths_watched_for_rename[server_id] = watcher
	}
	store.language_server_statuses[server_id] = LanguageServerStatus{ name: running.name.clone(), language_name: language_name, server_version: running.version, server_readable_version: running.readable_version, worktree: key.worktree_id, binary: running.binary, configuration: running.configuration, workspace_folders: running.workspace_folders, process_id: running.process_id }
	cx.emit('LanguageServerAdded', server_id, {
		'name':        running.name.clone()
		'worktree_id': key.worktree_id.str()
	})
	if store.downstream_client_connected {
		cx.emit('proto.StartLanguageServer', store.downstream_project_id, {
			'server_id':    server_id.str()
			'name':         running.name.clone()
			'worktree_id':  key.worktree_id.str()
			'capabilities': store.serialize_synced_server_capabilities(&running)
		})
	}
	store.lsp_server_capabilities[server_id] = running.capabilities.clone()
	mut worktrees := map[u64]bool{}
	worktrees[key.worktree_id] = true
	for node in store.local.lsp_tree {
		if id := node.server_id {
			if id == server_id { worktrees[node.worktree_id] = true }
		}
	}
	for buffer_id, original in cx.buffers.clone() {
		mut buffer := original.clone()
		file := buffer.file or { continue }
		language := cx.languages[buffer.language_name] or { continue }
		if file.worktree_id !in worktrees || key.name !in language.server_names || !file.is_local {
			continue
		}
		if store.local.language_server_line_length_limit_exceeded(&buffer) != none { continue }
		if buffer_id in store.local.registered_buffers {
			uri := file_path_to_lsp_url(file.abs_path) or {
				cx.log(err.msg())
				continue
			}
			mut snapshots := store.local.buffer_snapshots[buffer_id].clone()
			if server_id in snapshots {
				cx.log('There should not be an existing snapshot for a newly inserted buffer')
				continue
			}
			snapshots[server_id] = [LspBufferSnapshot{ version: 0, snapshot: buffer.snapshot() }]
			store.local.buffer_snapshots[buffer_id] = snapshots
			cx.emit('lsp.didOpen', server_id, {
				'uri':        uri
				'languageId': adapter.language_id(buffer.language_name.clone())
				'version':    '0'
				'text':       buffer.text.replace('\n', buffer.line_ending)
			})
			mut opened := store.local.buffers_opened_in_servers[buffer_id].clone()
			opened[server_id] = true
			store.local.buffers_opened_in_servers[buffer_id] = opened
			cx.emit('LanguageServerUpdate.RegisteredForBuffer', server_id, {
				'buffer_id':       buffer_id.str()
				'buffer_abs_path': file.abs_path.clone()
				'name':            adapter.name.clone()
			})
		}
		buffer.completion_triggers[server_id] = if provider := running.capabilities.completion_provider {
			provider.trigger_characters.clone()
		} else {
			[]string{}
		}
		cx.buffers[buffer_id] = buffer
	}
	cx.notify()
}
