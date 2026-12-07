// SPDX-License-Identifier: GPL-3.0-or-later
module terminalpersistence

pub const domain_name = 'TerminalDb'

pub fn domain_dependencies() []string { return ['WorkspaceDb'] }

pub fn migrations() []string {
	return [
		'CREATE TABLE terminals (
            workspace_id INTEGER,
            item_id INTEGER UNIQUE,
            working_directory BLOB,
            PRIMARY KEY(workspace_id, item_id),
            FOREIGN KEY(workspace_id) REFERENCES workspaces(workspace_id)
            ON DELETE CASCADE
        ) STRICT;',
		// Remove the unique constraint on the item_id table
		// SQLite doesn't have a way of doing this automatically, so
		// we have to do this silly copying.
		'CREATE TABLE terminals2 (
            workspace_id INTEGER,
            item_id INTEGER,
            working_directory BLOB,
            PRIMARY KEY(workspace_id, item_id),
            FOREIGN KEY(workspace_id) REFERENCES workspaces(workspace_id)
            ON DELETE CASCADE
        ) STRICT;
        INSERT INTO terminals2 (workspace_id, item_id, working_directory)
        SELECT workspace_id, item_id, working_directory FROM terminals;
        DROP TABLE terminals;
        ALTER TABLE terminals2 RENAME TO terminals;',
		'ALTER TABLE terminals ADD COLUMN working_directory_path TEXT;
        UPDATE terminals SET working_directory_path = CAST(working_directory AS TEXT);',
		'ALTER TABLE terminals ADD COLUMN custom_title TEXT;',
	]
}

pub enum ValueKind { null integer identifier blob text }

pub struct SqlValue implements Owned, IClone {
pub:
	kind ValueKind
	integer i64
	identifier u64
	bytes []u8
	text string
}

// Bindings are in SQLite parameter order, starting at index one. The native
// worker prepares sql, binds each value in sequence, then executes; the first
// prepare/bind/execute error resolves the write job with that same error.
pub struct Query implements Owned, IClone { pub: sql string bindings []SqlValue }
pub struct Row implements Owned, IClone { pub: found bool columns []SqlValue }

pub const update_workspace_sql = 'UPDATE terminals SET workspace_id = ? WHERE workspace_id = ? AND item_id = ?'
pub const save_directory_sql = 'INSERT INTO terminals(item_id, workspace_id, working_directory, working_directory_path)
            VALUES (?1, ?2, ?3, ?4)
            ON CONFLICT DO UPDATE SET
                item_id = ?1,
                workspace_id = ?2,
                working_directory = ?3,
                working_directory_path = ?4'
pub const get_directory_sql = 'SELECT working_directory FROM terminals WHERE item_id = ? AND workspace_id = ?'
pub const save_title_sql = 'INSERT INTO terminals (item_id, workspace_id, custom_title)
                VALUES (?1, ?2, ?3)
                ON CONFLICT (workspace_id, item_id) DO UPDATE SET
                    custom_title = excluded.custom_title'
pub const get_title_sql = 'SELECT custom_title FROM terminals WHERE item_id = ? AND workspace_id = ?'

pub struct TerminalDb implements Owned {
	runtime Runtime @[required]
	connection Native @[required]
}

pub fn terminal_db(connection Native) TerminalDb {
	assert connection.kind() == .connection
	context := connection.core.get().runtime.clone()
	return TerminalDb{runtime: context, connection: connection}
}

pub struct DbWrite implements Owned {
	runtime Runtime @[required]
	connection Native @[required]
	query Query
	debug string
}

pub fn (task DbWrite) run() ! {
	defer { drop_owned(task) }
	if task.debug.len > 0 { task.runtime.api().log_debug(&task.debug) }
	id := task.runtime.api().start_write(task.connection.id(), &task.query)
	job := adopt(&task.runtime, .job, id)
	defer { drop_owned(job) }
	task.runtime.api().await_write(job.id())!
}

fn integer(value i64) SqlValue { return SqlValue{kind: .integer, integer: value} }

pub fn (db &TerminalDb) update_workspace_id(new_id i64, old_id i64, item_id u64) DbWrite {
	return DbWrite{runtime: db.runtime.clone(), connection: db.connection.clone(),
		query: Query{sql: update_workspace_sql, bindings: [integer(new_id), integer(old_id), SqlValue{kind: .identifier, identifier: item_id}]}}
}

pub fn (db &TerminalDb) save_working_directory(item_id u64, workspace_id i64, working_directory NativePath) DbWrite {
	debug := 'Saving working directory ${working_directory.display} for item ${item_id} in workspace ${workspace_id}'
	return DbWrite{runtime: db.runtime.clone(), connection: db.connection.clone(), debug: debug,
		query: Query{sql: save_directory_sql, bindings: [SqlValue{kind: .identifier, identifier: item_id}, integer(workspace_id),
			SqlValue{kind: .blob, bytes: working_directory.bytes}, SqlValue{kind: .text, text: working_directory.display}]}}
}

pub struct OptionalPath implements Owned, IClone { pub: value ?NativePath }
pub struct OptionalText implements Owned, IClone { pub: value ?string }

pub fn (db &TerminalDb) get_working_directory(item_id u64, workspace_id i64) !OptionalPath {
	query := Query{sql: get_directory_sql, bindings: [SqlValue{kind: .identifier, identifier: item_id}, integer(workspace_id)]}
	row := db.runtime.api().query_row(db.connection.id(), &query)!
	if !row.found || row.columns.len == 0 || row.columns[0].kind == .null { return OptionalPath{} }
	if row.columns[0].kind != .blob { return error('working_directory must be a path blob') }
	// text is the platform adapter's PathBuf::to_string_lossy result, not a read
	// of working_directory_path; the query deliberately selects the legacy BLOB.
	return OptionalPath{value: NativePath{bytes: row.columns[0].bytes.clone(), display: row.columns[0].text.clone()}}
}

pub fn (db &TerminalDb) save_custom_title(item_id u64, workspace_id i64, custom_title ?string) DbWrite {
	mut value := SqlValue{}
	mut debug_title := 'None'.clone()
	if title := custom_title {
		debug_title = 'Some(${title})'
		value = SqlValue{kind: .text, text: title.clone()}
	}
	return DbWrite{runtime: db.runtime.clone(), connection: db.connection.clone(),
		debug: 'Saving custom title ${debug_title} for item ${item_id} in workspace ${workspace_id}',
		query: Query{sql: save_title_sql, bindings: [SqlValue{kind: .identifier, identifier: item_id}, integer(workspace_id), value]}}
}

pub fn (db &TerminalDb) get_custom_title(item_id u64, workspace_id i64) !OptionalText {
	query := Query{sql: get_title_sql, bindings: [SqlValue{kind: .identifier, identifier: item_id}, integer(workspace_id)]}
	row := db.runtime.api().query_row(db.connection.id(), &query)!
	if !row.found || row.columns.len == 0 || row.columns[0].kind == .null { return OptionalText{} }
	if row.columns[0].kind != .text { return error('custom_title must be text') }
	return OptionalText{value: row.columns[0].text.clone()}
}

// serde's derived codec is a missing sibling boundary. Its contract is the
// externally tagged Pane/Group enum, untagged legacy integer-array alternative,
// absent pinned_count -> 0, and optional active_item_id retained on both forms.
// Axis codecs must call SerializedAxis.serialize / deserialize_axis above.
pub interface SerdeAdapter {
	encode(panel &SerializedTerminalPanel) !string
	decode(text &string) !SerializedTerminalPanel
}
