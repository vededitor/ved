// SPDX-License-Identifier: GPL-3.0-or-later
module threadmetadatastore

pub enum MigrationKind {
	legacy_metadata
	remote_connections
	thread_ids
}

pub enum MigrationRequestKind {
	wait_native_reload
	wait_legacy_migration
	read_key
	recent_workspaces
	legacy_entries
	database
	reload_store
	write_key
}

pub struct MigrationRequest implements IClone {
pub:
	token    u64
	kind     MigrationRequestKind
	key      string
	value    string
	plan     SqlPlan
	detached bool
}

pub struct MigrationReply implements IClone {
pub:
	token          u64
	kind           MigrationRequestKind
	status         TaskStatus
	error          string
	sql            SqlReply
	key_value      OptionalText
	legacy_entries []LegacyThreadEntry
	workspaces     []RecentWorkspace
}

struct AwaitedRequest {
	token u64
	kind  MigrationRequestKind
}

enum MigrationPhase {
	dependency
	key
	workspaces
	existing
	legacy_entries
	writes
	marker
	complete
}

pub struct MigrationTask implements Owned {
	database     NativeHandle
	store        NativeHandle
	dependencies []NativeHandle
	kind         MigrationKind
mut:
	status      TaskStatus
	error       string
	phase       MigrationPhase
	next_token  u64 = 1
	outbox      []MigrationRequest
	awaited     []AwaitedRequest
	current_db  []DbTask
	existing    []ThreadMetadata
	workspaces  []RecentWorkspace
	saves       []ThreadMetadata
	save_index  int
	changed     bool
	marker_done bool
	reload_done bool
	effects     []Effect
}

pub struct MigrationSet implements Owned {
pub mut:
	legacy MigrationTask
	remote MigrationTask
	ids    MigrationTask
}

// Initialization schedules thread-ID backfill independently. Remote backfill
// waits for successful legacy migration; the latter first awaits native reload.
pub fn init(mut registry GlobalRegistry, entity NativeHandle, database &NativeHandle, native_thread_store NativeHandle, remote_dependencies []NativeHandle, id_dependencies []NativeHandle) MigrationSet {
	init_global(mut registry, entity)
	store := global(registry)
	return MigrationSet{
		legacy: migrate_thread_metadata(database, &store, native_thread_store)
		remote: migrate_thread_remote_connections(database, &store, remote_dependencies)
		ids:    migrate_thread_ids(database, &store, id_dependencies)
	}
}

pub fn migrate_thread_metadata(database &NativeHandle, store &NativeHandle, native_thread_store NativeHandle) MigrationTask {
	mut task := MigrationTask{ database: database.clone(), store: store.clone(), dependencies: [native_thread_store], kind: .legacy_metadata }
	request_migration(mut task, .wait_native_reload, '', '', SqlPlan{}, false)
	return task
}

pub fn migrate_thread_remote_connections(database &NativeHandle, store &NativeHandle, dependencies []NativeHandle) MigrationTask {
	mut task := MigrationTask{ database: database.clone(), store: store.clone(), dependencies: dependencies, kind: .remote_connections }
	request_migration(mut task, .wait_legacy_migration, '', '', SqlPlan{}, false)
	return task
}

pub fn migrate_thread_ids(database &NativeHandle, store &NativeHandle, dependencies []NativeHandle) MigrationTask {
	mut task := MigrationTask{ database: database.clone(), store: store.clone(), dependencies: dependencies, kind: .thread_ids, phase: .key }
	request_migration(mut task, .read_key, thread_id_migration_key, '', SqlPlan{}, false)
	return task
}

fn request_migration(mut task MigrationTask, kind MigrationRequestKind, key string, value string, plan SqlPlan, detached bool) {
	token := task.next_token
	task.next_token++
	task.outbox << MigrationRequest{ token: token, kind: kind, key: key, value: value, plan: plan, detached: detached }
	if !detached { task.awaited << AwaitedRequest{ token: token, kind: kind } }
}

pub fn migration_status(task &MigrationTask) TaskStatus { return task.status }

pub fn migration_error(task &MigrationTask) string { return task.error.clone() }

pub fn take_migration_requests(mut task MigrationTask) []MigrationRequest {
	mut result := []MigrationRequest{}
	for task.outbox.len > 0 { result << task.outbox.pop() }
	result.reverse_in_place()
	return result
}

pub fn take_migration_effects(mut task MigrationTask) []Effect {
	mut result := []Effect{}
	for task.effects.len > 0 { result << task.effects.pop() }
	result.reverse_in_place()
	return result
}

fn fail_migration(mut task MigrationTask, reason string) {
	task.error = reason
	task.status = .failed
	task.current_db = []DbTask{}
	if task.kind != .legacy_metadata {
		task.effects << Effect{ kind: .log_error, message: task.error.clone() }
	}
}

fn start_migration_list(mut task MigrationTask) {
	task.phase = .existing
	task.current_db << db_list(&task.database)
	request_migration(mut task, .database, '', '', db_task_plan(&task.current_db[0]), false)
}

fn migration_key(task &MigrationTask) string {
	return if task.kind == .remote_connections {
		remote_migration_key
	} else {
		thread_id_migration_key
	}
}

pub fn advance_migration(mut task MigrationTask, reply MigrationReply, adapters &SiblingAdapters) ! {
	if task.status != .pending { return error('migration has already completed') }
	mut index := -1
	for i, waiting in task.awaited {
		if waiting.token == reply.token && waiting.kind == reply.kind {
			index = i
			break
		}
	}
	if index < 0 { return error('unexpected migration reply token or kind') }
	if reply.status == .pending { return }
	task.awaited.delete(index)
	if reply.status != .ready {
		fail_migration(mut task, reply.error.clone())
		return
	}
	match reply.kind {
		.wait_native_reload { start_migration_list(mut task) }
		.wait_legacy_migration {
			task.phase = .key
			request_migration(mut task, .read_key, migration_key(task), '', SqlPlan{}, false)
		}
		.read_key {
			if has_text(&reply.key_value) {
				task.status = .ready
				task.phase = .complete
				return
			}
			if task.kind == .remote_connections {
				task.phase = .workspaces
				request_migration(mut task, .recent_workspaces, '', '', SqlPlan{}, false)
			} else {
				start_migration_list(mut task)
			}
		}
		.recent_workspaces {
			task.workspaces = reply.workspaces.clone()
			start_migration_list(mut task)
		}
		.legacy_entries {
			task.saves = plan_legacy_migration(&task.existing, &reply.legacy_entries, thread_id_new)
			if task.saves.len == 0 {
				task.status = .ready
				task.phase = .complete
				return
			}
			task.effects << Effect{ kind: .log_info, message: 'Migrating ${task.saves.len} thread store entries' }
			task.phase = .writes
			next_migration_save(mut task, adapters)
		}
		.database { finish_migration_db(mut task, &reply.sql, adapters) }
		.reload_store {
			task.reload_done = true
			finish_marker_if_ready(mut task)
		}
		.write_key {
			task.marker_done = true
			finish_marker_if_ready(mut task)
		}
	}
}

fn finish_migration_db(mut task MigrationTask, reply &SqlReply, adapters &SiblingAdapters) {
	if task.current_db.len == 0 {
		fail_migration(mut task, 'migration database task is missing')
		return
	}
	mut db_operation := task.current_db.pop()
	resolve_db_task(mut db_operation, reply.clone()) or {
		fail_migration(mut task, err.msg())
		return
	}
	if db_task_status(&db_operation) == .pending {
		task.current_db << db_operation
		request_migration(mut task, .database, '', '', db_task_plan(&task.current_db[0]), false)
		return
	}
	if db_task_status(&db_operation) != .ready {
		fail_migration(mut task, db_task_error(&db_operation))
		return
	}
	if task.phase == .writes {
		task.save_index++
		task.changed = true
		next_migration_save(mut task, adapters)
		return
	}
	rows := db_task_metadata(&db_operation, adapters) or {
		fail_migration(mut task, err.msg())
		return
	}
	if task.kind == .legacy_metadata {
		task.existing = rows
		task.phase = .legacy_entries
		request_migration(mut task, .legacy_entries, '', '', SqlPlan{}, false)
		return
	}
	task.saves = if task.kind == .remote_connections {
		plan_remote_connection_migration(&rows, &task.workspaces)
	} else {
		rows.clone()
	}
	task.phase = .writes
	next_migration_save(mut task, adapters)
}

fn next_migration_save(mut task MigrationTask, adapters &SiblingAdapters) {
	if task.save_index >= task.saves.len {
		finish_migration_writes(mut task)
		return
	}
	db_operation := db_save(&task.database, task.saves[task.save_index].clone(), adapters) or {
		fail_migration(mut task, err.msg())
		return
	}
	task.current_db << db_operation
	request_migration(mut task, .database, '', '', db_task_plan(&task.current_db[0]), false)
}

fn finish_migration_writes(mut task MigrationTask) {
	if task.kind == .legacy_metadata {
		task.effects << Effect{ kind: .log_info, message: 'Finished migrating thread store entries' }
		// Source reload is scheduled, and its result is not awaited.
		request_migration(mut task, .reload_store, '', '', SqlPlan{}, true)
		task.status = .ready
		task.phase = .complete
		return
	}
	task.phase = .marker
	// bool::then_some evaluates store.reload eagerly, even when changed=false.
	// Only the changed=true branch awaits that reload after the marker write.
	request_migration(mut task, .reload_store, '', '', SqlPlan{}, !task.changed)
	request_migration(mut task, .write_key, migration_key(task), '1', SqlPlan{}, false)
}

fn finish_marker_if_ready(mut task MigrationTask) {
	if task.marker_done && (!task.changed || task.reload_done) {
		task.status = .ready
		task.phase = .complete
	}
}

pub fn plan_legacy_migration(existing &[]ThreadMetadata, legacy &[]LegacyThreadEntry, new_id fn () ThreadId) []ThreadMetadata {
	mut existing_sessions := map[string]bool{}
	for row in existing {
		if has_text(&row.session_id) {
			existing_sessions[optional_text_copy(&row.session_id)] = true
		}
	}
	mut result := []ThreadMetadata{}
	for row in legacy {
		if optional_text_copy(&row.session_id) in existing_sessions { continue }
		mut title_value := row.title.clone()
		if optional_text_copy(&title_value).len == 0 || optional_text_copy(&title_value) == default_thread_title {
			title_value = OptionalText{}
		}
		result << ThreadMetadata{ thread_id: new_id(), session_id: row.session_id.clone(), agent_id: some_text(zed_agent_id), title: title_value, updated_at: row.updated_at, created_at: row.created_at, worktree_paths: worktree_paths_from_folder_paths(&row.folder_paths), archived: true }
	}
	mut groups := map[string][]int{}
	for i, row in result {
		if row.worktree_paths.folders.paths.len == 0 { continue }
		key := path_key(&row.worktree_paths.folders)
		mut indices := []int{}
		if key in groups { indices = groups[key].clone() }
		indices << i
		groups[key] = indices
	}
	for key in groups.keys() {
		mut indices := groups[key].clone()
		// Stable descending instant order, retaining input order for timestamp ties.
		for i in 1 .. indices.len {
			mut j := i
			for j > 0 && timestamp_after(result[indices[j]].updated_at, result[indices[j - 1]].updated_at) {
				swap_indices(mut indices, j, j - 1)
				j--
			}
		}
		for i, index in indices {
			if i >= 5 { break }
			result[index].archived = false
		}
	}
	return result
}

pub fn plan_remote_connection_migration(rows &[]ThreadMetadata, workspaces &[]RecentWorkspace) []ThreadMetadata {
	mut local_paths := map[string]bool{}
	for workspace in workspaces {
		if workspace.is_local && workspace.paths.paths.len > 0 {
			local_paths[path_key(&workspace.paths)] = true
		}
	}
	mut remotes := map[string]RemoteConnection{}
	for workspace in workspaces {
		if !has_remote(&workspace.remote) { continue }
		key := path_key(&workspace.paths)
		if key in local_paths || key in remotes { continue }
		remotes[key] = workspace.remote.values[0].clone()
	}
	mut result := []ThreadMetadata{}
	for row in rows {
		if has_remote(&row.remote_connection) { continue }
		folder_key := path_key(&row.worktree_paths.folders)
		main_key := path_key(&row.worktree_paths.mains)
		key := if folder_key in remotes { folder_key.clone() } else { main_key.clone() }
		if key !in remotes { continue }
		mut updated := row.clone()
		updated.remote_connection = some_remote(remotes[key].clone())
		result << updated
	}
	return result
}

// This helper wires the dependency without inventing success. A still-pending
// legacy task leaves remote migration waiting, including all native reload time.
pub fn advance_migration_dependency(mut tasks MigrationSet, adapters &SiblingAdapters) ! {
	if tasks.remote.phase != .dependency || tasks.remote.status != .pending { return }
	if tasks.legacy.status == .pending { return }
	mut token := u64(0)
	for waiting in tasks.remote.awaited {
		if waiting.kind == .wait_legacy_migration { token = waiting.token }
	}
	if token == 0 { return }
	advance_migration(mut tasks.remote, MigrationReply{ token: token, kind: .wait_legacy_migration, status: tasks.legacy.status, error: tasks.legacy.error.clone() }, adapters)!
}
