// SPDX-License-Identifier: GPL-3.0-or-later
module gitstore

pub enum ParkedActivationKind {
	worktrees
	under_path
	containing_path
}

pub struct ParkedActivation implements IClone {
pub mut:
	kind         ParkedActivationKind
	worktree_ids []u64
	path         string
}

fn (selection &ParkedActivation) matches(parked &ParkedRepository) bool {
	return match selection.kind {
		.worktrees { parked.worktree_id in selection.worktree_ids }
		.under_path { store_path_is_under(parked.work_directory_abs_path, selection.path) }
		.containing_path { store_path_is_under(selection.path, parked.work_directory_abs_path) }
	}
}

pub fn GitStore.parking_enabled(worktree_id u64, cx &GitContext) bool {
	worktree := cx.worktree(worktree_id) or { return false }
	return worktree.file_scan_depth != none
}

pub fn (store &GitStore) should_park_repository(repository ParkedRepository, worktree WorktreeSnapshot, cx &GitContext) bool {
	if !GitStore.parking_enabled(repository.worktree_id, cx) || worktree.root_repo_common_dir != none {
		return false
	}
	relative := store_relative_path(repository.work_directory_abs_path, worktree.abs_path) or { return false }
	if store_path_depth(relative) < min_parked_repository_depth { return false }
	for _, active in store.repositories {
		if store_path_is_under(repository.work_directory_abs_path, active.snapshot_data.work_directory_abs_path) {
			return false
		}
	}
	for _, buffer in cx.buffers {
		if !buffer.alive { continue }
		if file := buffer.file_snapshot() {
			if path := store_absolutize(ProjectPath{ worktree_id: file.worktree_id, path: file.path.clone() }, cx) {
				if store_path_is_under(path, repository.work_directory_abs_path) { return false }
			}
		}
	}
	return true
}

pub fn (mut store GitStore) take_parked_at(path string) []u64 {
	mut ids := []u64{}
	mut keep := []ParkedRepository{}
	for parked in store.parked_repositories {
		if parked.work_directory_abs_path == path {
			if parked.worktree_id !in ids { ids << parked.worktree_id }
		} else {
			keep << parked.clone()
		}
	}
	store.parked_repositories = keep
	return ids
}

pub fn (mut store GitStore) retarget_parked_repositories(update UpdatedGitRepository) {
	old := update.old_work_directory_abs_path or { return }
	if next := update.new_work_directory_abs_path {
		if old == next { return }
		if dot_git := update.dot_git_abs_path {
			if repository_dir := update.repository_dir_abs_path {
				if common_dir := update.common_dir_abs_path {
					for worktree_id in store.take_parked_at(old) {
						if !store.parked_repositories.any(it.worktree_id == worktree_id && it.work_directory_abs_path == next) {
							store.parked_repositories << ParkedRepository{ worktree_id: worktree_id, work_directory_abs_path: next.clone(), dot_git_abs_path: dot_git.clone(), repository_dir_abs_path: repository_dir.clone(), common_dir_abs_path: common_dir.clone() }
						}
					}
					return
				}
			}
		}
	}
	store.parked_repositories = store.parked_repositories.filter(it.work_directory_abs_path != old)
}

pub fn (mut store GitStore) activate_parked_repositories(selection ParkedActivation, mut cx GitContext) {
	if store.parked_repositories.len == 0 { return }
	mut activate := []ParkedRepository{}
	mut keep := []ParkedRepository{}
	for parked in store.parked_repositories {
		if selection.matches(&parked) { activate << parked.clone() } else { keep << parked.clone() }
	}
	store.parked_repositories = keep
	for parked in activate { store.register_local_repository(parked, mut cx) }
}

pub fn (mut store GitStore) activate_parked_repositories_where_parking_disabled(mut cx GitContext) {
	mut ids := []u64{}
	for parked in store.parked_repositories {
		if !GitStore.parking_enabled(parked.worktree_id, cx) && parked.worktree_id !in ids {
			ids << parked.worktree_id
		}
	}
	if ids.len > 0 {
		store.activate_parked_repositories(ParkedActivation{ kind: .worktrees, worktree_ids: ids }, mut cx)
	}
}

pub fn (mut store GitStore) activate_parked_repositories_under(path string, mut cx GitContext) {
	store.activate_parked_repositories(ParkedActivation{ kind: .under_path, path: path }, mut cx)
}

pub fn (mut store GitStore) activate_parked_repositories_for_buffer(buffer_id u64, mut cx GitContext) {
	if store.parked_repositories.len == 0 { return }
	buffer := cx.buffer(buffer_id) or { return }
	file := buffer.file_snapshot() or { return }
	path := store_absolutize(ProjectPath{ worktree_id: file.worktree_id, path: file.path.clone() }, cx) or { return }
	store.activate_parked_repositories(ParkedActivation{ kind: .containing_path, path: path }, mut cx)
}

pub fn (mut store GitStore) register_local_repository(repository ParkedRepository, mut cx GitContext) {
	if !store.is_local() { return }
	mut ids := store.take_parked_at(repository.work_directory_abs_path)
	store_append_unique(mut ids, [repository.worktree_id])
	for id, existing in store.repositories {
		if existing.snapshot_data.work_directory_abs_path == repository.work_directory_abs_path {
			mut current := (store.worktree_ids[id] or { []u64{} }).clone()
			store_append_unique(mut current, ids)
			store.worktree_ids[id] = current
			store.activate_parked_repositories_under(repository.work_directory_abs_path, mut cx)
			return
		}
	}
	id := store.state.next_repository_id
	store.state.next_repository_id++
	trusted := cx.trusted_worktrees_available && (cx.trusted_worktrees[repository.worktree_id] or { false })
	options := RepositoryOptions{
		store_id:          store.id
		buffer_store_id:   store.buffer_store_id
		environment_id:    store.state.environment_id
		fs_id:             store.state.fs_id
		is_trusted:        trusted
		object_read_limit: max_concurrent_object_reads
		snapshot:          RepositorySnapshot{ id: id, work_directory_abs_path: repository.work_directory_abs_path.clone(), dot_git_abs_path: repository.dot_git_abs_path.clone(), repository_dir_abs_path: repository.repository_dir_abs_path.clone(), common_dir_abs_path: repository.common_dir_abs_path.clone(), path_style: cx.path_style }
	}
	mut repo := Repository.local(options, mut cx)
	downstream := store.downstream_client() != none
	if downstream {
		store.enqueue_downstream(DownstreamUpdate{ kind: .repository, repository_id: id, snapshot: repo.snapshot_data.clone() }, mut cx)
	}
	repo.schedule_scan(downstream, mut cx)
	store.subscriptions << cx.emit(HostEffect{ kind: 'subscribe.repository_events', repository_id: id, project_id: store.id })
	store.subscriptions << cx.emit(HostEffect{ kind: 'subscribe.repository_jobs', repository_id: id, project_id: store.id })
	store.repositories[id] = repo.clone()
	store.worktree_ids[id] = ids
	store.emit_store_event(GitStoreEvent{ kind: .repository_added }, mut cx)
	store.refresh_diff_base_for_repo(id, mut cx)
	if store.active_repo_id == none { store.set_active_repo_id(id, mut cx) }
	store.activate_parked_repositories_under(repository.work_directory_abs_path, mut cx)
}

pub fn (mut store GitStore) update_repositories_from_worktree(worktree_id u64, updates []UpdatedGitRepository, mut cx GitContext) {
	if !store.is_local() { return }
	trusted := cx.trusted_worktrees_available && (cx.trusted_worktrees[worktree_id] or { false })
	mut sorted := updates.clone()
	// None sorts before Some, then shallower roots before nested repositories.
	sorted.sort_with_compare(fn (a &UpdatedGitRepository, b &UpdatedGitRepository) int {
		left := if path := a.new_work_directory_abs_path { store_path_depth(path) } else { -1 }
		right := if path := b.new_work_directory_abs_path { store_path_depth(path) } else { -1 }
		return if left < right {
			-1
		} else if left > right {
			1
		} else {
			0
		}
	})
	mut removed := []u64{}
	for update in sorted {
		store.retarget_parked_repositories(update.clone())
		mut existing_id := ?u64(none)
		for id, repo in store.repositories {
			path := repo.snapshot_data.work_directory_abs_path
			if update.old_work_directory_abs_path == ?string(path) || update.new_work_directory_abs_path == ?string(path) {
				existing_id = id
				break
			}
		}
		if id := existing_id {
			if next := update.new_work_directory_abs_path {
				mut ids := (store.worktree_ids[id] or { []u64{} }).clone()
				store_append_unique(mut ids, store.take_parked_at(next.clone()))
				store_append_unique(mut ids, [worktree_id])
				store.worktree_ids[id] = ids
				mut repo := store.repository(id) or { continue }
				mut reinitialize := false
				if update.old_work_directory_abs_path != update.new_work_directory_abs_path && update.dot_git_abs_path != none && update.repository_dir_abs_path != none && update.common_dir_abs_path != none {
					mut options := repo.options.clone()
					options.snapshot = repo.snapshot_data.clone()
					options.snapshot.work_directory_abs_path = next.clone()
					options.snapshot.dot_git_abs_path = update.dot_git_abs_path or { '' }
					options.snapshot.repository_dir_abs_path = update.repository_dir_abs_path or { '' }
					options.snapshot.common_dir_abs_path = update.common_dir_abs_path or { '' }
					options.environment_id = store.state.environment_id
					options.fs_id = store.state.fs_id
					options.is_trusted = trusted
					repo.reinitialize_local_backend(options, mut cx)
					reinitialize = true
				}
				if !reinitialize { repo.snapshot_data.work_directory_abs_path = next.clone() }
				repo.schedule_scan(store.downstream_client() != none, mut cx)
				store.repositories[id] = repo.clone()
			} else {
				if current := (&store).worktree_ids[id] {
					ids := current.filter(it != worktree_id)
					empty := ids.len == 0
					store.worktree_ids[id] = ids
					if empty { removed << id }
				}
			}
		} else {
			next := update.new_work_directory_abs_path or { continue }
			dot_git := update.dot_git_abs_path or { continue }
			repository_dir := update.repository_dir_abs_path or { continue }
			common_dir := update.common_dir_abs_path or { continue }
			worktree := cx.worktree(worktree_id) or { continue }
			parked := ParkedRepository{ worktree_id: worktree_id, work_directory_abs_path: next, dot_git_abs_path: dot_git, repository_dir_abs_path: repository_dir, common_dir_abs_path: common_dir }
			if store.should_park_repository(parked.clone(), worktree, cx) {
				store.parked_repositories = store.parked_repositories.filter(it.worktree_id != parked.worktree_id || it.work_directory_abs_path != parked.work_directory_abs_path)
				store.parked_repositories << parked.clone()
			} else {
				store.register_local_repository(parked, mut cx)
			}
		}
	}
	for id in removed {
		if store.active_repo_id == ?u64(id) {
			store.active_repo_id = none
			store.emit_store_event(GitStoreEvent{ kind: .active_repository_changed }, mut cx)
		}
		store.display_diffs.delete(id)
		store.repositories.delete(id)
		store.enqueue_downstream(DownstreamUpdate{ kind: .remove, repository_id: id }, mut cx)
		store.emit_store_event(GitStoreEvent{ kind: .repository_removed, repository_id: id }, mut cx)
	}
}

pub fn (mut store GitStore) select_fallback_active_repository(mut cx GitContext) {
	keys := store.repositories.keys()
	store.active_repo_id = if keys.len > 0 { ?u64(keys[0]) } else { none }
	store.emit_store_event(GitStoreEvent{ kind: .active_repository_changed, repository_id: store.active_repo_id }, mut cx)
}
