// SPDX-License-Identifier: GPL-3.0-or-later
module gitstore

import json2

pub fn (mut store GitStore) on_worktree_store_event(event WorktreeStoreEvent, mut cx GitContext) {
	if !store.is_local() { return }
	match event.kind {
		.updated_entries {
			if worktree := cx.worktree(event.worktree_id) {
				paths := store.process_updated_entries(worktree, event.entries.clone())
				for id, entries in paths {
					mut repository := store.repository(id) or { continue }
					repository.paths_changed(entries.clone(), store.downstream_client() != none, mut cx)
					store.repositories[id] = repository.clone()
				}
			}
		}
		.updated_repositories {
			if worktree := cx.worktree(event.worktree_id) {
				store.update_repositories_from_worktree(event.worktree_id, event.repositories.clone(), mut cx)
				store.local_worktree_git_repos_changed(worktree, event.repositories.clone(), mut cx)
			}
		}
		.removed {
			store.parked_repositories = store.parked_repositories.filter(it.worktree_id != event.worktree_id)
			mut removed := []u64{}
			for id in store.worktree_ids.keys() {
				ids := (store.worktree_ids[id] or { []u64{} }).filter(it != event.worktree_id)
				if ids.len == 0 { removed << id }
				store.worktree_ids[id] = ids
			}
			active_removed := if active := (&store).active_repo_id {
				active in removed
			} else {
				false
			}
			for id in removed {
				store.display_diffs.delete(id)
				store.repositories.delete(id)
				store.worktree_ids.delete(id)
				store.enqueue_downstream(DownstreamUpdate{ kind: .remove, repository_id: id }, mut cx)
			}
			if active_removed { store.select_fallback_active_repository(mut cx) }
			for id in removed {
				store.emit_store_event(GitStoreEvent{ kind: .repository_removed, repository_id: id }, mut cx)
			}
		}
		.other {}
	}
}

pub fn (mut store GitStore) on_repository_event(repository_id u64, event RepositoryEvent, mut cx GitContext) {
	repository := store.repository(repository_id) or { return }
	snapshot := repository.snapshot_data.clone()
	for buffer_id in store.diffs.keys() {
		mapping := store.repository_and_path_for_buffer_id(buffer_id, cx) or { continue }
		if mapping.repository_id != repository_id { continue }
		mut state := (store.diffs[buffer_id] or { continue }).clone()
		if conflict_id := (&state).conflict_set {
			if original := (&cx).diff.conflicts[conflict_id] {
				if !original.alive { continue }
				mut conflict := original.clone()
				has_conflict := snapshot.has_conflict(mapping.repo_path)
				if conflict.has_conflict != has_conflict {
					conflict.has_conflict = has_conflict
					cx.diff.conflicts[conflict_id] = conflict
					if buffer := cx.buffer(buffer_id) {
						state.reparse_conflict_markers(buffer, mut cx)
					}
				}
			}
		}
		store.diffs[buffer_id] = state.clone()
	}
	if event.kind == .branch_list_changed {
		store.refresh_diff_base_for_repo(repository_id, mut cx)
	}
	store.emit_store_event(GitStoreEvent{ kind: .repository_updated, repository_id: repository_id, repository_event: event.clone(), is_active: store.active_repo_id == ?u64(repository_id) }, mut cx)
}

pub fn (mut store GitStore) on_trusted_worktrees_event(event TrustedWorktreesEvent, mut cx GitContext) {
	if !store.is_local() { return }
	for id, ids in store.worktree_ids {
		if !ids.any(it in event.worktree_ids) { continue }
		repository := store.repository(id) or { continue }
		key := '${store.id}:${id}:${repository.worker_generation}'
		operation_id := cx.allocate_id()
		store.core_operations[operation_id] = CoreOperation{ id: operation_id, kind: 'set_trusted', repository_id: id, state_key: key, flag: event.trusted, detached: true }
		if repository.state.ready { cx.repository_states[key] = repository.state.clone() }
	}
	store.advance_core_operations(mut cx)
}

pub fn (mut store GitStore) on_buffer_store_event(event BufferStoreEvent, mut cx GitContext) {
	match event.kind {
		.added {
			store.activate_parked_repositories_for_buffer(event.buffer_id, mut cx)
			cx.emit(HostEffect{ kind: 'subscribe.buffer_language', buffer_id: event.buffer_id, project_id: store.id })
		}
		.language_changed {
			if original := (&store).diffs[event.buffer_id] {
				if buffer := cx.buffer(event.buffer_id) {
					mut state := original.clone()
					state.buffer_language_changed(buffer, mut cx)
					store.diffs[event.buffer_id] = state.clone()
				}
			}
		}
		.shared_closed {
			if shared := (&store).shared_diffs[event.peer_id] {
				mut next := shared.clone()
				next.delete(event.buffer_id)
				store.shared_diffs[event.peer_id] = next
			}
		}
		.dropped {
			store.diffs.delete(event.buffer_id)
			for index_id, buffer_id in store.buffer_ids_by_index_text_buffer_id {
				if buffer_id == event.buffer_id {
					store.buffer_ids_by_index_text_buffer_id.delete(index_id)
				}
			}
			for peer_id, shared in store.shared_diffs {
				mut next := shared.clone()
				next.delete(event.buffer_id)
				store.shared_diffs[peer_id] = next
			}
		}
		.changed_file_path {
			store.activate_parked_repositories_for_buffer(event.buffer_id, mut cx)
			if event.buffer_id in store.diffs {
				if mapping := store.repository_and_path_for_buffer_id(event.buffer_id, cx) {
					store.start_buffer_repath(event.buffer_id, mapping, mut cx)
				}
			}
		}
	}
}

pub fn (mut store GitStore) local_worktree_git_repos_changed(worktree WorktreeSnapshot, changes []UpdatedGitRepository, mut cx GitContext) {
	assert worktree.is_local
	for id in store.repositories.keys() {
		mut repository := store.repository(id) or { continue }
		path := repository.snapshot_data.work_directory_abs_path
		if changes.any(it.old_work_directory_abs_path == ?string(path) || it.new_work_directory_abs_path == ?string(path)) {
			repository.reload_buffer_diff_bases(mut cx)
			store.repositories[id] = repository.clone()
		}
	}
}

pub fn GitStore.coalesce_repo_paths(input []string) []string {
	mut paths := input.clone()
	paths.sort()
	mut result := []string{}
	for path in paths {
		if result.len > 0 && PathStyle.posix.starts_with(path.clone(), result.last()) { continue }
		result << path.clone()
	}
	return result
}

pub fn GitStore.limit_repo_paths(paths []string) []string {
	return if paths.len > max_scoped_status_paths { [''] } else { paths.clone() }
}

pub fn (store &GitStore) process_updated_entries(worktree WorktreeSnapshot, updated_entries []UpdatedEntry) map[u64][]string {
	mut entries := updated_entries.map(it.path.clone())
	entries.sort()
	mut absolute := []string{}
	for path in entries { absolute << store_worktree_absolutize(&worktree, path) }
	mut repositories := store.repositories.values().map(it.snapshot_data.clone())
	repositories.sort(a.work_directory_abs_path > b.work_directory_abs_path)
	mut used := []bool{len: absolute.len}
	mut result := map[u64][]string{}
	// The ordered Rust task join visits more-specific repository paths first.
	// Keep empty entries when all a repository's candidates were claimed inside.
	for repository in repositories {
		mut found := false
		mut paths := []string{}
		for index, path in absolute {
			if relative := repository.abs_path_to_repo_path(path) {
				found = true
				if !used[index] {
					used[index] = true
					paths << relative
				}
			}
		}
		if found { result[repository.id] = GitStore.coalesce_repo_paths(paths) }
	}
	return result
}

pub fn (mut store GitStore) settings_changed(setting GitDiffBaseSetting, mut cx GitContext) {
	store.set_diff_base(setting, mut cx)
	store.activate_parked_repositories_where_parking_disabled(mut cx)
}

pub fn (mut store GitStore) configuration_changed(mut cx GitContext) {
	if !store.is_local() { return }
	for id in store.repositories.keys() {
		mut repository := store.repository(id) or { continue }
		if repository.worker_closed {
			mut options := repository.options.clone()
			options.environment_id = store.state.environment_id
			options.fs_id = store.state.fs_id
			options.is_trusted = store.repository_is_trusted(id, cx)
			repository.respawn_local_worker(options, mut cx)
			repository.schedule_scan(false, mut cx)
			store.repositories[id] = repository.clone()
		}
	}
	for id in store.display_diffs.keys() { store.refresh_diff_base_for_repo(id, mut cx) }
	store.emit_store_event(GitStoreEvent{ kind: .global_configuration_updated }, mut cx)
}

fn (mut store GitStore) start_buffer_repath(buffer_id u64, mapping RepositoryPath, mut cx GitContext) {
	if GitStore.buffer_is_symlink(buffer_id, cx) {
		buffer := cx.buffer(buffer_id) or { return }
		mut state := (store.diffs[buffer_id] or { return }).clone()
		state.diff_bases_changed(buffer, DiffBasesChange{ kind: .set_both }, mut cx)
		store.diffs[buffer_id] = state.clone()
		return
	}
	mut repository := store.repository(mapping.repository_id) or { return }
	pending := repository.dispatch_operation('load_committed_text', RepositoryRequest{ buffer_id: buffer_id, path: mapping.repo_path.clone() }, mut cx) or {
		cx.emit(HostEffect{ kind: 'log.error', message: err.msg() })
		return
	}
	store.repositories[mapping.repository_id] = repository.clone()
	id := cx.allocate_id()
	store.core_operations[id] = CoreOperation{
		id:            id
		kind:          'buffer_repath'
		repository_id: mapping.repository_id
		buffer_id:     buffer_id
		child_id:      pending.request_id
		detached:      true
		payload:       if result := pending.value {
			json2.encode(result, escape_unicode: true, time_as_unix: true)
		} else {
			''
		}
	}
	store.advance_core_operations(mut cx)
}
