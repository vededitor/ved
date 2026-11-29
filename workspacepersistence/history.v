// SPDX-License-Identifier: GPL-3.0-or-later
module workspacepersistence

pub enum HistoryKind {
	recent_ungrouped
	recent
	last
	delete_group
	garbage_collect
	last_session
}

pub enum HistoryPhase {
	entries
	metadata
	identity
	deletions
	complete
}

pub struct HistoryTask implements IClone {
pub mut:
	kind               HistoryKind
	phase              HistoryPhase
	lease              OwnedLease
	rows               []RecentWorkspaceRow
	session_rows       []SessionWorkspaceRow
	remote_connections map[u64]RemoteConnectionOptions
	index              int
	path_check         PathCheckTask
	identity_task      IdentityTask
	workspaces         []RecentWorkspace
	session_workspaces []SessionWorkspace
	workspace_ids      []WorkspaceId
	delete_tasks       []TaskHandle
	target             RecentWorkspace
	current_session_id string
	last_session_id    ?string
	window_stack       ?[]u64
	now                UtcTimestamp
	done               bool
	error              ?string
}

fn failed_history(kind HistoryKind, message string) HistoryTask {
	return HistoryTask{ kind: kind, phase: .complete, done: true, error: message }
}

// Rust: persistence.rs:2108
pub fn (db &WorkspaceDb) recent_project_workspaces_ungrouped(fs &FsContext) HistoryTask {
	connections := db.remote_connections() or { return failed_history(.recent_ungrouped, err.msg()) }
	rows := db.recent_workspaces() or { return failed_history(.recent_ungrouped, err.msg()) }
	return HistoryTask{ kind: .recent_ungrouped, rows: rows, remote_connections: connections, lease: fs.lease.clone() }
}

// Rust: persistence.rs:2161
pub fn (db &WorkspaceDb) recent_project_workspaces(fs &FsContext) HistoryTask {
	mut task := db.recent_project_workspaces_ungrouped(fs)
	task.kind = .recent
	return task
}

// Rust: persistence.rs:2170
pub fn (db &WorkspaceDb) delete_recent_workspace_group(target RecentWorkspace, fs &FsContext) HistoryTask {
	connections := db.remote_connections() or { return failed_history(.delete_group, err.msg()) }
	rows := db.recent_workspaces() or { return failed_history(.delete_group, err.msg()) }
	return HistoryTask{ kind: .delete_group, rows: rows, remote_connections: connections, target: target.clone(), lease: fs.lease.clone() }
}

// Rust: persistence.rs:2222
pub fn (db &WorkspaceDb) garbage_collect_workspaces(fs &FsContext, current_session_id string, last_session_id ?string) HistoryTask {
	connections := db.remote_connections() or { return failed_history(.garbage_collect, err.msg()) }
	now := utc_now()
	rows := db.recent_workspaces() or { return failed_history(.garbage_collect, err.msg()) }
	return HistoryTask{ kind: .garbage_collect, rows: rows, remote_connections: connections, lease: fs.lease.clone(), current_session_id: current_session_id, last_session_id: last_session_id, now: now }
}

// Rust: persistence.rs:2278
pub fn (db &WorkspaceDb) last_workspace(fs &FsContext) HistoryTask {
	mut task := db.recent_project_workspaces(fs)
	task.kind = .last
	return task
}

// Rust: persistence.rs:2282
pub fn (db &WorkspaceDb) last_session_workspace_locations(last_session_id string, window_stack ?[]u64, fs &FsContext) HistoryTask {
	rows := db.session_workspaces(last_session_id) or { return failed_history(.last_session, err.msg()) }
	return HistoryTask{ kind: .last_session, session_rows: rows, window_stack: window_stack, lease: fs.lease.clone() }
}

// Implements every original await/loop continuation. Calls that do not await
// are processed in the same pass; an uncompleted native request stays pending.
pub fn (mut task HistoryTask) advance(mut db WorkspaceDb, mut fs FsContext) {
	if task.done { return }
	for {
		match task.phase {
			.entries {
				count := if task.kind == .last_session {
					task.session_rows.len
				} else {
					task.rows.len
				}
				if task.index == count {
					task.finish_entries(mut db)
					continue
				}
				if task.kind == .last_session {
					task.advance_session_entry(mut db, mut fs)
				} else {
					task.advance_recent_entry(mut fs)
				}
				if task.done { return }
			}
			.metadata {
				task.path_check.advance(mut fs)
				if !task.path_check.done { return }
				if failure := task.path_check.error {
					task.fail(failure)
					return
				}
				valid := task.path_check.result
				match task.kind {
					.recent_ungrouped, .recent, .last {
						if valid {
							row := task.rows[task.index].clone()
							task.identity_task = local_workspace_identity(row.paths, row.identity_paths, mut fs)
							task.phase = .identity
						} else {
							task.next_entry()
						}
					}
					.garbage_collect {
						row := task.rows[task.index].clone()
						if !valid && row.timestamp.at_least_seconds_before(task.now, i64(7 * 24 * 60 * 60)) {
							task.workspace_ids << row.id
						}
						task.next_entry()
					}
					.last_session {
						if valid {
							row := task.session_rows[task.index].clone()
							task.session_workspaces << SessionWorkspace{ workspace_id: row.id, paths: row.paths, window_id: row.window_id }
						}
						task.next_entry()
					}
					.delete_group {
						task.fail('Unexpected metadata stage for deleting a recent workspace group')
						return
					}
				}
			}
			.identity {
				task.identity_task.advance(mut fs)
				if !task.identity_task.done { return }
				if failure := task.identity_task.error {
					task.fail(failure)
					return
				}
				identity := task.identity_task.result or {
					task.fail('Local workspace identity did not produce its fallback')
					return
				}
				row := task.rows[task.index].clone()
				if task.kind == .delete_group {
					if identity.same_paths(task.target.identity_paths.clone()) {
						task.workspace_ids << row.id
					}
				} else {
					task.workspaces << RecentWorkspace{ workspace_id: row.id, paths: row.paths, identity_paths: identity, path_style: row.path_style, timestamp: row.timestamp }
				}
				task.next_entry()
			}
			.deletions {
				for handle in task.delete_tasks {
					result := db.task_result(handle) or { return }
					if !result.done { return }
					// Source join_all ignores each individual delete Result.
				}
				task.finish()
				return
			}
			.complete { return }
		}
	}
}

fn (mut task HistoryTask) advance_recent_entry(mut fs FsContext) {
	row := task.rows[task.index].clone()
	match task.kind {
		.recent_ungrouped, .recent, .last {
			if remote_id := row.remote_connection_id {
				if options := task.remote_connections[remote_id] {
					task.workspaces << RecentWorkspace{ workspace_id: row.id, location: SerializedWorkspaceLocation{ remote: options.clone() }, paths: row.paths.clone(), identity_paths: row.identity_paths or { row.paths.clone() }, path_style: row.path_style, timestamp: row.timestamp }
				}
				task.next_entry()
				return
			}
			if row.paths.is_empty() || contains_wsl_path(row.paths.clone()) {
				task.next_entry()
				return
			}
			task.path_check = all_paths_exist_with_a_directory(row.paths.paths.clone(), mut fs)
			task.phase = .metadata
		}
		.delete_group {
			target_identity := location_identity(task.target.location.clone())
			if remote_id := row.remote_connection_id {
				if options := task.remote_connections[remote_id] {
					remote_identity := ?RemoteConnectionIdentity(options.identity())
					identity_paths := row.identity_paths or { row.paths.clone() }
					if same_identity(remote_identity, target_identity) && identity_paths.same_paths(task.target.identity_paths.clone()) {
						task.workspace_ids << row.id
					}
				}
				task.next_entry()
				return
			}
			if target_identity != none {
				task.next_entry()
				return
			}
			task.identity_task = local_workspace_identity(row.paths, row.identity_paths, mut fs)
			task.phase = .identity
		}
		.garbage_collect {
			if session := row.session_id {
				if session == task.current_session_id || task.last_session_id == ?string(session) {
					task.next_entry()
					return
				}
			}
			if remote_id := row.remote_connection_id {
				if remote_id !in task.remote_connections { task.workspace_ids << row.id }
				task.next_entry()
				return
			}
			// WSL paths are rejected without touching metadata, avoiding VM startup.
			if contains_wsl_path(row.paths.clone()) {
				task.workspace_ids << row.id
				task.next_entry()
				return
			}
			task.path_check = all_paths_exist_with_a_directory(row.paths.paths.clone(), mut fs)
			task.phase = .metadata
		}
		.last_session { task.fail('Unexpected recent-workspace entry for session restore') }
	}
}

fn (mut task HistoryTask) advance_session_entry(mut db WorkspaceDb, mut fs FsContext) {
	row := task.session_rows[task.index].clone()
	if remote_id := row.remote_connection_id {
		options := db.remote_connection(remote_id) or {
			task.fail(err.msg())
			return
		}
		task.session_workspaces << SessionWorkspace{ workspace_id: row.id, location: SerializedWorkspaceLocation{ remote: options }, paths: row.paths, window_id: row.window_id }
		task.next_entry()
		return
	}
	if row.paths.is_empty() {
		task.session_workspaces << SessionWorkspace{ workspace_id: row.id, paths: row.paths, window_id: row.window_id }
		task.next_entry()
		return
	}
	task.path_check = all_paths_exist_with_a_directory(row.paths.paths.clone(), mut fs)
	task.phase = .metadata
}

fn (mut task HistoryTask) next_entry() {
	task.index++
	task.phase = .entries
}

fn (mut task HistoryTask) fail(message string) {
	task.error = message
	task.finish()
}

fn (mut task HistoryTask) finish() {
	task.phase = .complete
	task.done = true
	task.lease = OwnedLease{}
}

struct OrderedSession implements IClone {
	session        SessionWorkspace
	key            u64
	original_index int
}

fn (mut task HistoryTask) finish_entries(mut db WorkspaceDb) {
	match task.kind {
		.delete_group, .garbage_collect {
			// All deletes are enqueued before awaiting any, matching join_all.
			for id in task.workspace_ids { task.delete_tasks << db.delete_workspace_by_id(id) }
			task.phase = .deletions
		}
		.recent, .last {
			task.workspaces = dedupe_recent_workspaces(task.workspaces.clone())
			if task.kind == .last && task.workspaces.len > 1 {
				task.workspaces = [task.workspaces[0].clone()]
			}
			task.finish()
		}
		.last_session {
			if stack := task.window_stack {
				mut ordered := []OrderedSession{}
				for index, session in task.session_workspaces {
					mut key := u64(18446744073709551615)
					if id := session.window_id {
						for position, window in stack {
							if id == window {
								key = u64(position)
								break
							}
						}
					}
					ordered << OrderedSession{ session: session.clone(), key: key, original_index: index }
				}
				ordered.sort_with_compare(fn (a &OrderedSession, b &OrderedSession) int {
					if a.key != b.key { return if a.key < b.key { -1 } else { 1 } }
					return a.original_index - b.original_index
				})
				task.session_workspaces = ordered.map(it.session.clone())
			}
			task.finish()
		}
		.recent_ungrouped { task.finish() }
	}
}

pub fn (mut task HistoryTask) cancel(mut fs FsContext) {
	task.path_check.cancel(mut fs)
	task.identity_task.cancel(mut fs)
	// Writes already queued on the database remain owned by its FIFO.
	task.finish()
}

// Rust: persistence.rs:2900
pub fn (workspace &RecentWorkspace) project_group_key() ProjectGroupKey {
	return ProjectGroupKey{ host: workspace.location.remote, paths: workspace.identity_paths.clone() }
}

// Rust: persistence.rs:2908
pub fn (workspace &RecentWorkspace) effective_path_style() PathStyle {
	if workspace.location.remote == none { return local_path_style() }
	return workspace.path_style or { local_path_style() }
}

fn encoded_part(value ?string) string {
	if text := value { return '${text.len}:${text}' }
	return '-:'
}

fn remote_identity_key(identity ?RemoteConnectionIdentity) string {
	columns := remote_identity_columns(identity)
	mut port := ?string(none)
	if value := columns.port { port = value.str() }
	return encoded_part(columns.kind) + encoded_part(columns.host) + encoded_part(columns.user) + encoded_part(port)
}

fn workspace_identity_key(workspace &RecentWorkspace) string {
	mut key := remote_identity_key(location_identity(workspace.location.clone()))
	for path in workspace.identity_paths.paths {
		key += encoded_part(native_path_identity_key(path))
	}
	return key
}

// Rust: persistence.rs:2970
pub fn dedupe_recent_workspaces(workspaces []RecentWorkspace) []RecentWorkspace {
	mut indices := map[string]int{}
	mut result := []RecentWorkspace{}
	for workspace in workspaces {
		key := workspace_identity_key(workspace)
		if index := indices[key] {
			if workspace.timestamp.is_after(result[index].timestamp) {
				result[index] = workspace.clone()
			}
		} else {
			indices[key] = result.len
			result << workspace.clone()
		}
	}
	return result
}
