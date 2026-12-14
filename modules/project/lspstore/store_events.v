module lspstore

import json2

// Drive the translated asynchronous continuations once after the host updates
// its clock or completes requests. No polling step treats missing input as done.
pub fn (mut store LspStore) poll(mut cx LspContext) {
	store.poll_transport_requests(mut cx)
	store.poll_disk_diagnostics(mut cx)
	store.poll_workspace_diagnostics(mut cx)
	store.maintain_workspace_config(mut cx)
	store.background_diagnostics_worker(mut cx)
	for id in store.shutdown_tasks.keys() { store.resume_shutdown_language_server(id, mut cx) }
	for id in store.restart_tasks.keys() { store.resume_restart_language_servers(id, mut cx) }
	for id in store.local_queries.keys() {
		store.resume_local_query(id, mut cx) or { cx.log(err.msg()) }
	}
	for buffer_id, request_id in store.buffer_reload_tasks.clone() {
		mut failed := false
		result := store.finish_pull_diagnostics_for_buffer(request_id, mut cx) or {
			cx.log(err.msg())
			failed = true
			Pending[bool]{}
		}
		if failed || result.value != none { store.buffer_reload_tasks.delete(buffer_id) }
	}
}

pub struct DocumentContentChange implements IClone {
pub mut:
	range ?LspRange
	text  string
}

pub fn (mut store LspStore) on_buffer_edited(buffer_id u64, mut cx LspContext) {
	if store.mode != .local { return }
	buffer := cx.buffers[buffer_id] or { return }
	file := buffer.file or { return }
	if !file.is_local { return }
	uri := file_path_to_lsp_url(file.abs_path) or {
		cx.log(err.msg())
		return
	}
	for item in store.local.language_servers_for_buffer(buffer_id, cx) {
		sync_kind := text_document_sync_kind_for_buffer(&store.local, &buffer, &item.adapter, &item.server, cx) or { continue }
		if sync_kind != 1 && sync_kind != 2 { continue }
		mut by_server := store.local.buffer_snapshots[buffer_id].clone()
		mut snapshots := by_server[item.server.id].clone()
		if snapshots.len == 0 { return }
		previous := snapshots.last()
		mut changes := []DocumentContentChange{}
		// A changed line ending does not appear in normalized-rope diffs.
		// Resend the whole document so the server never keeps stale CRLF/LF.
		if sync_kind == 1 || buffer.line_ending != previous.snapshot.line_ending {
			changes << DocumentContentChange{ text: buffer.text.replace('\n', buffer.line_ending) }
		} else {
			for edit in buffer.edits {
				if edit.version <= previous.snapshot.version { continue }
				start := edit.new_range.start
				mut end := start
				if edit.old_range.end.row == edit.old_range.start.row {
					end.column += edit.old_range.end.column - edit.old_range.start.column
				} else {
					end.row += edit.old_range.end.row - edit.old_range.start.row
					end.column = edit.old_range.end.column
				}
				changes << DocumentContentChange{ range: LspRange{ start: start, end: end }, text: edit.text.replace('\n', buffer.line_ending) }
			}
		}
		version := previous.version + 1
		snapshots << LspBufferSnapshot{ version: version, snapshot: buffer.snapshot() }
		by_server[item.server.id] = snapshots
		store.local.buffer_snapshots[buffer_id] = by_server
		cx.emit('lsp.notify', item.server.id, {
			'method':         'textDocument/didChange'
			'uri':            uri.clone()
			'version':        version.str()
			'contentChanges': json2.encode(changes)
		})
		store.pull_workspace_diagnostics(item.server.id)
	}
}

pub fn (mut store LspStore) on_buffer_saved(buffer_id u64, mut cx LspContext) {
	if store.mode != .local { return }
	buffer := cx.buffers[buffer_id] or { return }
	file := buffer.file or { return }
	if !file.is_local { return }
	uri := file_path_to_lsp_url(file.abs_path) or {
		cx.log(err.msg())
		return
	}
	// didSave selectors can include documents never opened by the server.
	for server in store.local.language_servers_for_worktree(file.worktree_id) {
		state := store.local.language_servers[server.id] or { continue }
		if state.kind != .running { continue }
		include_text := did_save_include_text_for_buffer(&store.local, &buffer, &state.adapter, &server, cx) or { continue }
		mut values := {
			'method': 'textDocument/didSave'
			'uri':    uri.clone()
		}
		if include_text { values['text'] = buffer.text.clone() }
		cx.emit('lsp.notify', server.id, values)
	}
	for server_id in store.local.language_server_ids_for_buffer(buffer_id, cx) {
		store.simulate_disk_based_diagnostics_events_if_needed(server_id, mut cx)
	}
}

pub fn (mut store LspStore) refresh_workspace_configurations(mut cx LspContext) {
	if store.mode != .local { return }
	for key, unified in store.local.language_server_ids.clone() {
		seed := store.local.language_server_seeds[key] or { continue }
		if seed.worktree_id !in cx.worktrees { continue }
		state := store.local.language_servers[unified.id] or { continue }
		if state.kind != .running { continue }
		delegate := LocalLspAdapterDelegate.new(&store.local, seed.worktree_id, mut cx) or { continue }
		id := store.local.workspace_configuration_for_adapter(state.adapter, delegate, seed.toolchain, none, mut cx)
		store.workspace_config_requests << id
		store.workspace_config_servers[id] = unified.id
	}
}

pub fn (mut store LspStore) maintain_workspace_config(mut cx LspContext) {
	mut pending := []u64{}
	for id in store.workspace_config_requests {
		mut failure := false
		result := store.local.resume_adapter_configuration(id, mut cx) or {
			cx.log(err.msg())
			failure = true
			Pending[string]{}
		}
		if failure {
			store.workspace_config_servers.delete(id)
			continue
		}
		if configuration := result.value {
			server_id := store.workspace_config_servers[id]
			// Keep the captured server identity until the asynchronous adapter
			// finishes, matching the source's documented extension-removal race.
			cx.emit('lsp.notify', server_id, {
				'method':   'workspace/didChangeConfiguration'
				'settings': configuration
			})
			store.workspace_config_servers.delete(id)
		} else {
			pending << id
		}
	}
	store.workspace_config_requests = pending
	if store.workspace_config_requests.len > 0 || !store.workspace_config_refresh_pending { return }
	store.workspace_config_refresh_pending = false
	store.refresh_server_tree(mut cx)
	store.refresh_workspace_configurations(mut cx)
}

pub fn (mut store LspStore) on_settings_changed(mut cx LspContext) {
	store.request_workspace_config_refresh()
	store.semantic_token_rules = store.settings.semantic_token_rules.clone()
	// Clear language-specific stylizers even if the global mode did not change.
	store.semantic_stylizers.clear()
	if store.semantic_tokens_mode != store.settings.semantic_tokens_mode {
		store.semantic_tokens_mode = store.settings.semantic_tokens_mode.clone()
		store.restart_local_language_servers_for_buffers(cx.buffers.keys(), []LanguageServerSelector{}, .automatic, mut cx)
	}
	cx.notify()
}

pub fn (mut store LspStore) refresh_server_tree(mut cx LspContext) {
	if store.mode != .local { return }
	old_nodes := store.local.lsp_tree.clone()
	mut desired := store.rebase_nodes or { old_nodes.clone() }
	mut buffers := []u64{}
	for id, buffer in cx.buffers {
		if id in store.local.registered_buffers && buffer.file != none && buffer.language_name != '' && cx.worktrees[buffer.worktree_id].visible {
			buffers << id
		}
	}
	for id, buffer in cx.buffers {
		if id in store.local.registered_buffers && buffer.file != none && buffer.language_name != '' && id !in buffers {
			buffers << id
		}
	}
	mut used_nodes := map[int]bool{}
	for buffer_id in buffers {
		buffer := cx.buffers[buffer_id] or { continue }
		file := buffer.file or { continue }
		if file.worktree_id !in cx.worktrees { continue }
		if !cx.worktrees[file.worktree_id].visible {
			mut already_reused := false
			for node in desired {
				if node.worktree_id == file.worktree_id && buffer.language_name in node.languages && node.server_id != none {
					already_reused = true
					break
				}
			}
			if !already_reused {
				for index in store.local.reuse_existing_language_server(file.worktree_id, buffer.language_name.clone(), cx) {
					if index >= 0 && index < store.local.lsp_tree.len {
						desired << store.local.lsp_tree[index].clone()
					}
				}
			}
		}
		for i in 0 .. desired.len {
			mut node := desired[i].clone()
			if node.worktree_id != file.worktree_id || buffer.language_name !in node.languages {
				continue
			}
			if node.path != '' && file.path != node.path && !file.path.starts_with(node.path.trim_right('/') + '/') {
				continue
			}
			used_nodes[i] = true
			if node.server_id == none {
				delegate := LocalLspAdapterDelegate.new(&store.local, file.worktree_id, mut cx) or { continue }
				key := LanguageServerSeed{ worktree_id: file.worktree_id, name: node.server_name.clone(), settings: LanguageServerSeedSettings{ binary: node.disposition.settings.binary, initialization_options: node.disposition.settings.initialization_options }, toolchain: node.disposition.toolchain }
				if store.local.can_start_language_server(key.name.clone()) {
					store.local.language_server_ids.delete(key.key())
				}
				node.server_id = store.local.get_or_insert_language_server(file.worktree_id, delegate, node.disposition, buffer.language_name.clone(), .automatic, mut cx)
				if id := node.server_id {
					if mut state := store.local.language_servers[id] {
						if worktree := cx.worktrees[file.worktree_id] {
							if folder := workspace_folder_uri(&worktree, node.path.clone()) {
								state.add_workspace_folder(folder, mut cx)
								store.local.language_servers[id] = state
							}
						}
					}
				}
				desired[i] = node.clone()
			}
			if id := node.server_id {
				cx.emit('LanguageServerUpdate.RegisteredForBuffer', id, {
					'name':            node.server_name.clone()
					'buffer_abs_path': file.abs_path.clone()
					'buffer_id':       buffer_id.str()
				})
			}
		}
	}
	mut next_nodes := []LanguageServerTreeNode{}
	mut still_used := map[u64]bool{}
	for i, node in desired {
		if i in used_nodes {
			if id := node.server_id { still_used[id] = true }
			next_nodes << node
		}
	}
	store.local.lsp_tree = next_nodes
	mut stop := map[u64]bool{}
	for node in old_nodes {
		if id := node.server_id {
			if id !in still_used { stop[id] = true }
		}
	}
	for id, _ in stop { store.stop_local_language_server(id, mut cx) }
}

pub fn (mut store LspStore) remove_worktree(worktree_id u64, mut cx LspContext) {
	store.diagnostic_summaries.delete(worktree_id)
	if store.mode != .local { return }
	previous := store.local.language_servers.clone()
	for id in store.local.remove_worktree(worktree_id, mut cx) {
		if dropping := previous[id] { store.drop_workspace_refresh_tasks(&dropping, mut cx) }
		store.language_server_statuses.delete(id)
		store.cleanup_lsp_data(id)
	}
}

pub fn (mut store LspStore) invalidate_diagnostic_summaries_for_removed_entries(worktree_id u64, changes []ChangedEntry, mut cx LspContext) {
	if store.mode == .local {
		mut diagnostics := store.local.diagnostics[worktree_id].clone()
		for change in changes { if change.change == .removed { diagnostics.delete(change.path) } }
		store.local.diagnostics[worktree_id] = diagnostics
	}
	mut summaries := (store.diagnostic_summaries[worktree_id] or { return }).clone()
	mut paths := []ProjectPath{}
	mut servers := map[u64]bool{}
	for change in changes {
		if change.change != .removed { continue }
		if by_server := summaries[change.path] {
			for id, _ in by_server {
				servers[id] = true
				if store.downstream_client_connected {
					cx.emit('proto.UpdateDiagnosticSummary', store.downstream_project_id, {
						'worktree_id': worktree_id.str()
						'summary':     json2.encode(ProtoDiagnosticSummary{ path: change.path.clone(), language_server_id: id })
					})
				}
			}
			summaries.delete(change.path)
			paths << ProjectPath{ worktree_id: worktree_id, path: change.path.clone() }
		}
	}
	store.diagnostic_summaries[worktree_id] = summaries
	if paths.len > 0 {
		for id, _ in servers {
			cx.emit('DiagnosticsUpdated', id, {
				'paths': json2.encode(paths)
			})
		}
	}
}

pub fn (store &LspStore) send_diagnostic_summaries(worktree_id u64, mut cx LspContext) {
	if !store.downstream_client_connected { return }
	mut summaries := []ProtoDiagnosticSummary{}
	for path, by_server in store.diagnostic_summaries[worktree_id] {
		for id, summary in by_server { summaries << summary.to_proto(id, path.clone()) }
	}
	if summaries.len > 0 {
		cx.emit('proto.UpdateDiagnosticSummary', store.downstream_project_id, {
			'worktree_id': worktree_id.str()
			'summaries':   json2.encode(summaries)
		})
	}
}

pub fn (mut store LspStore) shared(project_id u64, mut cx LspContext) {
	store.downstream_client_connected = true
	store.downstream_project_id = project_id
	for id, status in store.language_server_statuses {
		if server := store.language_server_for_id(id) {
			cx.emit('proto.StartLanguageServer', project_id, {
				'server':       json2.encode(ProtoLanguageServer{ id: id, name: status.name.clone(), worktree_id: status.worktree, language_name: status.language_name })
				'capabilities': store.serialize_synced_server_capabilities(&server)
			})
		}
	}
}

pub fn (mut store LspStore) disconnected_from_host() { store.downstream_client_connected = false }

pub fn (mut store LspStore) disconnected_from_ssh_remote() {
	if store.mode == .remote { store.remote.upstream_client = false }
}

pub fn (mut store LspStore) set_language_server_statuses_from_proto(servers []ProtoLanguageServer, capabilities []string, mut cx LspContext) {
	store.language_server_statuses.clear()
	for i, server in servers {
		if i >= capabilities.len { break }
		store.insert_synced_server_capabilities(server.id, capabilities[i])
		cx.emit('logs.add_remote_language_server', server.id, {
			'name':     server.name.clone()
			'worktree': json2.encode(server.worktree_id)
		})
		if language := server.language_name {
			store.try_register_remote_adapter_locally(server.name.clone(), language, mut cx)
		}
		store.language_server_statuses[server.id] = LanguageServerStatus{ name: server.name, language_name: server.language_name, worktree: server.worktree_id }
	}
}

pub fn (mut store LspStore) try_register_remote_adapter_locally(server_name string, language_name string, mut cx LspContext) {
	mut language := cx.languages[language_name] or { return }
	if server_name in language.server_names { return }
	if server_name in store.local.adapters {
		language.server_names << server_name
		cx.languages[language_name] = language
	} else {
		cx.log('LSP adapter ${server_name} for language ${language_name} not available locally')
	}
}
