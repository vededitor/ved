// SPDX-License-Identifier: GPL-3.0-or-later
module gitstore

import json2

pub fn (buffers &DisplayDiffBuffers) status_for_path(path string) ?FileStatus {
	if entries := buffers.status_entries {
		for entry in entries { if entry.repo_path == path { return entry.status } }
		return none
	}
	if status := buffers.statuses[path] { return status }
	return none
}

pub fn (store &GitStore) diff_base() GitDiffBaseSetting { return store.diff_base_setting }

pub fn (mut store GitStore) set_diff_base(setting GitDiffBaseSetting, mut cx GitContext) {
	if store.diff_base_setting == setting { return }
	store.diff_base_setting = setting
	for _, state in store.display_diffs {
		if task := state.refresh { cx.emit(HostEffect{ kind: 'task.cancel', id: task }) }
		if entity := state.buffers {
			cx.emit(HostEffect{ kind: 'entity.release_display_diff', id: entity })
		}
	}
	store.display_diffs.clear()
	if setting == .default_branch {
		for id in store.repositories.keys() { store.refresh_diff_base_for_repo(id, mut cx) }
	}
	store.events << GitStoreEvent{ kind: .diff_base_changed }
	cx.emit(HostEffect{ kind: 'git_store.diff_base_changed' })
}

pub fn (store &GitStore) display_status_for_buffer_id(buffer_id u64, cx &GitContext) ?FileStatus {
	path := store.repository_and_path_for_buffer_id(buffer_id, cx) or { return none }
	return store.display_status(path.repository_id, path.repo_path, cx)
}

pub fn (store &GitStore) display_status_for_project_path(path ProjectPath, cx &GitContext) ?FileStatus {
	mapping := store.repository_and_path_for_project_path(path, cx) or { return none }
	return store.display_status(mapping.repository_id, mapping.repo_path, cx)
}

pub fn (store &GitStore) display_status(repository_id u64, path string, cx &GitContext) ?FileStatus {
	if store.diff_base_setting == .default_branch {
		if state := store.display_diffs[repository_id] {
			if id := state.buffers {
				if buffers := cx.diff.display_snapshot(id) { return buffers.status_for_path(path) }
			}
		}
	}
	repo := (store.repository(repository_id) or { return none }).clone()
	entry := repo.snapshot_data.status_for_path(path) or { return none }
	return entry.status
}

pub fn (store &GitStore) display_diff_for_repo(repository_id u64) ?u64 {
	state := (store.display_diffs[repository_id] or { return none }).clone()
	return state.buffers
}

pub fn (mut store GitStore) open_display_diff(buffer_id u64, mut cx GitContext) !Pending[OpenedDiff] {
	if store.diff_base_setting == .default_branch {
		if path := store.repository_and_path_for_buffer_id(buffer_id, cx) {
			if state := store.display_diffs[path.repository_id] {
				if id := state.buffers {
					if buffers := cx.diff.display_snapshot(id) {
						if oid := buffers.base_oids[path.repo_path] {
							return store.open_diff_since(optional_text(oid), buffer_id, path.repository_id, mut cx)
						}
						if status := buffers.status_for_path(path.repo_path) {
							if status.is_created() {
								return store.open_diff_since(none, buffer_id, path.repository_id, mut cx)
							}
						}
					}
				}
			}
		}
	}
	return store.open_uncommitted_diff(buffer_id, mut cx)
}

pub fn (mut store GitStore) ensure_display_diff(repository_id u64, resolved_ref string, mut cx GitContext) u64 {
	mut state := ((&store).display_diffs[repository_id] or { DisplayDiff{} }).clone()
	if id := (&state).buffers {
		if mut buffers := cx.diff.display_snapshot(id) {
			buffers.base_ref = resolved_ref.clone()
			cx.diff.display_buffers[id] = buffers.clone()
		}
		cx.emit(HostEffect{
			kind:          'diff_buffer_list.set_diff_base'
			repository_id: repository_id
			payload:       json2.encode(DisplayDiffBuffers{ id: id, repository_id: repository_id, base_ref: resolved_ref },
				escape_unicode: true
				time_as_unix:   true
			)
		})
		return id
	}
	id := cx.allocate_id()
	buffers := DisplayDiffBuffers{ id: id, repository_id: repository_id, base_ref: resolved_ref.clone() }
	cx.diff.display_buffers[id] = buffers.clone()
	cx.emit(HostEffect{
		kind:          'diff_buffer_list.new_merge_base'
		repository_id: repository_id
		payload:       json2.encode(buffers,
			escape_unicode: true
			time_as_unix:   true
		)
	})
	store.subscriptions << cx.emit(HostEffect{ kind: 'diff_buffer_list.subscribe_file_list_changed', repository_id: repository_id, payload: id.str() })
	state.buffers = id
	store.display_diffs[repository_id] = state.clone()
	return id
}

pub fn (mut store GitStore) display_diff_file_list_changed(repository_id u64, mut cx GitContext) {
	store.events << GitStoreEvent{ kind: .diff_base_changed, repository_id: repository_id }
	cx.emit(HostEffect{ kind: 'git_store.diff_base_changed', repository_id: repository_id })
}

pub fn (mut store GitStore) refresh_diff_base_for_repo(repository_id u64, mut cx GitContext) {
	if store.diff_base_setting == .head { return }
	mut repo := (store.repository(repository_id) or { return }).clone()
	id := cx.allocate_id()
	mut state := ((&store).display_diffs[repository_id] or { DisplayDiff{} }).clone()
	if old := state.refresh { cx.emit(HostEffect{ kind: 'task.cancel', id: old }) }
	state.refresh = id
	store.display_diffs[repository_id] = state.clone()
	pending := repo.default_branch(RepositoryRequest{ include_remote_name: true }, mut cx) or {
		store.repositories[repository_id] = repo.clone()
		store.complete_display_refresh(id, repository_id, none, err.msg(), mut cx)
		return
	}
	store.repositories[repository_id] = repo.clone()
	if value := pending.value {
		store.complete_display_refresh(id, repository_id, value.text, none, mut cx)
	} else {
		store.diff_operations[id] = DiffOperation{ id: id, kind: 'display_refresh', repository_id: repository_id, native_request: pending.request_id }
	}
}

pub fn (mut store GitStore) finish_display_diff_refresh(id u64, mut cx GitContext) !Pending[bool] {
	mut op := store.diff_operation(id) or { return Pending[bool]{ request_id: id, value: true } }
	if op.finished { return Pending[bool]{ request_id: id, value: true } }
	mut repo := store.repository(op.repository_id) or { return Pending[bool]{ request_id: id, value: true } }
	pending := repo.finish_operation(op.native_request, mut cx) or {
		store.repositories[op.repository_id] = repo.clone()
		store.complete_display_refresh(id, op.repository_id, none, err.msg(), mut cx)
		op.finished = true
		store.diff_operations[id] = op.clone()
		return Pending[bool]{ request_id: id, value: true }
	}
	store.repositories[op.repository_id] = repo.clone()
	if result := pending.value {
		store.complete_display_refresh(id, op.repository_id, result.text, none, mut cx)
		op.finished = true
		store.diff_operations[id] = op.clone()
		return Pending[bool]{ request_id: id, value: true }
	}
	return Pending[bool]{ request_id: id }
}

fn (mut store GitStore) complete_display_refresh(id u64, repository_id u64, resolved_ref ?string, failure ?string, mut cx GitContext) {
	mut state := (store.display_diffs[repository_id] or { return }).clone()
	// Dropping/replacing a refresh task in Rust prevents stale completion.
	if state.refresh != ?u64(id) { return }
	state.refresh = none
	store.display_diffs[repository_id] = state.clone()
	if message := failure {
		cx.emit(HostEffect{ kind: 'log.error', repository_id: repository_id, message: message })
		return
	}
	if value := resolved_ref {
		store.ensure_display_diff(repository_id, value, mut cx)
		store.display_diff_file_list_changed(repository_id, mut cx)
	} else {
		if entity := state.buffers {
			state.buffers = none
			store.display_diffs[repository_id] = state.clone()
			cx.emit(HostEffect{ kind: 'entity.release_display_diff', id: entity })
			store.display_diff_file_list_changed(repository_id, mut cx)
		}
	}
}

pub struct ReloadBufferState implements IClone {
pub mut:
	buffer        BufferSnapshot
	repo_path     string
	is_symlink    bool
	current_index ?OptionalText
	current_head  ?OptionalText
}

pub struct BufferDiffBasesUpdate implements IClone {
pub mut:
	buffer_id u64
	change    ?DiffBasesChange
}

pub fn (store &GitStore) prepare_repository_diff_reload(repository_id u64, cx &GitContext) []ReloadBufferState {
	repo := store.repository(repository_id) or { return []ReloadBufferState{} }
	mut result := []ReloadBufferState{}
	for buffer_id, state in store.diffs {
		buffer := cx.buffer(buffer_id) or { continue }
		file := buffer.file_snapshot() or { continue }
		if buffer_id in cx.diff.index_files { continue }
		path := repo.snapshot_data.abs_path_to_repo_path(file.full_path) or { continue }
		unstaged := state.unstaged_diff(cx) != none
		staged := state.staged_diff(cx) != none
		uncommitted := state.uncommitted_diff(cx) != none
		result << ReloadBufferState{
			buffer:        buffer.clone()
			repo_path:     path
			is_symlink:    GitStore.buffer_is_symlink(buffer_id, cx)
			current_index: if unstaged || staged {
				?OptionalText(OptionalText{ present: state.index_text != none, value: state.index_text or { '' } })
			} else {
				?OptionalText(none)
			}
			current_head:  if staged || uncommitted {
				?OptionalText(OptionalText{ present: state.head_text != none, value: state.head_text or { '' } })
			} else {
				?OptionalText(none)
			}
		}
	}
	return result
}

pub fn (mut store GitStore) apply_repository_diff_reload(changes []BufferDiffBasesUpdate, mut cx GitContext) {
	for entry in changes {
		buffer := cx.buffer(entry.buffer_id) or { continue }
		mut state := store.buffer_git_state(entry.buffer_id) or { continue }
		mut message := UpdateDiffBases{ buffer_id: entry.buffer_id, mode: 'unchanged' }
		if change := entry.change {
			match change.kind {
				.set_index {
					message.mode = 'index_only'
					message.staged_text = change.index
				}
				.set_head {
					message.mode = 'head_only'
					message.committed_text = change.head
				}
				.set_each {
					message.mode = 'index_and_head'
					message.staged_text = change.index
					message.committed_text = change.head
				}
				.set_both {
					message.mode = 'index_matches_head'
					message.committed_text = change.head
				}
			}
		}
		store.send_downstream_diff_bases(message, mut cx)
		state.diff_bases_changed(buffer, entry.change, mut cx)
		store.diffs[entry.buffer_id] = state.clone()
	}
}
