// SPDX-License-Identifier: GPL-3.0-or-later
module workspacepersistence

pub enum WriteKind {
	execute
	next_id
	remote_connection
	save_workspace
	toolchains
	set_toolchain
	restricted_decide
	restricted_keep
	kvp_write
}

pub struct TaskHandle {
pub:
	id u64
}

pub struct WriteResult implements IClone {
pub:
	done       bool
	error      ?string
	integer    ?i64
	boolean    ?bool
	toolchains []SavedToolchain
}

pub struct WriteJob implements IClone {
pub mut:
	id              u64
	kind            WriteKind
	connection      Connection
	kvp             KeyValueStore
	sql             string
	bindings        []SqlValue
	workspace_id    WorkspaceId
	workspace       SerializedWorkspace
	remote          RemoteConnectionOptions
	paths           []string
	identity        ?RemoteConnectionIdentity
	root            string
	relative        string
	toolchain       Toolchain
	scope           ?string
	key             string
	text            string
	log_and_swallow bool
}

pub fn (mut db WorkspaceDb) enqueue(job WriteJob) TaskHandle {
	connection := db.connection.clone()
	return db.enqueue_on_connection(job, connection)
}

pub fn (mut db WorkspaceDb) enqueue_on_connection(job WriteJob, connection Connection) TaskHandle {
	id := db.next_task_id
	db.next_task_id++
	mut owned := job.clone()
	owned.id = id
	owned.connection = connection
	db.writes << owned
	return TaskHandle{ id: id }
}

pub fn (db &WorkspaceDb) task_result(handle TaskHandle) ?WriteResult {
	if result := db.write_results[handle.id] { return result.clone() }
	return none
}

// Called by the native DB executor. It runs one owned source write closure,
// preserving FIFO and savepoint order. No absent adapter can complete a write.
pub fn (mut db WorkspaceDb) run_next_write() bool {
	if db.writes.len == 0 { return false }
	job := db.writes[0].clone()
	db.writes.delete(0)
	result := job.execute(mut db) or {
		if job.log_and_swallow {
			db.log(err.msg())
			db.write_results[job.id] = WriteResult{ done: true }
		} else {
			db.write_results[job.id] = WriteResult{ done: true, error: err.msg() }
		}
		return true
	}
	db.write_results[job.id] = result
	return true
}

fn (job &WriteJob) execute(mut db WorkspaceDb) !WriteResult {
	match job.kind {
		.execute { job.connection.execute(job.sql, job.bindings)! }
		.next_id {
			rows := job.connection.select_one(query_sql_next_id(), []SqlValue{})!
			row := rows.value or { return error('next_id returned no workspace_id') }
			return WriteResult{ done: true, integer: row.integer(0)! }
		}
		.remote_connection {
			id := get_or_create_remote_connection_internal(&job.connection, job.remote)!
			return WriteResult{ done: true, integer: i64(id) }
		}
		.save_workspace { save_workspace_transaction(&job.connection, job.workspace, mut db)! }
		.toolchains {
			return WriteResult{ done: true, toolchains: load_toolchains(&job.connection, job.workspace_id, mut db)! }
		}
		.set_toolchain {
			write_toolchain(&job.connection, job.workspace_id, job.root, job.relative, job.toolchain)!
		}
		.restricted_decide {
			columns := remote_identity_columns(job.identity)
			for path in job.paths {
				if !is_worktree_kept_restricted(&job.connection, path, columns)! {
					return WriteResult{ done: true, boolean: true }
				}
			}
			return WriteResult{ done: true, boolean: false }
		}
		.restricted_keep { keep_restricted_transaction(&job.connection, job.paths, job.identity)! }
		.kvp_write { job.kvp.write(job.scope, job.key, job.text)! }
	}
	return WriteResult{ done: true }
}

// Rust: persistence.rs:1560
pub fn (mut db WorkspaceDb) save_workspace(workspace SerializedWorkspace) TaskHandle {
	db.log('Saving workspace at location: ${if workspace.location.remote != none {
		'Remote'
	} else {
		'Local'
	}}')
	return db.enqueue(WriteJob{ kind: .save_workspace, workspace: workspace.clone(), log_and_swallow: true })
}

pub fn save_workspace_transaction(connection &Connection, workspace SerializedWorkspace, mut db WorkspaceDb) ! {
	connection.execute('SAVEPOINT update_worktrees', []SqlValue{})!
	save_workspace_contents(connection, workspace, mut db) or {
		original := err.msg()
		connection.execute('ROLLBACK TO SAVEPOINT update_worktrees', []SqlValue{}) or { db.log(err.msg()) }
		connection.execute('RELEASE SAVEPOINT update_worktrees', []SqlValue{}) or { db.log(err.msg()) }
		return error(original)
	}
	connection.execute('RELEASE SAVEPOINT update_worktrees', []SqlValue{})!
}

fn save_workspace_contents(connection &Connection, workspace &SerializedWorkspace, mut db WorkspaceDb) ! {
	paths := workspace.paths.serialize()
	mut identity_paths := ?SerializedPathList(none)
	if identity := workspace.identity_paths { identity_paths = identity.serialize() }
	mut remote_id := ?u64(none)
	if remote := workspace.location.remote {
		remote_id = get_or_create_remote_connection_internal(connection, remote)!
	}
	connection.execute(sql_1578(), [sql_int(workspace.id.value)]) or { return error('Clearing old panes: ${err.msg()}') }
	connection.execute(sql_1584(), [sql_int(workspace.id.value)]) or { return error('Clearing old bookmarks: ${err.msg()}') }
	mut bookmark_paths := workspace.bookmarks.keys()
	bookmark_paths.sort()
	for path in bookmark_paths {
		for bookmark in workspace.bookmarks[path] {
			connection.execute(sql_1591(), [sql_int(workspace.id.value), sql_path(path),
				sql_int(i64(bookmark.row)), sql_text(bookmark.label)]) or { return error('Inserting bookmark: ${err.msg()}') }
		}
	}
	connection.execute(sql_1599(), [sql_int(workspace.id.value)]) or { return error('Clearing old breakpoints: ${err.msg()}') }
	mut breakpoint_paths := workspace.breakpoints.keys()
	breakpoint_paths.sort()
	for path in breakpoint_paths {
		for breakpoint in workspace.breakpoints[path] {
			statement := connection.prepare(sql_1607())!
			state := if breakpoint.state == .enabled { i64(0) } else { i64(1) }
			statement.execute([sql_int(workspace.id.value), sql_path(path),
				sql_int(i64(breakpoint.row)), sql_optional_text(breakpoint.message),
				sql_optional_text(breakpoint.condition), sql_optional_text(breakpoint.hit_condition),
				sql_int(state)]) or {
				db.log(err.msg())
				continue
			}
			db.log('Stored breakpoint at row: ${breakpoint.row} in path: ${path}')
		}
	}
	connection.execute(sql_1632(), [sql_int(workspace.id.value)]) or { return error('Clearing old user toolchains: ${err.msg()}') }
	for group in workspace.user_toolchains {
		for toolchain in group.toolchains {
			mut id := workspace.id.value
			mut root := ''
			mut relative := ''
			match group.scope.kind {
				.global { id = 0 }
				.project {}
				.subproject {
					root = path_to_string_lossy(group.scope.worktree_root_path)
					relative = group.scope.relative_worktree_path
				}
			}
			statement := connection.prepare(sql_1639())!
			json := canonical_json(toolchain.as_json)!
			statement.execute([sql_optional_u64(remote_id), sql_int(id), sql_text(root),
				sql_text(relative), sql_text(toolchain.language_name), sql_text(toolchain.name),
				sql_text(toolchain.path), sql_text(json)]) or {
				db.log(err.msg())
				continue
			}
		}
	}
	// Multiple scratch workspaces coexist; only nonempty path identities replace
	// older rows with the same location.
	if paths.paths != '' {
		connection.execute(sql_1658(), [sql_int(workspace.id.value), sql_text(paths.paths),
			sql_optional_u64(remote_id)]) or { return error('clearing out old locations: ${err.msg()}') }
	}
	mut identity_text := ?string(none)
	mut identity_order := ?string(none)
	if identity := identity_paths {
		identity_text = identity.paths
		identity_order = identity.order
	}
	mut bindings := [sql_int(workspace.id.value), sql_text(paths.paths), sql_text(paths.order),
		sql_optional_text(identity_text), sql_optional_text(identity_order),
		sql_optional_u64(remote_id)]
	bindings << docks_bindings(workspace.docks)
	bindings << [sql_optional_text(workspace.session_id), sql_optional_u64(workspace.window_id),
		sql_text(serialize_path_style(workspace.path_style))]
	connection.execute(sql_1674(), bindings) or { return error('Updating workspace: ${err.msg()}') }
	connection.execute(sql_1734(), [sql_int(workspace.id.value)]) or { return error('Clearing recent navigation history: ${err.msg()}') }
	insert_recent := connection.prepare(sql_1739())!
	for position, path in workspace.recent_navigation_history {
		insert_recent.execute([sql_int(workspace.id.value), sql_path(path), sql_int(i64(position))]) or { return error('Inserting recent navigation history: ${err.msg()}') }
	}
	save_pane_group(connection, workspace.id, workspace.center_group, none) or { return error('save pane group in save workspace: ${err.msg()}') }
}

// Rust: persistence.rs:1888
pub fn (mut db WorkspaceDb) next_id() TaskHandle { return db.enqueue(WriteJob{ kind: .next_id }) }

// Rust: persistence.rs:2087
pub fn (mut db WorkspaceDb) delete_workspace_by_id(id WorkspaceId) TaskHandle {
	return db.enqueue(WriteJob{ kind: .execute, sql: query_sql_delete_workspace_by_id(), bindings: [sql_int(id.value)] })
}

// Rust: persistence.rs:2422
pub fn save_pane_group(connection &Connection, workspace_id WorkspaceId, group SerializedPaneGroup, parent ?ParentGroup) ! {
	if parent == none {
		connection.debug_log('Saving a pane group for workspace ${workspace_id.value}')
	}
	if group.is_group {
		mut parent_id := ?i64(none)
		mut position := ?u64(none)
		if value := parent {
			parent_id = value.group_id
			position = value.position
		}
		mut flex_string := ?string(none)
		if flexes := group.flexes { flex_string = flexes_json(flexes) }
		axis := if group.axis.value == .horizontal { 'Horizontal' } else { 'Vertical' }
		result := connection.select_one(sql_2443(), [sql_int(workspace_id.value),
			sql_optional_i64(parent_id), sql_optional_u64(position), sql_text(axis),
			sql_optional_text(flex_string)])!
		row := result.value or { return error("Couldn't retrieve group_id from inserted pane_group") }
		group_id := row.integer(0)!
		for index, child in group.children {
			save_pane_group(connection, workspace_id, child, ParentGroup{ group_id: group_id, position: u64(index) })!
		}
	} else {
		save_pane(connection, workspace_id, group.pane, parent)!
	}
}

// Rust: persistence.rs:2475
pub fn save_pane(connection &Connection, workspace_id WorkspaceId, pane SerializedPane, parent ?ParentGroup) !i64 {
	result := connection.select_one(sql_2481(), [sql_int(workspace_id.value), sql_bool(pane.active),
		sql_int(i64(pane.pinned_count))])!
	row := result.value or { return error('Could not retrieve inserted pane_id') }
	pane_id := row.integer(0)!
	mut parent_id := ?i64(none)
	mut order := ?u64(none)
	if value := parent {
		parent_id = value.group_id
		order = value.position
	}
	connection.execute(sql_2489(), [sql_int(pane_id), sql_optional_i64(parent_id),
		sql_optional_u64(order)])!
	save_items(connection, workspace_id, pane_id, pane.items) or { return error('Saving items: ${err.msg()}') }
	return pane_id
}

// Rust: persistence.rs:2507
pub fn save_items(connection &Connection, workspace_id WorkspaceId, pane_id i64, items []SerializedItem) ! {
	insert := connection.prepare(sql_2513()) or { return error('Preparing insertion: ${err.msg()}') }
	for position, item in items {
		insert.execute([sql_int(workspace_id.value), sql_int(pane_id), sql_int(i64(position)),
			sql_text(item.kind), sql_int(i64(item.item_id)), sql_bool(item.active),
			sql_bool(item.preview)])!
	}
}

// Rust: persistence.rs:2524
pub fn (mut db WorkspaceDb) update_timestamp(workspace_id WorkspaceId) TaskHandle {
	return db.enqueue(WriteJob{ kind: .execute, sql: query_sql_update_timestamp(), bindings: [sql_int(workspace_id.value)] })
}

// Rust: persistence.rs:2541
pub fn (mut db WorkspaceDb) set_window_open_status(workspace_id WorkspaceId, bounds SerializedWindowBounds, display string, native_window_state ?[]u8) !TaskHandle {
	mut statement := Statement{}
	next := statement.bind(sql_int(workspace_id.value), 1)!
	next_bounds := bounds.bind(mut statement, next)!
	next_display := statement.bind(uuid_binding(display)!, next_bounds)!
	if bytes := native_window_state {
		statement.bind(SqlValue(bytes.clone()), next_display)!
	} else {
		statement.bind(SqlNull{}, next_display)!
	}
	return db.enqueue(WriteJob{ kind: .execute, sql: query_sql_set_window_open_status(), bindings: statement.bindings.clone() })
}

// Rust: persistence.rs:2563
pub fn (mut db WorkspaceDb) set_centered_layout(workspace_id WorkspaceId, centered_layout bool) TaskHandle {
	return db.enqueue(WriteJob{
		kind:     .execute
		sql:      query_sql_set_centered_layout()
		bindings: [
			sql_int(workspace_id.value),
			sql_bool(centered_layout),
		]
	})
}

// Rust: persistence.rs:2571
pub fn (mut db WorkspaceDb) set_session_binding(workspace_id WorkspaceId, session_id ?string, window_id ?u64) TaskHandle {
	return db.enqueue(WriteJob{
		kind:     .execute
		sql:      query_sql_set_session_binding()
		bindings: [
			sql_int(workspace_id.value),
			sql_optional_text(session_id),
			sql_optional_u64(window_id),
		]
	})
}

// Rust: persistence.rs:2578
pub fn (mut db WorkspaceDb) toolchains(workspace_id WorkspaceId) TaskHandle {
	return db.enqueue(WriteJob{ kind: .toolchains, workspace_id: workspace_id })
}

pub fn load_toolchains(connection &Connection, workspace_id WorkspaceId, mut db WorkspaceDb) ![]SavedToolchain {
	prepared := connection.prepare(sql_2584()) or { return error('select toolchains: ${err.msg()}') }
	rows := prepared.select([sql_int(workspace_id.value)])!
	mut result := []SavedToolchain{}
	for row in rows {
		name := row.text(0)!
		path := row.text(1)!
		root := row.text(2)!
		relative := row.text(3)!
		language := row.text(4)!
		raw_json := row.text(5)!
		json := canonical_json(raw_json) or { continue }
		relative_path := relative_unix_path(relative) or {
			db.log(err.msg())
			continue
		}
		result << SavedToolchain{ toolchain: Toolchain{ name: name, path: path, language_name: language, as_json: json }, worktree_root_path: root, relative_worktree_path: relative_path }
	}
	return result
}

// Rust: persistence.rs:2616
pub fn (mut db WorkspaceDb) set_toolchain(workspace_id WorkspaceId, worktree_root_path string, relative_worktree_path string, toolchain Toolchain) TaskHandle {
	db.log('Setting toolchain for workspace, worktree: ${worktree_root_path}, relative path: ${relative_worktree_path}, toolchain: ${toolchain.name}')
	return db.enqueue(WriteJob{ kind: .set_toolchain, workspace_id: workspace_id, root: worktree_root_path.clone(), relative: relative_worktree_path.clone(), toolchain: toolchain.clone() })
}

pub fn write_toolchain(connection &Connection, workspace_id WorkspaceId, root string, relative string, toolchain Toolchain) ! {
	statement := connection.prepare(sql_2629()) or { return error('Preparing insertion: ${err.msg()}') }
	statement.execute([sql_int(workspace_id.value), sql_text(path_to_string_lossy(root)),
		sql_text(relative), sql_text(toolchain.language_name), sql_text(toolchain.name),
		sql_text(toolchain.path), sql_text(canonical_json(toolchain.as_json)!)])!
}

pub struct DeleteItemsTask implements IClone {
pub mut:
	connection   Connection
	alive_items  []u64
	workspace_id WorkspaceId
	table        string
	request      ?TaskHandle
	done         bool
	cancelled    bool
	error        ?string
}

// Rust: persistence.rs:2999
pub fn delete_unloaded_items(alive_items []u64, workspace_id WorkspaceId, table string, db &WorkspaceDb) DeleteItemsTask {
	// cx.spawn owns the cloned DB before its first foreground poll. Cancellation
	// before that poll never queues the write; after enqueue the DB retains it.
	return DeleteItemsTask{ connection: db.connection.clone(), alive_items: alive_items.clone(), workspace_id: workspace_id, table: table.clone() }
}

pub fn (mut task DeleteItemsTask) advance(mut db WorkspaceDb) {
	if task.done { return }
	if request := task.request {
		result := db.task_result(request) or { return }
		if !result.done { return }
		task.error = result.error
		task.done = true
		task.connection = Connection{}
		return
	}
	mut placeholders := []string{}
	mut bindings := [sql_int(task.workspace_id.value)]
	for id in task.alive_items {
		placeholders << '?'
		bindings << sql_int(i64(id))
	}
	query := 'DELETE FROM ${task.table} WHERE workspace_id = ? AND item_id NOT IN (${placeholders.join(', ')})'
	task.request = db.enqueue_on_connection(WriteJob{ kind: .execute, sql: query, bindings: bindings }, task.connection.clone())
}

pub fn (mut task DeleteItemsTask) cancel() {
	task.done = true
	task.cancelled = true
	task.connection = Connection{}
}

fn sql_path(path &string) SqlValue { return SqlValue(path.bytes()) }
