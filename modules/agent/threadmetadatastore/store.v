// SPDX-License-Identifier: GPL-3.0-or-later
module threadmetadatastore

struct ReloadJob implements Owned {
	task WeakTask
mut:
	db_task DbTask
}

pub struct ArchiveOperation implements IClone {
pub:
	task          NativeHandle
	cancel_sender NativeHandle
}

pub struct ThreadMetadataStore implements Owned {
	db                 NativeHandle
	entity             WeakHandle
	db_operations_task NativeHandle
mut:
	threads                    map[string]ThreadMetadata
	threads_by_paths           map[string]map[string]bool
	threads_by_main_paths      map[string]map[string]bool
	threads_by_session         map[string]ThreadId
	reload_handles             []SharedTask
	reload_jobs                []ReloadJob
	loaded                     bool
	conversation_subscriptions map[u64]NativeHandle
	pending_thread_ops         []DbOperation
	channel_closed             bool
	in_flight_archives         map[string]ArchiveOperation
	worker_batch               []DbOperation
	worker_current             []DbTask
	effects                    []Effect
}

// GPUI keeps the strong entity; this state only keeps its weak callback target.
// The operation task and connection are captured owners and live with the store.
pub fn new_store(database NativeHandle, entity &NativeHandle, operations_task NativeHandle, initial_reload SharedTask) ThreadMetadataStore {
	mut store := ThreadMetadataStore{ db: database, entity: downgrade(entity), db_operations_task: operations_task }
	store.effects << Effect{ kind: .observe_new_conversations }
	schedule_reload(mut store, initial_reload)
	return store
}

pub struct GlobalRegistry implements Owned {
pub mut:
	// The source checks Global<ThreadMetadataStore> but stores the separate
	// GlobalThreadMetadataStore wrapper. These are distinct native type keys.
	has_native_store_type_global bool
mut:
	stores []NativeHandle
}

pub fn init_global(mut registry GlobalRegistry, entity NativeHandle) {
	if registry.has_native_store_type_global { return }
	registry.stores = []NativeHandle{}
	registry.stores << entity
}

pub fn try_global(registry &GlobalRegistry) []NativeHandle { return registry.stores.clone() }

pub fn global(registry &GlobalRegistry) NativeHandle {
	if registry.stores.len == 0 { panic('ThreadMetadataStore global is not initialized') }
	return registry.stores[0].clone()
}

pub fn is_empty(store &ThreadMetadataStore) bool { return store.threads.len == 0 }

pub fn entry_ids(store &ThreadMetadataStore) []ThreadId {
	mut ids := []ThreadId{}
	for _, metadata in store.threads { ids << metadata.thread_id }
	return ids
}

pub fn entry(store &ThreadMetadataStore, id ThreadId) []ThreadMetadata {
	key := thread_id_to_key_string(id)
	if key !in store.threads { return []ThreadMetadata{} }
	return [store.threads[key].clone()]
}

pub fn entry_by_session(store &ThreadMetadataStore, session &string) []ThreadMetadata {
	if *session !in store.threads_by_session { return []ThreadMetadata{} }
	return entry(store, store.threads_by_session[*session])
}

pub fn entries(store &ThreadMetadataStore) []ThreadMetadata {
	mut result := []ThreadMetadata{}
	for key in store.threads.keys() { result << store.threads[key].clone() }
	return result
}

// Empty storage denotes Task::ready(()), and therefore polls ready immediately.
pub fn reload_task(store &ThreadMetadataStore) []SharedTask { return store.reload_handles.clone() }

pub fn is_loaded(store &ThreadMetadataStore) bool { return store.loaded }

pub fn archived_entries(store &ThreadMetadataStore) []ThreadMetadata {
	mut result := []ThreadMetadata{}
	for _, metadata in store.threads { if metadata.archived { result << metadata.clone() } }
	return result
}

fn indexed_entries(store &ThreadMetadataStore, index &map[string]map[string]bool, paths &PathList, remote &OptionalRemote) []ThreadMetadata {
	key := path_key(paths)
	if key !in index { return []ThreadMetadata{} }
	ids := index[key].clone()
	mut result := []ThreadMetadata{}
	for id in ids.keys() {
		if id !in store.threads { continue }
		metadata := store.threads[id].clone()
		if !metadata.archived && matches_remote_connection(&metadata, remote) {
			result << metadata.clone()
		}
	}
	return result
}

pub fn entries_for_path(store &ThreadMetadataStore, paths &PathList, remote &OptionalRemote) []ThreadMetadata {
	return indexed_entries(store, &store.threads_by_paths, paths, remote)
}

pub fn entries_for_main_worktree_path(store &ThreadMetadataStore, paths &PathList, remote &OptionalRemote) []ThreadMetadata {
	return indexed_entries(store, &store.threads_by_main_paths, paths, remote)
}

pub fn reload(mut store ThreadMetadataStore, task SharedTask) SharedTask {
	store.reload_handles = []SharedTask{}
	store.reload_jobs << ReloadJob{ task: weak_task(&task), db_task: db_list(&store.db) }
	store.reload_handles << task.clone()
	return task
}

// Rust `let _ = reload(...)` immediately drops its returned Shared handle.
// Name and explicitly drop it because discarded owning returns are not cleaned
// reliably by the pinned compiler.
pub fn schedule_reload(mut store ThreadMetadataStore, task SharedTask) {
	returned := reload(mut store, task)
	drop_owned(returned)
}

pub fn reload_requests(store &ThreadMetadataStore) map[u64]SqlPlan {
	mut result := map[u64]SqlPlan{}
	for job in store.reload_jobs {
		if weak_alive(&job.task.resource) { result[job.task.id] = db_task_plan(&job.db_task) }
	}
	return result
}

fn take_reload_job(mut store ThreadMetadataStore, index int) ReloadJob {
	mut tail := []ReloadJob{}
	for store.reload_jobs.len > index + 1 { tail << store.reload_jobs.pop() }
	job := store.reload_jobs.pop()
	for tail.len > 0 { store.reload_jobs << tail.pop() }
	return job
}

pub fn complete_reload(mut store ThreadMetadataStore, task_id u64, reply SqlReply, adapters &SiblingAdapters) ! {
	mut index := -1
	for i, job in store.reload_jobs {
		if job.task.id == task_id {
			index = i
			break
		}
	}
	if index < 0 { return error('unknown reload task') }
	mut job := take_reload_job(mut store, index)
	if !weak_alive(&job.task.resource) { return }
	if !weak_alive(&store.entity) {
		finish_weak_task(&job.task, .ready)
		return
	}
	resolve_db_task(mut job.db_task, reply)!
	if db_task_status(&job.db_task) == .pending {
		store.reload_jobs << job
		return
	}
	rows := db_task_metadata(&job.db_task, adapters) or {
		store.effects << Effect{ kind: .log_error, message: 'Failed to fetch sidebar metadata: ${err.msg()}' }
		finish_weak_task(&job.task, .ready)
		return
	}
	store.threads.clear()
	store.threads_by_paths.clear()
	store.threads_by_main_paths.clear()
	store.threads_by_session.clear()
	for row in rows { cache_thread_metadata(mut store, row.clone()) }
	store.loaded = true
	notify(mut store)
	finish_weak_task(&job.task, .ready)
}

fn notify(mut store ThreadMetadataStore) { store.effects << Effect{ kind: .notify } }

pub fn take_effects(mut store ThreadMetadataStore) []Effect {
	mut result := []Effect{}
	for store.effects.len > 0 { result << store.effects.pop() }
	result.reverse_in_place()
	return result
}

fn index_add(mut index map[string]map[string]bool, key string, id &string) {
	mut ids := map[string]bool{}
	if key in index { ids = index[key].clone() }
	ids[*id] = true
	index[key] = ids
}

fn index_remove(mut index map[string]map[string]bool, key string, id &string) {
	if key !in index { return }
	mut ids := index[key].clone()
	ids.delete(*id)
	// Empty index entries remain, matching HashSet::remove in the source.
	index[key] = ids
}

pub fn cache_thread_metadata(mut store ThreadMetadataStore, metadata ThreadMetadata) {
	id := thread_id_to_key_string(metadata.thread_id)
	if has_text(&metadata.session_id) {
		store.threads_by_session[optional_text_copy(&metadata.session_id)] = metadata.thread_id
	}
	store.threads[id] = metadata.clone()
	index_add(mut store.threads_by_paths, path_key(&metadata.worktree_paths.folders), &id)
	if metadata.worktree_paths.mains.paths.len > 0 {
		index_add(mut store.threads_by_main_paths, path_key(&metadata.worktree_paths.mains), &id)
	}
}

fn send_operation(mut store ThreadMetadataStore, operation DbOperation) {
	if store.channel_closed {
		store.effects << Effect{ kind: .log_error, message: 'sending into a closed channel' }
		return
	}
	store.pending_thread_ops << operation
}

pub fn save_internal(mut store ThreadMetadataStore, metadata ThreadMetadata) {
	id := thread_id_to_key_string(metadata.thread_id)
	previous := entry(store, metadata.thread_id)
	for old in previous {
		if !path_list_equal(&old.worktree_paths.folders, &metadata.worktree_paths.folders) {
			index_remove(mut store.threads_by_paths, path_key(&old.worktree_paths.folders), &id)
		}
		if !path_list_equal(&old.worktree_paths.mains, &metadata.worktree_paths.mains) && old.worktree_paths.mains.paths.len > 0 {
			index_remove(mut store.threads_by_main_paths, path_key(&old.worktree_paths.mains), &id)
		}
	}
	drop_owned(previous)
	// Existing session aliases are intentionally left until deletion or reload.
	cache_thread_metadata(mut store, metadata.clone())
	send_operation(mut store, upsert_operation(metadata))
}

pub fn save_all(mut store ThreadMetadataStore, rows []ThreadMetadata) {
	for row in rows { save_internal(mut store, row.clone()) }
	notify(mut store)
}

pub fn save(mut store ThreadMetadataStore, metadata ThreadMetadata) {
	save_internal(mut store, metadata)
	notify(mut store)
}

pub fn set_title_override(mut store ThreadMetadataStore, id ThreadId, title_value string) {
	mut snapshots := entry(store, id)
	if snapshots.len == 0 { return }
	mut row := snapshots.pop()
	if text_is(&row.title_override, &title_value) { return }
	row.title_override = some_text(title_value)
	save(mut store, row)
}

pub fn set_generated_title(mut store ThreadMetadataStore, id ThreadId, title_value string) {
	mut snapshots := entry(store, id)
	if snapshots.len == 0 { return }
	mut row := snapshots.pop()
	if text_is(&row.title, &title_value) && !has_text(&row.title_override) { return }
	row.title = some_text(title_value)
	row.title_override = OptionalText{}
	save(mut store, row)
}

pub fn update_working_directories(mut store ThreadMetadataStore, id ThreadId, work_dirs PathList) {
	mut snapshots := entry(store, id)
	if snapshots.len == 0 { return }
	mut row := snapshots.pop()
	assert !row.archived
	mut paths := worktree_paths_from_lists(row.worktree_paths.mains.clone(), work_dirs.clone()) or { worktree_paths_from_folder_paths(&work_dirs) }
	with_delta_clones(mut paths, row.worktree_paths.delta_clones.clone())
	row.worktree_paths = paths
	save(mut store, row)
}

pub fn update_worktree_paths(mut store ThreadMetadataStore, ids &[]ThreadId, paths WorktreePaths) {
	mut changed := false
	for id in ids {
		mut snapshots := entry(store, id)
		if snapshots.len == 0 { continue }
		mut row := snapshots.pop()
		if row.archived || worktree_paths_equal(&row.worktree_paths, &paths) { continue }
		row.worktree_paths = paths.clone()
		save_internal(mut store, row)
		changed = true
	}
	if changed { notify(mut store) }
}

pub fn update_interacted_at(mut store ThreadMetadataStore, id ThreadId, at Timestamp) {
	mut snapshots := entry(store, id)
	if snapshots.len == 0 { return }
	mut row := snapshots.pop()
	row.interacted_at = at
	save(mut store, row)
}

pub fn update_archived(mut store ThreadMetadataStore, id ThreadId, archived bool) {
	mut snapshots := entry(store, id)
	if snapshots.len == 0 { return }
	mut row := snapshots.pop()
	row.archived = archived
	save(mut store, row)
}

pub fn archive(mut store ThreadMetadataStore, id ThreadId, operation []ArchiveOperation) ! {
	if operation.len > 1 {
		drop_owned(operation)
		return error('archive operation requires zero or one task/sender pair')
	}
	update_archived(mut store, id, true)
	if operation.len == 1 {
		store.in_flight_archives[thread_id_to_key_string(id)] = operation[0].clone()
	}
	store.effects << Effect{ kind: .thread_archived, thread_id: id }
	drop_owned(operation)
}

pub fn unarchive(mut store ThreadMetadataStore, id ThreadId) {
	update_archived(mut store, id, false)
	// Dropping the task and its cancel sender cancels the background operation.
	store.in_flight_archives.delete(thread_id_to_key_string(id))
}

pub fn cleanup_completed_archive(mut store ThreadMetadataStore, id ThreadId) {
	store.in_flight_archives.delete(thread_id_to_key_string(id))
}

pub fn path_is_referenced_by_unarchived_threads_matching(store &ThreadMetadataStore, excluded ?ThreadId, path &string, remote &OptionalRemote, matches fn (&ThreadMetadata) bool) bool {
	for _, row in store.threads {
		if id := excluded {
			if id == row.thread_id { continue }
		}
		if !row.archived && matches_remote_connection(&row, remote) && references_folder_path(&row, path) && matches(&row) {
			return true
		}
	}
	return false
}

pub struct PathReplacement implements IClone {
pub:
	old_path string
	new_path string
}

fn restore_paths(mut store ThreadMetadataStore, id ThreadId, replacements &[]PathReplacement, replace_all bool) {
	mut snapshots := entry(store, id)
	if snapshots.len == 0 { return }
	mut row := snapshots.pop()
	mut folders := paths_copy(&row.worktree_paths.folders)
	for replacement in replacements {
		for i, path in folders {
			if row.worktree_paths.folders.adapters.compare(&path, &replacement.old_path) == 0 {
				folders[i] = replacement.new_path.clone()
				if !replace_all { break }
			}
		}
	}
	new_folders := path_list_with_adapters(folders, row.worktree_paths.folders.adapters)
	mut paths := worktree_paths_from_lists(row.worktree_paths.mains.clone(), new_folders.clone()) or { worktree_paths_from_folder_paths(&new_folders) }
	with_delta_clones(mut paths, row.worktree_paths.delta_clones.clone())
	row.worktree_paths = paths
	save(mut store, row)
}

pub fn update_restored_worktree_paths(mut store ThreadMetadataStore, id ThreadId, replacements &[]PathReplacement) {
	restore_paths(mut store, id, replacements, false)
}

pub fn complete_worktree_restore(mut store ThreadMetadataStore, id ThreadId, replacements &[]PathReplacement) {
	restore_paths(mut store, id, replacements, true)
}

pub fn change_worktree_paths(mut store ThreadMetadataStore, current &PathList, remote &OptionalRemote, mutate fn (mut WorktreePaths)) {
	matching := entries_for_path(store, current, remote)
	mut ids := []ThreadId{}
	for row in matching { ids << row.thread_id }
	mutate_thread_paths(mut store, &ids, mutate)
}

pub fn mutate_thread_paths(mut store ThreadMetadataStore, ids &[]ThreadId, mutate fn (mut WorktreePaths)) {
	if ids.len == 0 { return }
	mut changed := false
	for id in ids {
		mut snapshots := entry(store, id)
		if snapshots.len == 0 { continue }
		mut row := snapshots.pop()
		mut paths := row.worktree_paths.clone()
		mutate(mut paths)
		if worktree_paths_equal(&paths, &row.worktree_paths) { continue }
		changed = true
		key := thread_id_to_key_string(id)
		index_remove(mut store.threads_by_main_paths, path_key(&row.worktree_paths.mains), &key)
		index_remove(mut store.threads_by_paths, path_key(&row.worktree_paths.folders), &key)
		row.worktree_paths = paths
		// This source path adds even an empty main list to the index.
		index_add(mut store.threads_by_main_paths, path_key(&row.worktree_paths.mains), &key)
		index_add(mut store.threads_by_paths, path_key(&row.worktree_paths.folders), &key)
		store.threads[key] = row.clone()
		send_operation(mut store, upsert_operation(row))
	}
	if changed { notify(mut store) }
}

pub fn delete(mut store ThreadMetadataStore, id ThreadId) {
	key := thread_id_to_key_string(id)
	for row in entry(store, id) {
		if has_text(&row.session_id) {
			store.threads_by_session.delete(optional_text_copy(&row.session_id))
		}
		index_remove(mut store.threads_by_paths, path_key(&row.worktree_paths.folders), &key)
		if row.worktree_paths.mains.paths.len > 0 {
			index_remove(mut store.threads_by_main_paths, path_key(&row.worktree_paths.mains), &key)
		}
	}
	store.threads.delete(key)
	send_operation(mut store, delete_operation(id))
	store.effects << Effect{ kind: .delete_draft_prompt, thread_id: id }
	notify(mut store)
}

pub fn unarchived_draft_ids_matching(store &ThreadMetadataStore, matches fn (&ThreadMetadata) bool) []ThreadId {
	mut ids := []ThreadId{}
	for _, row in store.threads {
		if is_draft(&row) && !row.archived && matches(&row) { ids << row.thread_id }
	}
	return ids
}

pub fn delete_all(mut store ThreadMetadataStore, ids []ThreadId) {
	for id in ids { delete(mut store, id) }
}

pub fn dedup_db_operations(operations []DbOperation) []DbOperation {
	mut seen := map[string]bool{}
	mut result := []DbOperation{}
	for i := operations.len - 1; i >= 0; i-- {
		key := thread_id_to_key_string(db_operation_id(&operations[i]))
		if key in seen { continue }
		seen[key] = true
		result << operations[i].clone()
	}
	// Rust HashMap::into_values leaves cross-thread iteration order unspecified.
	drop_owned(operations)
	drop_owned(seen)
	return result
}

pub fn close_operation_channel(mut store ThreadMetadataStore) { store.channel_closed = true }

pub fn worker_requests(mut store ThreadMetadataStore, adapters &SiblingAdapters) []SqlPlan {
	if store.worker_current.len > 0 { return [db_task_plan(&store.worker_current[0])] }
	if store.worker_batch.len == 0 {
		mut queued := []DbOperation{}
		for store.pending_thread_ops.len > 0 { queued << store.pending_thread_ops.pop() }
		queued.reverse_in_place()
		store.worker_batch = dedup_db_operations(queued)
		store.worker_batch.reverse_in_place()
	}
	for store.worker_batch.len > 0 {
		operation := store.worker_batch.pop()
		if operation.kind == .delete {
			store.worker_current << db_delete(&store.db, operation.thread_id)
		} else {
			if operation.metadata.len != 1 {
				store.effects << Effect{ kind: .log_error, message: 'invalid upsert payload' }
				continue
			}
			task := db_save(&store.db, operation.metadata[0].clone(), adapters) or {
				store.effects << Effect{ kind: .log_error, message: err.msg() }
				continue
			}
			store.worker_current << task
		}
		return [db_task_plan(&store.worker_current[0])]
	}
	return []SqlPlan{}
}

pub fn complete_worker_operation(mut store ThreadMetadataStore, reply SqlReply) ! {
	if store.worker_current.len == 0 { return error('no database worker operation is pending') }
	mut task := store.worker_current.pop()
	resolve_db_task(mut task, reply)!
	if db_task_status(&task) == .pending {
		store.worker_current << task
		return
	}
	if db_task_status(&task) != .ready {
		store.effects << Effect{ kind: .log_error, message: db_task_error(&task) }
	}
	// Failure is logged and the next operation remains runnable.
}

pub fn observe_conversation(mut store ThreadMetadataStore, entity_id u64, subscription NativeHandle) {
	if !weak_alive(&store.entity) { return }
	store.conversation_subscriptions[entity_id] = subscription
}

pub fn release_conversation(mut store ThreadMetadataStore, entity_id u64) {
	if !weak_alive(&store.entity) { return }
	store.conversation_subscriptions.delete(entity_id)
}

pub fn handle_conversation_event(mut store ThreadMetadataStore, view &ConversationSnapshot) {
	if !view.root_present || view.via_collab { return }
	mut existing := entry(store, view.thread_id)
	mut row := ThreadMetadata{ thread_id: view.thread_id, created_at: view.now, interacted_at: view.now }
	mut was_draft := true
	mut existed := false
	if existing.len > 0 {
		row = existing.pop()
		was_draft = is_draft(&row)
		existed = true
	}
	row.session_id = if view.is_draft { OptionalText{} } else { view.session_id.clone() }
	row.agent_id = view.agent_id.clone()
	row.title = view.title.clone()
	row.updated_at = view.now
	if row.created_at == none { row.created_at = view.now }
	// Existing None interacted_at remains None; only a new entry gets now.
	if !existed || !row.archived {
		row.worktree_paths = view.worktree_paths.clone()
		row.remote_connection = view.remote_connection.clone()
	}
	if !existed { row.archived = row.worktree_paths.folders.paths.len == 0 }
	if was_draft && !view.is_draft {
		store.effects << Effect{ kind: .delete_draft_prompt, thread_id: view.thread_id }
	}
	save(mut store, row)
}

pub fn create_archived_worktree(store &ThreadMetadataStore, worktree_path string, main_repo_path string, branch_name OptionalText, staged_commit_hash string, unstaged_commit_hash string, original_commit_hash string) DbTask {
	return db_create_archived_worktree(&store.db, worktree_path, main_repo_path, branch_name, staged_commit_hash, unstaged_commit_hash, original_commit_hash)
}

pub fn link_thread_to_archived_worktree(store &ThreadMetadataStore, id ThreadId, archived_id i64) DbTask {
	return db_link_thread_to_archived_worktree(&store.db, id, archived_id)
}

pub fn get_archived_worktrees_for_thread(store &ThreadMetadataStore, id ThreadId) DbTask {
	return db_get_archived_worktrees_for_thread(&store.db, id)
}

pub fn delete_archived_worktree(store &ThreadMetadataStore, id i64) DbTask {
	return db_delete_archived_worktree(&store.db, id)
}

pub fn unlink_thread_from_all_archived_worktrees(store &ThreadMetadataStore, id ThreadId) DbTask {
	return db_unlink_thread_from_all_archived_worktrees(&store.db, id)
}

pub fn is_archived_worktree_referenced(store &ThreadMetadataStore, id i64) DbTask {
	return db_is_archived_worktree_referenced(&store.db, id)
}

pub fn get_all_archived_branch_names(store &ThreadMetadataStore) DbTask {
	return db_get_all_archived_branch_names(&store.db)
}
