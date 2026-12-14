// SPDX-License-Identifier: GPL-3.0-or-later
module gitstore

// Source-local store closures called by the serialized Repository worker.
// Historic index buffers are not entries in Rust's BufferStore, even though
// the adapter retains their native snapshots in the same context map.
fn diff_buffer_at_project_path(path &ProjectPath, cx &GitContext) ?BufferSnapshot {
	for id, buffer in cx.buffers {
		if !buffer.alive || id in cx.diff.index_files { continue }
		if file := buffer.file_snapshot() {
			if file.worktree_id == path.worktree_id && file.path == path.path {
				return buffer.clone()
			}
		}
	}
	return none
}

pub fn (mut store GitStore) prepare_whole_file_index(repository_id u64, paths []string, stage bool, mut cx GitContext) map[u64]u64 {
	mut counts := map[u64]u64{}
	if !store.alive { return counts }
	repo := (store.repository(repository_id) or { return counts }).clone()
	for path in paths {
		project_path := repo.repo_path_to_project_path(path.clone(), cx) or { continue }
		buffer := diff_buffer_at_project_path(&project_path, cx) or { continue }
		mut state := store.buffer_git_state(buffer.id) or { continue }
		state.mark_whole_file_stage_or_unstage_pending(stage, buffer.clone(), mut cx)
		state.hunk_staging_operation_count++
		counts[buffer.id] = state.hunk_staging_operation_count
		store.diffs[buffer.id] = state.clone()
	}
	return counts
}

pub fn (mut store GitStore) finish_whole_file_index(_repository_id u64, _paths []string, counts map[u64]u64, success bool, mut cx GitContext) {
	// The source retains weak states captured before I/O; it does not resolve
	// paths again. Missing states have been released and are skipped.
	for buffer_id, count in counts {
		if mut state := store.buffer_git_state(buffer_id) {
			if success {
				state.hunk_staging_operation_count_as_of_write = count
			} else {
				state.clear_pending_hunks(mut cx)
			}
			store.diffs[buffer_id] = state.clone()
		}
	}
}

pub fn (mut store GitStore) set_index_written(repository_id u64, path string, count ?u64, cx &GitContext) ! {
	if operation_count := count {
		if !store.alive { return error('Git store dropped') }
		repo := (store.repository(repository_id) or { return }).clone()
		project_path := repo.repo_path_to_project_path(path, cx) or { return }
		buffer := diff_buffer_at_project_path(&project_path, cx) or { return }
		if mut state := store.buffer_git_state(buffer.id) {
			state.hunk_staging_operation_count_as_of_write = operation_count
			store.diffs[buffer.id] = state.clone()
		}
	}
}
