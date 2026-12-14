module lspstore

import json2

pub fn (store &LspStore) did_rename_entry(worktree_id u64, old_path string, new_path string, is_dir bool, mut cx LspContext) {
	if store.mode != .local { return }
	old_uri := file_path_to_lsp_url(old_path) or { return }
	new_uri := file_path_to_lsp_url(new_path) or { return }
	for server in store.local.language_servers_for_worktree(worktree_id) {
		watcher := store.local.language_server_paths_watched_for_rename[server.id] or { continue }
		if watcher.should_send_did_rename(old_uri.clone(), is_dir) {
			cx.emit('lsp.notify', server.id, {
				'method': 'workspace/didRenameFiles'
				'params': json2.encode({
					'files': [map[string]string{
						'oldUri': old_uri.clone()
						'newUri': new_uri.clone()
					}]
				})
			})
		}
	}
}

pub fn (mut store LspStore) will_rename_entry(worktree_id u64, old_path string, new_path string, is_dir bool, mut cx LspContext) u64 {
	id := cx.allocate_id()
	mut query := RenameQuery{ id: id }
	old_uri := file_path_to_lsp_url(old_path) or {
		query.complete = true
		store.rename_queries[id] = query
		return id
	}
	new_uri := file_path_to_lsp_url(new_path) or {
		query.complete = true
		store.rename_queries[id] = query
		return id
	}
	if store.mode == .local {
		for server in store.local.language_servers_for_worktree(worktree_id) {
			watcher := store.local.language_server_paths_watched_for_rename[server.id] or { continue }
			if !watcher.should_send_will_rename(old_uri.clone(), is_dir) { continue }
			query.servers << server.id
			query.requests << cx.begin_request(server.id, 'workspace/willRenameFiles', json2.encode({
				'files': [map[string]string{
					'oldUri': old_uri.clone()
					'newUri': new_uri.clone()
				}]
			}))
		}
	}
	query.complete = query.requests.len == 0
	store.rename_queries[id] = query
	return id
}

pub fn (mut store LspStore) resume_will_rename_entry(id u64, mut cx LspContext) !Pending[ProjectTransaction] {
	mut query := store.rename_queries[id] or { return error('unknown rename query') }
	if query.complete { return Pending[ProjectTransaction]{ value: query.transaction } }
	// Server requests run concurrently, but applying edits is sequential in
	// registration order. A pending earlier edit cannot be overtaken.
	for query.index < query.requests.len {
		if query.edit_operation != 0 {
			mut failed := false
			outcome := store.local.resume_workspace_edit(query.edit_operation, mut cx) or {
				cx.log(err.msg())
				failed = true
				Pending[ProjectTransaction]{}
			}
			if !failed {
				transaction := outcome.value or {
					store.rename_queries[id] = query
					return Pending[ProjectTransaction]{}
				}
				for buffer_id, edit in transaction.transactions {
					query.transaction.transactions[buffer_id] = edit
				}
			}
			query.edit_operation = 0
			query.index++
			continue
		}
		mut request_error := ''
		response := cx.request_result(query.requests[query.index]) or {
			request_error = err.msg()
			Pending[string]{}
		}
		if request_error != '' {
			cx.log('will rename files: ${request_error}')
			query.index++
			continue
		}
		payload := response.value or {
			store.rename_queries[id] = query
			return Pending[ProjectTransaction]{}
		}
		if payload.trim_space() == 'null' || payload == '' {
			query.index++
			continue
		}
		edit := json2.decode[WorkspaceEdit](payload) or {
			cx.log(err.msg())
			query.index++
			continue
		}
		query.edit_operation = store.local.deserialize_workspace_edit(edit, false, query.servers[query.index], mut cx) or {
			cx.log(err.msg())
			query.index++
			continue
		}
	}
	query.complete = true
	result := query.transaction.clone()
	store.rename_queries[id] = query
	return Pending[ProjectTransaction]{ value: result }
}

pub fn (mut store LspStore) lsp_notify_abs_paths_changed(server_id u64, changes []PathEvent, mut cx LspContext) {
	if store.language_server_for_id(server_id) == none { return }
	mut notifications := []map[string]string{}
	for event in changes {
		kind := event.kind or { continue }
		uri := file_path_to_lsp_url(event.path) or {
			cx.log(err.msg())
			continue
		}
		typ := match kind {
			.created { 1 }
			.removed { 3 }
			.changed, .rescan { 2 }
		}
		notifications << {
			'uri':  uri
			'type': typ.str()
		}
	}
	if notifications.len > 0 {
		cx.emit('lsp.notify', server_id, {
			'method':  'workspace/didChangeWatchedFiles'
			'changes': json2.encode(notifications)
		})
	}
}

pub fn (mut store LspStore) update_local_worktree_language_servers(worktree_id u64, changes []ChangedEntry, mut cx LspContext) {
	if changes.len == 0 || store.mode != .local { return }
	worktree := cx.worktrees[worktree_id] or { return }
	cx.emit('prettier.update_settings', store.local.prettier_store_id, {
		'worktree_id': worktree_id.str()
		'changes':     json2.encode(changes)
	})
	mut ids := map[u64]bool{}
	for key, unified in store.local.language_server_ids {
		if seed := store.local.language_server_seeds[key] {
			if seed.worktree_id == worktree_id { ids[unified.id] = true }
		}
	}
	mut ordered := ids.keys()
	ordered.sort()
	for server_id in ordered {
		state := store.local.language_servers[server_id] or { continue }
		if state.kind != .running { continue }
		mut paths := store.local.language_server_watched_paths[server_id] or { continue }
		mut watched := paths.worktree_paths[worktree_id] or { continue }
		mut notifications := []map[string]string{}
		for change in changes {
			if change.change == .loaded || !watched.is_match(change.path.clone()) { continue }
			typ := match change.change {
				.loaded { 0 }
				.added { 1 }
				.removed { 3 }
				.updated, .added_or_updated { 2 }
			}
			uri := file_path_to_lsp_url(worktree.abs_path.trim_right('/\\') + '/' + change.path) or { continue }
			notifications << {
				'uri':  uri
				'type': typ.str()
			}
		}
		paths.worktree_paths[worktree_id] = watched
		store.local.language_server_watched_paths[server_id] = paths
		if notifications.len > 0 {
			cx.emit('lsp.notify', server_id, {
				'method':  'workspace/didChangeWatchedFiles'
				'changes': json2.encode(notifications)
			})
		}
	}
	for change in changes {
		if change.path.all_after_last('/') in store.local.watched_manifest_filenames {
			store.request_workspace_config_refresh()
			break
		}
	}
}
