// SPDX-License-Identifier: GPL-3.0-or-later
module gitstore

import json2

pub fn GitStore.local(options GitStoreOptions, mut cx GitContext) GitStore {
	mut store := GitStore.new(options, GitStoreState{ mode: .local, environment_id: options.environment_id, fs_id: options.fs_id }, mut cx)
	if !cx.fs_is_fake {
		for path in [store_path_join(cx.config_dir, 'git/config'),
			store_path_join(cx.home_dir, '.gitconfig')] {
			store.subscriptions << cx.emit(HostEffect{ kind: 'fs.watch_configuration', fs_id: store.state.fs_id, paths: [path], payload: '{"latency_ms":100}', project_id: store.id })
		}
	}
	return store.clone()
}

pub fn GitStore.remote(options GitStoreOptions, mut cx GitContext) GitStore {
	return GitStore.new(options, GitStoreState{ mode: .remote, upstream_client: options.client_id, upstream_project_id: options.project_id, upstream_is_collab: options.via_collab }, mut cx)
}

pub fn GitStore.new(options GitStoreOptions, state GitStoreState, mut cx GitContext) GitStore {
	$if !ownership ? {
		$compile_error('Build gitstore with V -ownership; see scripts/build.sh')
	}
	id := if options.id == 0 { cx.allocate_id() } else { options.id }
	mut store := GitStore{ id: id, state: state.clone(), buffer_store_id: options.buffer_store_id, worktree_store_id: options.worktree_store_id, diff_base_setting: cx.default_diff_base }
	for event in ['worktree_store', 'buffer_store'] {
		store.subscriptions << cx.emit(HostEffect{ kind: 'subscribe.${event}', project_id: id })
	}
	if cx.trusted_worktrees_available {
		store.subscriptions << cx.emit(HostEffect{ kind: 'subscribe.trusted_worktrees', project_id: id })
	}
	store.subscriptions << cx.emit(HostEffect{ kind: 'observe.project_settings', project_id: id })
	cx.object_read_limits[id] = max_concurrent_object_reads
	cx.object_reads_running[id] = 0
	return store.clone()
}

pub fn (mut store GitStore) set_project(project_id u64) { store.project_id = project_id }

pub fn (store &GitStore) is_local() bool { return store.state.mode == .local }

pub fn (mut store GitStore) emit_store_event(event GitStoreEvent, mut cx GitContext) {
	store.events << event.clone()
	cx.emit(HostEffect{
		kind:          'git_store.event'
		project_id:    store.id
		repository_id: event.repository_id or { 0 }
		payload:       json2.encode(event,
			escape_unicode: true
			time_as_unix:   true
		)
	})
}

pub fn (mut store GitStore) set_active_repo_id(id u64, mut cx GitContext) {
	if store.active_repo_id != ?u64(id) {
		store.active_repo_id = id
		store.emit_store_event(GitStoreEvent{ kind: .active_repository_changed, repository_id: id }, mut cx)
	}
}

pub fn (mut store GitStore) set_active_repo_for_path(path ProjectPath, mut cx GitContext) {
	if repo := store.repository_and_path_for_project_path(path, cx) {
		store.set_active_repo_id(repo.repository_id, mut cx)
	}
}

pub fn (mut store GitStore) set_active_repo_for_worktree(worktree_id u64, mut cx GitContext) {
	worktree := cx.worktree(worktree_id) or { return }
	mut best := ?u64(none)
	mut longest := -1
	for id in store.repositories.keys() {
		repo := store.repository(id) or { continue }
		path := repo.snapshot_data.work_directory_abs_path
		// Open folders can be nested below a repository or its submodule.
		if store_path_is_under(worktree.abs_path, path) && path.len > longest {
			longest = path.len
			best = id
		}
	}
	if id := best { store.set_active_repo_id(id, mut cx) }
}

pub fn (store &GitStore) repository(id u64) ?Repository {
	if repository := store.repositories[id] { return repository.clone() }
	return none
}

pub fn (store &GitStore) repositories_snapshot() map[u64]Repository {
	return store.repositories.clone()
}

pub fn (store &GitStore) active_repository() ?Repository {
	id := store.active_repo_id or { return none }
	return store.repository(id)
}

pub fn GitStore.file_is_symlink(file BufferFile, cx &GitContext) bool {
	if worktree := cx.worktree(file.worktree_id) {
		if entry := worktree.entries[file.path] { return entry.canonical_path != none }
		return false
	}
	return file.is_symlink
}

pub fn GitStore.buffer_is_symlink(buffer_id u64, cx &GitContext) bool {
	buffer := cx.buffer(buffer_id) or { return false }
	file := buffer.file_snapshot() or { return false }
	return GitStore.file_is_symlink(file, cx)
}

pub fn (store &GitStore) repository_and_path_for_buffer_id(buffer_id u64, cx &GitContext) ?RepositoryPath {
	buffer := cx.buffer(buffer_id) or { return none }
	file := buffer.file_snapshot() or { return none }
	return store.repository_and_path_for_project_path(ProjectPath{ worktree_id: file.worktree_id, path: file.path.clone() }, cx)
}

pub fn (store &GitStore) repository_and_path_for_project_path(path ProjectPath, cx &GitContext) ?RepositoryPath {
	abs_path := store_absolutize(path, cx) or { return none }
	mut result := ?RepositoryPath(none)
	mut best_path := ''
	for id, repository in store.repositories {
		if relative := repository.snapshot_data.abs_path_to_repo_path(abs_path) {
			root := repository.snapshot_data.work_directory_abs_path
			if result == none || root > best_path {
				best_path = root.clone()
				result = RepositoryPath{ repository_id: id, repo_path: relative }
			}
		}
	}
	return result
}

pub fn (store &GitStore) status_for_buffer_id(buffer_id u64, cx &GitContext) ?FileStatus {
	mapping := store.repository_and_path_for_buffer_id(buffer_id, cx) or { return none }
	repository := store.repository(mapping.repository_id) or { return none }
	entry := repository.snapshot_data.status_for_path(mapping.repo_path) or { return none }
	return entry.status
}

pub fn (store &GitStore) project_path_git_status(path ProjectPath, cx &GitContext) ?FileStatus {
	mapping := store.repository_and_path_for_project_path(path, cx) or { return none }
	repository := store.repository(mapping.repository_id) or { return none }
	entry := repository.snapshot_data.status_for_path(mapping.repo_path) or { return none }
	return entry.status
}

pub fn (store &GitStore) display_names(cx &GitContext) map[u64]string {
	mut ids := []u64{}
	mut paths := []string{}
	for id, repository in store.repositories {
		ids << id
		paths << repository.snapshot_data.work_directory_abs_path.clone()
	}
	names := disambiguated_display_names(paths, cx.path_style)
	mut result := map[u64]string{}
	for i, id in ids { result[id] = names[i].clone() }
	return result
}

pub fn (store &GitStore) original_repo_path_for_worktree(worktree_id u64) ?string {
	mut ids := []u64{}
	if active := store.active_repo_id { ids << active }
	ids << store.worktree_ids.keys()
	for id in ids {
		if worktree_id in (store.worktree_ids[id] or { []u64{} }) {
			repository := store.repository(id) or { return none }
			return repository.snapshot_data.main_worktree_abs_path()
		}
	}
	return none
}

pub fn (store &GitStore) repo_snapshots() map[u64]RepositorySnapshot {
	mut result := map[u64]RepositorySnapshot{}
	for id, repository in store.repositories { result[id] = repository.snapshot_data.clone() }
	return result
}

pub fn (store &GitStore) display_repo_snapshots(cx &GitContext) map[u64]RepositorySnapshot {
	mut snapshots := store.repo_snapshots()
	if store.diff_base_setting == .head { return snapshots }
	for id, mut snapshot in snapshots {
		if display := store.display_diffs[id] {
			if buffers_id := display.buffers {
				if buffers := cx.diff.display_buffers[buffers_id] {
					if statuses := buffers.status_entries {
						snapshot.statuses_by_path = statuses.clone()
					}
				}
			}
		}
	}
	return snapshots
}

pub fn (mut store GitStore) on_jobs_updated(mut cx GitContext) {
	store.emit_store_event(GitStoreEvent{ kind: .jobs_updated }, mut cx)
}

pub fn (store &GitStore) repository_is_trusted(repository_id u64, cx &GitContext) bool {
	if !cx.trusted_worktrees_available { return false }
	for id in store.worktree_ids[repository_id] or { []u64{} } {
		if cx.trusted_worktrees[id] or { false } { return true }
	}
	return false
}

pub fn (target &PermalinkTarget) selection() ?LineRange {
	return if target.kind == .buffer { target.range } else { none }
}

fn store_absolutize(path ProjectPath, cx &GitContext) ?string {
	worktree := cx.worktree(path.worktree_id) or { return none }
	return store_worktree_absolutize(&worktree, path.path)
}

fn store_worktree_absolutize(worktree &WorktreeSnapshot, path string) string {
	// Worktree::absolutize appends canonical RelPath components using the
	// worktree's own separators; an empty relative path keeps the root exact.
	mut absolute := worktree.abs_path.clone()
	if path.len == 0 { return absolute }
	separator := worktree.path_style.primary_separator()
	for component in path.split('/') {
		if !absolute.ends_with(separator) { absolute += separator }
		absolute += component
	}
	return absolute
}

fn store_path_join(root string, relative string) string {
	return PathStyle.local().join(root, relative)
}

fn store_path_is_under(path string, root string) bool {
	// Source calls std::path::Path here, which follows the host's separators.
	return PathStyle.local().starts_with(path, root)
}

fn store_relative_path(path string, root string) ?string {
	return PathStyle.local().strip_prefix(path, root)
}

fn store_path_depth(path string) int {
	components := PathStyle.local().path_parts(path)
	return components.parts.len + int(components.rooted) + int(components.prefix.len > 0)
}

fn store_append_unique(mut values []u64, addition []u64) {
	for value in addition { if value !in values { values << value } }
}
