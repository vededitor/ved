module lspstore

import os

pub fn glob_literal_prefix(glob string) string {
	mut parts := []string{}
	rooted := glob.starts_with('/')
	for component in glob.split('/') {
		if component.contains_any('*?{}') { break }
		if component.len > 0 { parts << component }
	}
	joined := parts.join('/')
	return if rooted { '/' + joined } else { joined }
}

fn strip_directory_prefix(path string, root string) ?string {
	prefix := root.trim_right('/')
	if path == prefix { return '' }
	if path.starts_with(prefix + '/') { return path[prefix.len + 1..].clone() }
	return none
}

pub fn (mut local LocalLspStore) remove_worktree(id_to_remove u64, mut cx LspContext) []u64 {
	local.restricted_worktrees_tasks.delete(id_to_remove)
	local.diagnostics.delete(id_to_remove)
	cx.emit('prettier.remove_worktree', id_to_remove, {})
	mut remove := map[u64]bool{}
	mut preserve := map[u64]bool{}
	for key, state in local.language_server_ids {
		seed := local.language_server_seeds[key] or { continue }
		if seed.worktree_id == id_to_remove {
			remove[state.id] = true
		} else {
			preserve[state.id] = true
		}
	}
	for server_id in preserve.keys() { remove.delete(server_id) }
	for key, state in local.language_server_ids.clone() {
		seed := local.language_server_seeds[key] or { continue }
		if seed.worktree_id == id_to_remove || state.id in remove {
			local.language_server_ids.delete(key.clone())
			local.language_server_seeds.delete(key)
		}
	}
	local.lsp_tree = local.lsp_tree.filter(it.worktree_id != id_to_remove)
	mut ids := remove.keys()
	ids.sort()
	for server_id in ids {
		local.language_server_watched_paths.delete(server_id)
		local.language_server_paths_watched_for_rename.delete(server_id)
		local.last_workspace_edits_by_language_server.delete(server_id)
		local.language_servers.delete(server_id)
		local.language_server_dynamic_registrations.delete(server_id)
		local.initial_server_capabilities.delete(server_id)
		local.buffer_pull_diagnostics_result_ids.delete(server_id)
		local.workspace_pull_diagnostics_result_ids.delete(server_id)
		for buffer_id, opened in local.buffers_opened_in_servers {
			mut updated := opened.clone()
			updated.delete(server_id)
			local.buffers_opened_in_servers[buffer_id] = updated
		}
		cx.servers.delete(server_id)
		cx.emit('language_server_removed', server_id, {})
	}
	return ids
}

pub fn worktree_and_path_for_file_watcher(worktrees []u64, watcher &FileSystemWatcher, cx &LspContext) ?WatcherWorktreePath {
	for id in worktrees {
		worktree := cx.worktrees[id] or { continue }
		root := path_with_slashes(worktree.abs_path.clone(), worktree.path_style)
		if base_uri := watcher.base_uri {
			base_path := uri_to_file_path(base_uri, worktree.path_style) or { continue }
			relative := strip_directory_prefix(path_with_slashes(base_path, worktree.path_style), root) or { continue }
			literal := glob_literal_prefix(watcher.pattern.clone())
			prefix := if relative.len == 0 {
				literal
			} else if literal.len == 0 {
				relative
			} else {
				relative + '/' + literal
			}
			return WatcherWorktreePath{ worktree_id: id, literal_prefix: prefix, pattern: watcher.pattern.clone() }
		} else {
			path := path_with_slashes(watcher.pattern.clone(), worktree.path_style)
			relative := strip_directory_prefix(path, root) or { continue }
			return WatcherWorktreePath{ worktree_id: id, literal_prefix: glob_literal_prefix(relative.clone()), pattern: relative }
		}
	}
	return none
}

pub fn (mut local LocalLspStore) register_watcher(worktrees []u64, watcher FileSystemWatcher, registration_id string, language_server_id u64, mut cx LspContext) {
	mut watched := local.language_server_watched_paths[language_server_id] or { LanguageServerWatchedPaths{} }
	if relative := worktree_and_path_for_file_watcher(worktrees, &watcher, &cx) {
		if cx.worktrees[relative.worktree_id].is_local {
			if glob := compile_lsp_watcher_glob(relative.pattern.clone(), false) {
				mut set := watched.worktree_paths[relative.worktree_id] or { LazyGlobSet{} }
				set.add(registration_id, glob)
				watched.worktree_paths[relative.worktree_id] = set
				cx.emit('worktree.add_path_prefix_to_scan', relative.worktree_id, {
					'path': relative.literal_prefix.clone()
				})
			} else {
				cx.log(err.msg())
			}
		}
		local.language_server_watched_paths[language_server_id] = watched
		return
	}
	mut path := ''
	mut pattern := ''
	if base_uri := watcher.base_uri {
		base := lsp_uri_to_path(base_uri) or { return }
		prefix := glob_literal_prefix(watcher.pattern.clone())
		pattern = watcher.pattern[prefix.len..].trim_left('/')
		path = os.join_path(base, prefix)
	} else {
		path = glob_literal_prefix(watcher.pattern.clone())
		pattern = watcher.pattern[path.len..].trim_left('/')
	}
	glob := compile_lsp_watcher_glob(pattern, false) or {
		cx.log(err.msg())
		return
	}
	if path.trim('/').len == 0 {
		// Unrooted globs such as **/Cargo.toml belong to every existing worktree;
		// they must not create an expensive watcher rooted at the filesystem root.
		for worktree_id in worktrees {
			mut set := watched.worktree_paths[worktree_id] or { LazyGlobSet{} }
			set.add(registration_id.clone(), glob.clone())
			watched.worktree_paths[worktree_id] = set
		}
	} else {
		mut entry := watched.abs_paths[path] or {
			AbsolutePathWatcher{ task_id: LanguageServerWatchedPaths.spawn_abs_path_watcher(path.clone(), language_server_id, mut cx) }
		}
		entry.globs.add(registration_id, glob)
		watched.abs_paths[path] = entry
	}
	local.language_server_watched_paths[language_server_id] = watched
}

pub fn (mut local LocalLspStore) on_lsp_did_change_watched_files(language_server_id u64, registration_id string, watchers []FileSystemWatcher, mut cx LspContext) {
	mut worktrees := []u64{}
	for worktree_id in cx.worktrees.keys() {
		for server in local.language_servers_for_worktree(worktree_id) {
			if server.id == language_server_id {
				worktrees << worktree_id
				break
			}
		}
	}
	for watcher in watchers {
		local.register_watcher(worktrees.clone(), watcher.clone(), registration_id.clone(), language_server_id, mut cx)
	}
	mut registrations := local.language_server_dynamic_registrations[language_server_id] or { DynamicRegistrations{} }
	registrations.did_change_watched_files[registration_id] = watchers
	local.language_server_dynamic_registrations[language_server_id] = registrations
	cx.notify()
}

pub fn (mut local LocalLspStore) on_lsp_unregister_did_change_watched_files(language_server_id u64, registration_id string, mut cx LspContext) {
	mut registrations := local.language_server_dynamic_registrations[language_server_id] or { return }
	if registration_id !in registrations.did_change_watched_files {
		cx.log('language server ${language_server_id}: failed to unregister workspace/DidChangeWatchedFiles capability ${registration_id}: not registered')
		return
	}
	registrations.did_change_watched_files.delete(registration_id)
	local.language_server_dynamic_registrations[language_server_id] = registrations
	if mut watched := local.language_server_watched_paths[language_server_id] {
		for worktree_id, existing in watched.worktree_paths.clone() {
			mut set := existing.clone()
			set.remove(registration_id.clone())
			if set.is_empty() {
				watched.worktree_paths.delete(worktree_id)
			} else {
				watched.worktree_paths[worktree_id] = set
			}
		}
		for path, existing in watched.abs_paths.clone() {
			mut entry := existing.clone()
			entry.globs.remove(registration_id.clone())
			if entry.globs.is_empty() {
				cx.cancel_request(entry.task_id)
				watched.abs_paths.delete(path)
			} else {
				watched.abs_paths[path] = entry
			}
		}
		local.language_server_watched_paths[language_server_id] = watched
	}
	cx.notify()
}

fn selector_list_has_id(selectors []LanguageServerSelector, id u64) bool {
	for selector in selectors {
		if selected := selector.id {
			if id == selected { return true }
		}
	}
	return false
}

fn selector_list_has_name(selectors []LanguageServerSelector, name string) bool {
	for selector in selectors {
		if selected := selector.name {
			if name == selected { return true }
		}
	}
	return false
}
