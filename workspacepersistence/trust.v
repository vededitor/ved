// SPDX-License-Identifier: GPL-3.0-or-later
module workspacepersistence

pub struct TrustedEntry implements IClone {
pub:
	path     string
	identity ?RemoteConnectionIdentity
}

pub struct TrustSaveTask implements IClone {
pub mut:
	entries    []TrustedEntry
	next_entry int
	request    TaskHandle
	clearing   bool = true
	done       bool
	error      ?string
}

// Rust: persistence.rs:2653
pub fn (mut db WorkspaceDb) save_trusted_worktrees(groups []TrustedPathGroup) TrustSaveTask {
	mut entries := []TrustedEntry{}
	for group in groups {
		for path in group.paths {
			entries << TrustedEntry{ path: path.clone(), identity: group.identity }
		}
	}
	return TrustSaveTask{ entries: entries, request: db.clear_trusted_worktrees() }
}

pub fn (mut task TrustSaveTask) advance(mut db WorkspaceDb) {
	if task.done { return }
	result := db.task_result(task.request) or { return }
	if !result.done { return }
	if message := result.error {
		task.error = if task.clearing {
			'clearing previous trust state: ${message}'
		} else {
			'inserting new trusted state: ${message}'
		}
		task.done = true
		return
	}
	task.clearing = false
	if task.next_entry == task.entries.len {
		task.done = true
		return
	}
	end := if task.next_entry + max_query_placeholders / 5 < task.entries.len {
		task.next_entry + max_query_placeholders / 5
	} else {
		task.entries.len
	}
	mut placeholders := []string{}
	mut bindings := []SqlValue{}
	for entry in task.entries[task.next_entry..end] {
		placeholders << '(?, ?, ?, ?, ?)'
		bindings << sql_text(path_to_string_lossy(entry.path))
		bindings << identity_bindings(remote_identity_columns(entry.identity))
	}
	query := 'INSERT INTO trusted_worktrees(absolute_path, connection_kind, host, user, port)\nVALUES ${placeholders.join(', ')};'
	task.request = db.enqueue(WriteJob{ kind: .execute, sql: query, bindings: bindings })
	task.next_entry = end
}

// Rust: persistence.rs:2719
pub fn (db &WorkspaceDb) fetch_trusted_worktrees() ![]TrustedPathGroup {
	rows := db.trusted_worktrees()!
	mut groups := map[string]TrustedPathGroup{}
	mut order := []string{}
	for row in rows {
		decoded := remote_identity_from_columns(row.columns.kind, row.columns.host, row.columns.user, row.columns.port) or { continue }
		path := row.path or { continue }
		key := remote_identity_key(decoded.clone().identity)
		if key !in groups { order << key.clone() }
		existing := groups[key] or { TrustedPathGroup{ identity: decoded.identity } }
		mut paths := existing.paths.clone()
		if path !in paths { paths << path }
		groups[key] = TrustedPathGroup{ identity: existing.identity, paths: paths }
	}
	mut result := []TrustedPathGroup{}
	for key in order { result << groups[key].clone() }
	return result
}

// Rust: persistence.rs:2736
pub fn (db &WorkspaceDb) trusted_worktrees() ![]TrustedPathRow {
	rows := db.connection.select(query_sql_trusted_worktrees(), []SqlValue{})!
	mut result := []TrustedPathRow{}
	for row in rows {
		value := row.value(0)!
		mut path := ?string(none)
		if value !is SqlNull { path = row.path(0)! }
		result << TrustedPathRow{ path: path, columns: RemoteIdentityColumns{ kind: row.optional_text(1)!.value, host: row.optional_text(2)!.value, user: row.optional_text(3)!.value, port: row.optional_u16(4)!.value } }
	}
	return result
}

// Rust: persistence.rs:2743
pub fn (mut db WorkspaceDb) clear_trusted_worktrees() TaskHandle {
	return db.enqueue(WriteJob{ kind: .execute, sql: query_sql_clear_trusted_worktrees() })
}

// Rust: persistence.rs:2748
pub fn (mut db WorkspaceDb) has_undecided_restricted_worktrees(abs_paths []string, identity ?RemoteConnectionIdentity) TaskHandle {
	return db.enqueue(WriteJob{ kind: .restricted_decide, paths: abs_paths.clone(), identity: identity })
}

// Rust: persistence.rs:2765
pub fn (mut db WorkspaceDb) keep_worktrees_restricted(abs_paths []string, identity ?RemoteConnectionIdentity) {
	// Source drops the future, not the already queued database write.
	db.enqueue(WriteJob{ kind: .restricted_keep, paths: abs_paths.clone(), identity: identity, log_and_swallow: true })
}

pub fn keep_restricted_transaction(connection &Connection, paths []string, identity ?RemoteConnectionIdentity) ! {
	connection.execute('SAVEPOINT keep_worktrees_restricted', []SqlValue{})!
	keep_restricted_contents(connection, paths, identity) or {
		message := err.msg()
		connection.execute('ROLLBACK TO SAVEPOINT keep_worktrees_restricted', []SqlValue{}) or {}
		connection.execute('RELEASE SAVEPOINT keep_worktrees_restricted', []SqlValue{}) or {}
		return error(message)
	}
	connection.execute('RELEASE SAVEPOINT keep_worktrees_restricted', []SqlValue{})!
}

fn keep_restricted_contents(connection &Connection, paths []string, identity ?RemoteConnectionIdentity) ! {
	columns := remote_identity_columns(identity)
	insert := connection.prepare(sql_2776())!
	for path in paths {
		if !is_worktree_kept_restricted(connection, path, columns)! {
			mut bindings := [sql_path(path)]
			bindings << identity_bindings(columns)
			insert.execute(bindings)!
		}
	}
}

// Rust: persistence.rs:2792
pub fn (mut db WorkspaceDb) clear_restricted_worktrees() TaskHandle {
	return db.enqueue(WriteJob{ kind: .execute, sql: query_sql_clear_restricted_worktrees() })
}

// Rust: persistence.rs:2876
pub fn is_worktree_kept_restricted(connection &Connection, abs_path &string, columns &RemoteIdentityColumns) !bool {
	mut bindings := [sql_path(abs_path)]
	bindings << identity_bindings(columns)
	result := connection.select_one(sql_2881(), bindings)!
	if row := result.value {
		row.path(0)!
		return true
	}
	return false
}
