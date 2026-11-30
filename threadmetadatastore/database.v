// SPDX-License-Identifier: GPL-3.0-or-later
module threadmetadatastore

pub enum SqlKind {
	null
	text
	integer
	blob
}

pub struct SqlValue implements IClone {
pub:
	kind    SqlKind
	text    string
	integer i64
	bytes   []u8
}

pub fn sql_text(value string) SqlValue { return SqlValue{ kind: .text, text: value } }

pub fn sql_integer(value i64) SqlValue { return SqlValue{ kind: .integer, integer: value } }

pub fn sql_blob(value []u8) SqlValue { return SqlValue{ kind: .blob, bytes: value } }

pub fn sql_optional_text(value &OptionalText) SqlValue {
	if !has_text(value) { return SqlValue{} }
	return sql_text(optional_text_copy(value))
}

fn sql_optional_timestamp(value ?Timestamp) SqlValue {
	if present := value { return sql_text(timestamp_rfc3339(present)) }
	return SqlValue{}
}

pub struct SqlRow implements IClone {
pub:
	values []SqlValue
}

pub struct SqlStatement implements IClone {
pub mut:
	sql      string
	bindings []SqlValue
}

pub enum DbOutput {
	unit
	ids
	metadata
	integer
	archived
	boolean
	branches
}

pub struct SqlPlan implements IClone {
pub:
	statements       []SqlStatement
	write            bool
	output           DbOutput
	prepare_fallback string
}

pub enum SqlFailurePhase {
	none
	prepare
	bind
	execute
	decode
}

pub struct SqlReply implements IClone {
pub:
	status          TaskStatus
	rows            []SqlRow
	error           string
	failure_phase   SqlFailurePhase
	statement_index int
}

// ThreadSafeConnection::write supplies one native connection/serialization scope
// for every statement in a plan. A plan does not silently imply SQL rollback.
// The host executes in order, stops on the first error and returns its phase.
pub struct DbTask implements Owned {
	database NativeHandle
mut:
	plan          SqlPlan
	status        TaskStatus
	rows          []SqlRow
	error         string
	fallback_used bool
}

fn db_task(database &NativeHandle, plan SqlPlan) DbTask {
	return DbTask{ database: database.clone(), plan: plan }
}

pub fn db_task_plan(task &DbTask) SqlPlan { return task.plan.clone() }

pub fn db_task_status(task &DbTask) TaskStatus { return task.status }

pub fn db_task_error(task &DbTask) string { return task.error.clone() }

pub fn resolve_db_task(mut task DbTask, reply SqlReply) ! {
	if task.status != .pending { return error('database task already completed') }
	if reply.status == .pending { return }
	if reply.status == .failed && reply.failure_phase == .prepare && !task.fallback_used && task.plan.prepare_fallback.len > 0 {
		task.plan = SqlPlan{ statements: [SqlStatement{ sql: task.plan.prepare_fallback.clone() }], output: .metadata }
		task.fallback_used = true
		return
	}
	task.status = reply.status
	task.error = reply.error.clone()
	task.rows = reply.rows.clone()
}

fn ensure_db_ready(task &DbTask) ! {
	match task.status {
		.ready {}
		.pending { return error('database operation is pending') }
		.cancelled { return error('database operation was cancelled') }
		.failed { return error(task.error) }
	}
}

pub struct SiblingAdapters {
pub:
	path_adapters PathAdapters
	decode_remote fn (string) !RemoteConnection  = missing_remote_decoder
	encode_remote fn (&RemoteConnection) !string = missing_remote_encoder
}

fn missing_remote_decoder(_ string) !RemoteConnection {
	return error('missing remote::RemoteConnectionOptions serde decoder adapter')
}

fn missing_remote_encoder(_ &RemoteConnection) !string {
	return error('missing remote::RemoteConnectionOptions serde encoder adapter')
}

pub fn thread_id_bind(id ThreadId, mut statement SqlStatement, start_index int) !int {
	if start_index != statement.bindings.len + 1 {
		return error('SQL binding position must be contiguous and one-based')
	}
	statement.bindings << sql_blob(id.bytes[..].clone())
	return start_index + 1
}

pub fn thread_id_column(row &SqlRow, index int) !(ThreadId, int) {
	if index < 0 || index >= row.values.len { return error('missing UUID column') }
	value := &row.values[index]
	if value.kind != .blob || value.bytes.len != 16 { return error('invalid UUID blob column') }
	return ThreadId{ bytes: [16]u8{init: value.bytes[index]} }, index + 1
}

fn column_text(row &SqlRow, index int) !string {
	if index < 0 || index >= row.values.len || row.values[index].kind != .text {
		return error('expected text column ${index}')
	}
	return row.values[index].text.clone()
}

fn column_optional_text(row &SqlRow, index int) !OptionalText {
	if index < 0 || index >= row.values.len {
		return error('missing optional text column ${index}')
	}
	if row.values[index].kind == .null { return OptionalText{} }
	return some_text(column_text(row, index)!)
}

fn column_integer(row &SqlRow, index int) !i64 {
	if index < 0 || index >= row.values.len || row.values[index].kind != .integer {
		return error('expected integer column ${index}')
	}
	return row.values[index].integer
}

pub fn list_thread_metadata_from_connection(database &NativeHandle) DbTask {
	return db_task(database, SqlPlan{ statements: [SqlStatement{ sql: list_query }], output: .metadata, prepare_fallback: list_without_delta_query })
}

pub fn db_list_ids(database &NativeHandle) DbTask {
	return db_task(database, SqlPlan{ statements: [SqlStatement{ sql: list_ids_query }], output: .ids })
}

// List all sidebar metadata in updated_at descending SQL order. The source's
// documentation says "Only returns threads that have a session_id", but the
// executable query deliberately also loads drafts; the query remains exact.
pub fn db_list(database &NativeHandle) DbTask {
	return db_task(database, SqlPlan{ statements: [SqlStatement{ sql: list_query }], output: .metadata })
}

// Upsert metadata. Drafts persist NULL session IDs until promotion. Empty path
// lists become two NULL columns; title is always non-null and defaults to ''.
pub fn db_save(database &NativeHandle, row ThreadMetadata, adapters &SiblingAdapters) !DbTask {
	statement := metadata_save_statement(&row, adapters)!
	return db_task(database, SqlPlan{ statements: [statement], write: true })
}

fn metadata_save_statement(row &ThreadMetadata, adapters &SiblingAdapters) !SqlStatement {
	mut agent := sql_optional_text(&row.agent_id)
	if !has_text(&row.agent_id) || optional_text_copy(&row.agent_id) == zed_agent_id {
		agent = SqlValue{}
	}
	serialized := serialize_paths(&row.worktree_paths.folders)
	main_serialized := serialize_paths(&row.worktree_paths.mains)
	mut folder := SqlValue{}
	mut folder_order := SqlValue{}
	mut main := SqlValue{}
	mut main_order := SqlValue{}
	if row.worktree_paths.folders.paths.len > 0 {
		folder = sql_text(serialized.paths.clone())
		folder_order = sql_text(serialized.order.clone())
	}
	if row.worktree_paths.mains.paths.len > 0 {
		main = sql_text(main_serialized.paths.clone())
		main_order = sql_text(main_serialized.order.clone())
	}
	mut remote := SqlValue{}
	if has_remote(&row.remote_connection) {
		encoded := adapters.encode_remote(&row.remote_connection.values[0]) or { return error('serialize thread metadata remote connection: ${err.msg()}') }
		remote = sql_text(encoded)
	}
	deltas := serialized_delta_clones(&row.worktree_paths)
	return SqlStatement{
		sql:      save_query
		bindings: [sql_blob(row.thread_id.bytes[..].clone()), sql_optional_text(&row.session_id),
			agent, sql_text(optional_text_copy(&row.title)),
			sql_text(timestamp_rfc3339(row.updated_at)), sql_optional_timestamp(row.created_at),
			sql_optional_timestamp(row.interacted_at), folder, folder_order,
			sql_integer(if row.archived { 1 } else { 0 }), main, main_order, remote,
			sql_optional_text(&row.title_override), sql_optional_text(&deltas)]
	}
}

pub fn db_delete(database &NativeHandle, id ThreadId) DbTask {
	return db_task(database, SqlPlan{ statements: [SqlStatement{ sql: delete_query, bindings: [sql_blob(id.bytes[..].clone())] }], write: true })
}

pub fn db_create_archived_worktree(database &NativeHandle, worktree_path string, main_repo_path string, branch_name OptionalText, staged_commit_hash string, unstaged_commit_hash string, original_commit_hash string) DbTask {
	return db_task(database, SqlPlan{
		statements: [SqlStatement{
			sql:      create_archived_query
			bindings: [
				sql_text(worktree_path),
				sql_text(main_repo_path),
				sql_optional_text(&branch_name),
				sql_text(staged_commit_hash),
				sql_text(unstaged_commit_hash),
				sql_text(original_commit_hash),
			]
		}]
		write:      true
		output:     .integer
	})
}

pub fn db_link_thread_to_archived_worktree(database &NativeHandle, id ThreadId, archived_id i64) DbTask {
	return db_task(database, SqlPlan{
		statements: [SqlStatement{
			sql:      link_archived_query
			bindings: [
				sql_blob(id.bytes[..].clone()),
				sql_integer(archived_id),
			]
		}]
		write:      true
	})
}

pub fn db_get_archived_worktrees_for_thread(database &NativeHandle, id ThreadId) DbTask {
	return db_task(database, SqlPlan{ statements: [SqlStatement{ sql: get_archived_query, bindings: [sql_blob(id.bytes[..].clone())] }], output: .archived })
}

pub fn db_delete_archived_worktree(database &NativeHandle, id i64) DbTask {
	return db_task(database, SqlPlan{
		statements: [
			SqlStatement{ sql: delete_archived_links_query, bindings: [sql_integer(id)] },
			SqlStatement{ sql: delete_archived_query, bindings: [sql_integer(id)] },
		]
		write:      true
	})
}

pub fn db_unlink_thread_from_all_archived_worktrees(database &NativeHandle, id ThreadId) DbTask {
	return db_task(database, SqlPlan{ statements: [SqlStatement{ sql: unlink_archived_query, bindings: [sql_blob(id.bytes[..].clone())] }], write: true })
}

pub fn db_is_archived_worktree_referenced(database &NativeHandle, id i64) DbTask {
	return db_task(database, SqlPlan{ statements: [SqlStatement{ sql: is_archived_referenced_query, bindings: [sql_integer(id)] }], output: .boolean })
}

pub fn db_get_all_archived_branch_names(database &NativeHandle) DbTask {
	return db_task(database, SqlPlan{ statements: [SqlStatement{ sql: all_archived_branches_query }], output: .branches })
}

pub fn metadata_column(row &SqlRow, start int, adapters &SiblingAdapters) !(ThreadMetadata, int) {
	id, _ := thread_id_column(row, start)!
	session := column_optional_text(row, start + 1)!
	mut agent := column_optional_text(row, start + 2)!
	if !has_text(&agent) { agent = some_text(zed_agent_id) }
	title_text := column_text(row, start + 3)!
	updated := timestamp_parse(column_text(row, start + 4)!)!
	created_text := column_optional_text(row, start + 5)!
	interacted_text := column_optional_text(row, start + 6)!
	mut created := ?Timestamp(none)
	mut interacted := ?Timestamp(none)
	if has_text(&created_text) { created = timestamp_parse(optional_text_copy(&created_text))! }
	if has_text(&interacted_text) {
		interacted = timestamp_parse(optional_text_copy(&interacted_text))!
	}
	folders := column_optional_text(row, start + 7)!
	folder_order := column_optional_text(row, start + 8)!
	archived := column_integer(row, start + 9)! != 0
	mains := column_optional_text(row, start + 10)!
	main_order := column_optional_text(row, start + 11)!
	remote_json := column_optional_text(row, start + 12)!
	mut override := column_optional_text(row, start + 13)!
	deltas := column_optional_text(row, start + 14)!
	mut remote := OptionalRemote{}
	if has_text(&remote_json) {
		decoded := adapters.decode_remote(optional_text_copy(&remote_json)) or { return error('deserialize thread metadata remote connection: ${err.msg()}') }
		remote = some_remote(decoded)
	}
	mut title_value := OptionalText{}
	if title_text.len > 0 && title_text != default_thread_title {
		title_value = some_text(title_text.clone())
	}
	if optional_text_copy(&override).len == 0 { override = OptionalText{} }
	paths := worktree_paths_from_columns(WorktreePathColumns{ folder_paths: folders, folder_paths_order: folder_order, main_worktree_paths: mains, main_worktree_paths_order: main_order, delta_clones: deltas, path_adapters: adapters.path_adapters })
	return ThreadMetadata{
		thread_id:         id
		session_id:        session
		agent_id:          agent
		title:             title_value
		title_override:    override
		updated_at:        updated
		created_at:        created
		interacted_at:     interacted
		worktree_paths:    paths
		remote_connection: remote
		archived:          archived
	}, start + 15
}

pub fn archived_worktree_column(row &SqlRow, start int) !(ArchivedGitWorktree, int) {
	return ArchivedGitWorktree{ id: column_integer(row, start)!, worktree_path: column_text(row, start + 1)!, main_repo_path: column_text(row, start + 2)!, branch_name: column_optional_text(row, start + 3)!, staged_commit_hash: column_text(row, start + 4)!, unstaged_commit_hash: column_text(row, start + 5)!, original_commit_hash: column_text(row, start + 6)! }, start + 7
}

pub fn db_task_metadata(task &DbTask, adapters &SiblingAdapters) ![]ThreadMetadata {
	ensure_db_ready(task)!
	mut result := []ThreadMetadata{}
	for row in task.rows {
		metadata, _ := metadata_column(&row, 0, adapters)!
		result << metadata
	}
	return result
}

pub fn db_task_ids(task &DbTask) ![]ThreadId {
	ensure_db_ready(task)!
	mut result := []ThreadId{}
	for row in task.rows {
		id, _ := thread_id_column(&row, 0)!
		result << id
	}
	return result
}

pub fn db_task_integer(task &DbTask) !i64 {
	ensure_db_ready(task)!
	if task.rows.len == 0 { return error('expected RETURNING id') }
	return column_integer(&task.rows[0], 0)
}

pub fn db_task_boolean(task &DbTask) !bool {
	ensure_db_ready(task)!
	if task.rows.len == 0 { return false }
	return column_integer(&task.rows[0], 0)! > 0
}

pub fn db_task_archived(task &DbTask) ![]ArchivedGitWorktree {
	ensure_db_ready(task)!
	mut result := []ArchivedGitWorktree{}
	for row in task.rows {
		worktree, _ := archived_worktree_column(&row, 0)!
		result << worktree
	}
	return result
}

pub fn db_task_branches(task &DbTask) !map[string]map[string]string {
	return db_task_branches_with_adapters(task, &PathAdapters{})
}

pub fn db_task_branches_with_adapters(task &DbTask, paths &PathAdapters) !map[string]map[string]string {
	ensure_db_ready(task)!
	mut result := map[string]map[string]string{}
	// Rows are ordered by a.id ASC. A later ID wins for duplicate paths.
	for row in task.rows {
		id, _ := thread_id_column(&row, 0)!
		key := thread_id_to_key_string(id)
		path := column_text(&row, 1)!
		branch := column_text(&row, 2)!
		mut branches := map[string]string{}
		if key in result { branches = result[key].clone() }
		stored_key := equivalent_map_key(&branches, &path, paths) or { path.clone() }
		branches[stored_key] = branch
		result[key] = branches
	}
	return result
}
