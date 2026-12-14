// SPDX-License-Identifier: GPL-3.0-or-later
module terminalthreadmetadata

import modules.agent.threadmetadatastore as meta

pub struct TerminalThreadMetadataStore implements Owned {
mut:
	db                      TerminalThreadMetadataDb
	terminals               []TerminalThreadMetadata
	terminals_by_paths      []PathIndex
	terminals_by_main_paths []PathIndex
	reload_handles          []meta.SharedTask
	pending_reload_handles  []meta.SharedTask
	reload_requests         []DatabaseTask
	loaded                  bool
	pending_operations      []DbOperation
	worker_batch            []DbOperation
	worker_active           bool
	channel_closed          bool
	operations_task         meta.NativeHandle
pub mut:
	notifications int
	errors        []string
}

pub fn new_store(db TerminalThreadMetadataDb, operations_task meta.NativeHandle, initial_reload meta.SharedTask) TerminalThreadMetadataStore {
	mut store := TerminalThreadMetadataStore{ db: db, operations_task: operations_task }
	store.reload(initial_reload)
	return store
}

pub fn (store &'a TerminalThreadMetadataStore) entry['a](id TerminalId) ?&'a TerminalThreadMetadata {
	for index in 0 .. store.terminals.len {
		if store.terminals[index].terminal_id == id { return &store.terminals[index] }
	}
	return none
}

pub fn (store &'a TerminalThreadMetadataStore) entries['a]() []&'a TerminalThreadMetadata {
	mut result := []&TerminalThreadMetadata{}
	for index in 0 .. store.terminals.len { result << &store.terminals[index] }
	return result
}

fn no_native_release(_ meta.NativeKind, _ u64) {}

pub fn (store &TerminalThreadMetadataStore) reload_task() meta.SharedTask {
	if store.reload_handles.len > 0 { return store.reload_handles[0].clone() }
	task := meta.shared_task(meta.native_handle(0, .operation_task, no_native_release))
	meta.finish_task(&task, .ready)
	return task
}

pub fn (store &TerminalThreadMetadataStore) is_loaded() bool { return store.loaded }

pub fn (store &'a TerminalThreadMetadataStore) entries_for_path['a](paths &meta.PathList, remote &meta.OptionalRemote) []&'a TerminalThreadMetadata {
	return store.matching_entries(paths, remote, false)
}

pub fn (store &'a TerminalThreadMetadataStore) entries_for_main_worktree_path['a](paths &meta.PathList, remote &meta.OptionalRemote) []&'a TerminalThreadMetadata {
	return store.matching_entries(paths, remote, true)
}

fn (store &'a TerminalThreadMetadataStore) matching_entries['a](paths &meta.PathList, remote &meta.OptionalRemote, main bool) []&'a TerminalThreadMetadata {
	mut ids := []TerminalId{}
	if main {
		for index in 0 .. store.terminals_by_main_paths.len {
			if meta.path_list_equal(&store.terminals_by_main_paths[index].paths, paths) {
				ids = store.terminals_by_main_paths[index].ids.clone()
				break
			}
		}
	} else {
		for index in 0 .. store.terminals_by_paths.len {
			if meta.path_list_equal(&store.terminals_by_paths[index].paths, paths) {
				ids = store.terminals_by_paths[index].ids.clone()
				break
			}
		}
	}
	mut result := []&TerminalThreadMetadata{}
	for id in ids {
		for index in 0 .. store.terminals.len {
			if store.terminals[index].terminal_id == id && meta.optional_remote_equal(&store.terminals[index].remote_connection, remote) {
				result << &store.terminals[index]
			}
		}
	}
	return result
}

pub fn (store &TerminalThreadMetadataStore) path_is_referenced_by_terminal(excluded ?TerminalId, path &string, remote &meta.OptionalRemote) bool {
	for index in 0 .. store.terminals.len {
		row := &store.terminals[index]
		if excluded != none && row.terminal_id == excluded { continue }
		if meta.optional_remote_equal(&row.remote_connection, remote) && meta.path_list_contains(row.folder_paths(), path) {
			return true
		}
	}
	return false
}

pub fn (mut store TerminalThreadMetadataStore) save(row TerminalThreadMetadata) {
	store.save_internal(row)
	store.notifications++
}

pub fn (mut store TerminalThreadMetadataStore) rename_terminal(id TerminalId, title string) {
	existing := store.entry(id) or { return }
	mut row := existing.clone()
	custom := normalize_terminal_custom_title(&row.title, title)
	if row.custom_title == custom { return }
	row.custom_title = custom
	store.save_internal(row)
	store.notifications++
}

pub fn (mut store TerminalThreadMetadataStore) change_worktree_paths(current &meta.PathList, remote &meta.OptionalRemote, mutate fn (mut meta.WorktreePaths)) {
	mut ids := []TerminalId{}
	for row in store.entries_for_path(current, remote) { ids << row.terminal_id }
	mut changed := false
	for id in ids {
		existing := store.entry(id) or { continue }
		mut row := existing.clone()
		original := row.worktree_paths.clone()
		mutate(mut row.worktree_paths)
		if meta.worktree_paths_equal(&row.worktree_paths, &original) { continue }
		changed = true
		store.save_internal(row)
	}
	if changed { store.notifications++ }
}

fn remove_from_index(mut indices []PathIndex, paths &meta.PathList, id TerminalId) {
	for index in 0 .. indices.len {
		if meta.path_list_equal(&indices[index].paths, paths) {
			mut kept := []TerminalId{}
			for candidate in indices[index].ids { if candidate != id { kept << candidate } }
			indices[index].ids = kept
			return
		}
	}
}

fn add_to_index(mut indices []PathIndex, paths &meta.PathList, id TerminalId) {
	for index in 0 .. indices.len {
		if meta.path_list_equal(&indices[index].paths, paths) {
			if id !in indices[index].ids { indices[index].ids << id }
			return
		}
	}
	indices << PathIndex{ paths: paths.clone(), ids: [id] }
}

pub fn (mut store TerminalThreadMetadataStore) save_internal(row TerminalThreadMetadata) {
	if existing := store.entry(row.terminal_id) {
		old := existing.clone()
		if !meta.path_list_equal(old.folder_paths(), row.folder_paths()) {
			remove_from_index(mut store.terminals_by_paths, old.folder_paths(), row.terminal_id)
		}
		if !meta.path_list_equal(old.main_worktree_paths(), row.main_worktree_paths()) {
			remove_from_index(mut store.terminals_by_main_paths, old.main_worktree_paths(), row.terminal_id)
		}
	}
	store.cache_terminal_metadata(row.clone())
	store.queue_operation(upsert_operation(row))
}

pub fn (mut store TerminalThreadMetadataStore) cache_terminal_metadata(row TerminalThreadMetadata) {
	mut found := false
	for index in 0 .. store.terminals.len {
		if store.terminals[index].terminal_id == row.terminal_id {
			store.terminals[index] = row.clone()
			found = true
			break
		}
	}
	if !found { store.terminals << row.clone() }
	add_to_index(mut store.terminals_by_paths, row.folder_paths(), row.terminal_id)
	if meta.paths_copy(row.main_worktree_paths()).len > 0 {
		add_to_index(mut store.terminals_by_main_paths, row.main_worktree_paths(), row.terminal_id)
	}
}

pub fn (mut store TerminalThreadMetadataStore) delete(id TerminalId) {
	if existing := store.entry(id) {
		old := existing.clone()
		remove_from_index(mut store.terminals_by_paths, old.folder_paths(), id)
		if meta.paths_copy(old.main_worktree_paths()).len > 0 {
			remove_from_index(mut store.terminals_by_main_paths, old.main_worktree_paths(), id)
		}
		for index in 0 .. store.terminals.len {
			if store.terminals[index].terminal_id == id {
				store.terminals.delete(index)
				break
			}
		}
	}
	store.queue_operation(delete_operation(id))
	store.notifications++
}

fn (mut store TerminalThreadMetadataStore) queue_operation(operation DbOperation) {
	if store.channel_closed {
		store.errors << 'terminal metadata operation channel is closed'
		return
	}
	store.pending_operations << operation
}

pub fn dedup_db_operations(operations []DbOperation) []DbOperation {
	mut input := operations
	mut seen := []TerminalId{}
	mut result := []DbOperation{}
	for input.len > 0 {
		operation := input.pop()
		id := operation.id()
		if id in seen { continue }
		seen << id
		result << operation
	}
	return result
}

pub fn (mut store TerminalThreadMetadataStore) reload(task meta.SharedTask) {
	reload_metadata_store(mut store, task)
}

fn reload_metadata_store(mut store TerminalThreadMetadataStore, task meta.SharedTask) {
	store.reload_handles.clear()
	store.reload_handles << task.clone()
	store.pending_reload_handles << task.clone()
	store.reload_requests << store.db.list(task.id)
}

pub fn (mut store TerminalThreadMetadataStore) take_reload_request() ?DatabaseTask {
	if store.reload_requests.len == 0 { return none }
	return store.reload_requests.pop_left()
}

pub fn (mut store TerminalThreadMetadataStore) complete_reload(task_id u64, reply &meta.SqlReply, adapters &meta.SiblingAdapters) {
	if reply.status == .pending { return }
	mut rows := []TerminalThreadMetadata{}
	mut succeeded := reply.status == .ready
	if succeeded {
		for row in reply.rows {
			decoded, _ := metadata_column(&row, 0, adapters) or {
				store.errors << 'Failed to fetch terminal thread metadata: ${err}'
				succeeded = false
				break
			}
			rows << decoded
		}
	} else {
		store.errors << 'Failed to fetch terminal thread metadata: ${reply.error}'
	}
	store.loaded = succeeded
	store.terminals.clear()
	store.terminals_by_paths.clear()
	store.terminals_by_main_paths.clear()
	if succeeded {
		for rows.len > 0 { store.cache_terminal_metadata(rows.pop_left()) }
	}
	for index in 0 .. store.pending_reload_handles.len {
		if store.pending_reload_handles[index].id == task_id {
			meta.finish_task(&store.pending_reload_handles[index], .ready)
			store.pending_reload_handles.delete(index)
			break
		}
	}
	store.notifications++
}

pub fn (mut store TerminalThreadMetadataStore) next_db_operation(adapters &meta.SiblingAdapters) ?DatabaseTask {
	if store.worker_active { return none }
	if store.worker_batch.len == 0 {
		mut pending := []DbOperation{}
		for store.pending_operations.len > 0 { pending << store.pending_operations.pop_left() }
		store.worker_batch = dedup_db_operations(pending)
	}
	for store.worker_batch.len > 0 {
		mut operation := store.worker_batch.pop_left()
		request := if operation.kind == .upsert {
			store.db.save(operation.rows.pop(), adapters) or {
				store.errors << err.msg()
				continue
			}
		} else {
			store.db.delete(operation.terminal_id)
		}
		store.worker_active = true
		return request
	}
	return none
}

pub fn (mut store TerminalThreadMetadataStore) complete_db_operation(failure ?string) {
	if message := failure { store.errors << message.clone() }
	store.worker_active = false
}

pub fn (mut store TerminalThreadMetadataStore) close_operation_channel() {
	store.channel_closed = true
}
