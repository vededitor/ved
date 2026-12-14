// SPDX-License-Identifier: GPL-3.0-or-later
module editorpersistence

import math
import modules.storage.sqlezstatement as sql
import sync
import sync.arc

pub const domain_name = 'EditorDb'
// https://www.sqlite.org/limits.html
// > <..> the maximum value of a host parameter number is SQLITE_MAX_VARIABLE_NUMBER,
// > which defaults to <..> 32766 for SQLite versions after 3.32.0.
pub const max_query_placeholders = 32000

// Typed sibling PathBuf boundary: raw OS bytes and their lossy Unicode display.
// The platform adapter supplies both for non-UTF-8 native paths.
pub struct PathValue implements IClone {
pub:
	raw []u8
	display string
}
pub fn path_value(text string) PathValue {
	raw := text.bytes()
	return PathValue{raw, text}
}

pub fn path_from_bytes(raw []u8) PathValue {
	display := lossy_utf8(&raw)
	return PathValue{raw, display}
}

fn lossy_utf8(raw &[]u8) string {
	mut bytes := []u8{}
	mut i := 0
	for i < raw.len {
		first := raw[i]
		if first < 0x80 { bytes << first; i++; continue }
		width := if first >= 0xc2 && first <= 0xdf { 2 } else if first >= 0xe0 && first <= 0xef { 3 } else if first >= 0xf0 && first <= 0xf4 { 4 } else { 0 }
		if width == 0 { bytes << [u8(0xef), 0xbf, 0xbd]; i++; continue }
		mut valid := 1
		for valid < width && i + valid < raw.len {
			byte := raw[i + valid]
			minimum := if valid == 1 && first == 0xe0 { u8(0xa0) } else if valid == 1 && first == 0xf0 { u8(0x90) } else { u8(0x80) }
			maximum := if valid == 1 && first == 0xed { u8(0x9f) } else if valid == 1 && first == 0xf4 { u8(0x8f) } else { u8(0xbf) }
			if byte < minimum || byte > maximum { break }
			valid++
		}
		if valid == width { bytes << raw[i .. i + width] }
		else { bytes << [u8(0xef), 0xbf, 0xbd] }
		i += valid
	}
	return bytes.bytestr()
}

// fs::MTime adapter. A pre-epoch/unrepresentable value is not persistable.
pub struct MTime {
pub:
	seconds u64
	nanos u32
	persistable bool = true
}
pub struct SerializedEditor implements IClone {
pub:
	abs_path ?PathValue
	contents ?string
	language ?string
	mtime ?MTime
}
pub fn column_count() int { return 6 }

fn bind_optional_text['a](statement &sql.Statement['a], index int, value ?string) ! {
	if text := value { statement.bind_text(index, &text)! } else { statement.bind_null(index)! }
}

pub fn (editor &SerializedEditor) bind['a](statement &sql.Statement['a], start_index int) !int {
	if path := editor.abs_path {
		statement.bind_blob(start_index, &path.raw)!
		statement.bind_text(start_index + 1, &path.display)!
	} else {
		statement.bind_null(start_index)!
		statement.bind_null(start_index + 1)!
	}
	bind_optional_text(statement, start_index + 2, editor.contents)!
	bind_optional_text(statement, start_index + 3, editor.language)!
	if stamp := editor.mtime {
		if stamp.persistable {
			statement.bind_int64(start_index + 4, i64(stamp.seconds))!
			statement.bind_int(start_index + 5, int(stamp.nanos))!
			return start_index + column_count()
		}
	}
	statement.bind_null(start_index + 4)!
	statement.bind_null(start_index + 5)!
	return start_index + column_count()
}

fn optional_text['a](mut statement sql.Statement['a], index int) !TextColumn {
	if statement.column_type(index)! == .null { return TextColumn{} }
	return TextColumn{value: sql.into_column(statement.column_text(index)!)}
}
pub struct TextColumn { pub: value ?string }
pub struct EditorColumn { pub: value SerializedEditor next_index int }

pub fn column['a](mut statement sql.Statement['a], start_index int) !EditorColumn {
	mut path := ?PathValue(none)
	if statement.column_type(start_index)! != .null {
		raw := sql.into_column(statement.column_blob(start_index)!)
		path = path_from_bytes(raw)
	}
	// Rust decodes and discards buffer_path as Option<PathBuf>. It must not
	// change the original path, and its bytes need not pass UTF-8 validation.
	if statement.column_type(start_index + 1)! != .null {
		ignored_path := sql.into_column(statement.column_blob(start_index + 1)!)
		_ = ignored_path
	}
	contents := optional_text(mut statement, start_index + 2)!
	language := optional_text(mut statement, start_index + 3)!
	seconds_present := statement.column_type(start_index + 4)! != .null
	nanos_present := statement.column_type(start_index + 5)! != .null
	mut mtime := ?MTime(none)
	if seconds_present && nanos_present {
		mtime = MTime{seconds: u64(statement.column_int64(start_index + 4)!), nanos: u32(statement.column_int(start_index + 5)!)}
	}
	return EditorColumn{SerializedEditor{path, contents.value, language.value, mtime}, start_index + column_count()}
}

// Real Arc ownership retains the SQLite connection and its serialization lock.
pub struct EditorDb implements IClone { state arc.Arc[DbState] }
@[heap]
struct DbState {
	connection sql.Connection
mut:
	lock DatabaseMutex
}
// Custom cleanup belongs to the lock alone; generated state cleanup must also
// release the owned SQLite connection.
struct DatabaseMutex implements Drop {
mut:
	native sync.Mutex
}
fn (mut owner DatabaseMutex) lock() { owner.native.lock() }
fn (mut owner DatabaseMutex) unlock() { owner.native.unlock() }
fn (mut owner DatabaseMutex) drop() { owner.native.destroy() }
pub fn new_db(connection sql.Connection) EditorDb { return EditorDb{arc.new(DbState{connection: connection})} }
pub fn (db &EditorDb) clone() EditorDb { return EditorDb{db.state.clone()} }
pub fn open_memory() !EditorDb { return new_db(sql.open_memory()!) }

// The host runs migrations once, after WorkspaceDb has created workspaces.
pub fn (db &EditorDb) migrate() ! {
	mut state := unsafe { &DbState(db.state.get()) }
	state.lock.lock()
	defer { state.lock.unlock() }
	// SQLite prepares all statements in a batch up front. Schema-changing
	// migration statements therefore have to be prepared/executed in order.
	for migration in migrations {
		for fragment in migration.split(';') {
			query := fragment.trim_space()
			if query == '' { continue }
			mut statement := sql.prepare(&state.connection, &query)!
			defer { statement.drop() }
			statement.exec()!
		}
	}
}

// Useful to attach WorkspaceDb's schema, or let a host run a schema statement.
pub fn (db &EditorDb) execute(query &string) ! {
	mut state := unsafe { &DbState(db.state.get()) }
	state.lock.lock()
	defer { state.lock.unlock() }
	mut statement := sql.prepare(&state.connection, query)!
	defer { statement.drop() }
	statement.exec()!
}

pub struct FoundEditor { pub: value ?SerializedEditor }
pub struct ScrollPosition { pub: top_row u32 horizontal_offset f64 vertical_offset f64 }
pub struct FoundScroll { pub: value ?ScrollPosition }
pub struct Selection { pub: start u64 end u64 }
pub struct Fold implements IClone {
pub:
	start u64
	end u64
	start_fingerprint ?string
	end_fingerprint ?string
}
pub struct FoldInput implements IClone {
pub:
	start u64
	end u64
	start_fingerprint string
	end_fingerprint string
}

pub fn (db &EditorDb) get_serialized_editor(item_id u64, workspace_id u64) !FoundEditor {
	mut state := unsafe { &DbState(db.state.get()) }
	state.lock.lock()
	defer { state.lock.unlock() }
	mut statement := sql.prepare(&state.connection, &sql_get_serialized_editor)!
	defer { statement.drop() }
	statement.bind_int64(1, i64(item_id))!; statement.bind_int64(2, i64(workspace_id))!
	if statement.step()! != .row { return FoundEditor{} }
	row := column(mut statement, 0)!
	return FoundEditor{value: row.value}
}

pub fn (db &EditorDb) save_serialized_editor(item_id u64, workspace_id u64, editor SerializedEditor) ! {
	mut state := unsafe { &DbState(db.state.get()) }
	state.lock.lock()
	defer { state.lock.unlock() }
	mut statement := sql.prepare(&state.connection, &sql_save_serialized_editor)!
	defer { statement.drop() }
	statement.bind_int64(1, i64(item_id))!; statement.bind_int64(2, i64(workspace_id))!
	editor.bind(&statement, 3)!
	statement.exec()!
}

// Returns the scroll top row, and offset
pub fn (db &EditorDb) get_scroll_position(item_id u64, workspace_id u64) !FoundScroll {
	mut state := unsafe { &DbState(db.state.get()) }
	state.lock.lock(); defer { state.lock.unlock() }
	mut statement := sql.prepare(&state.connection, &sql_get_scroll_position)!
	defer { statement.drop() }
	statement.bind_int64(1, i64(item_id))!; statement.bind_int64(2, i64(workspace_id))!
	if statement.step()! != .row { return FoundScroll{} }
	return FoundScroll{value: ScrollPosition{u32(statement.column_int64(0)!), statement.column_double(1)!, statement.column_double(2)!}}
}

pub fn (db &EditorDb) save_scroll_position(item_id u64, workspace_id u64, top_row u32, vertical_offset f64, horizontal_offset f64) ! {
	mut state := unsafe { &DbState(db.state.get()) }
	state.lock.lock(); defer { state.lock.unlock() }
	mut statement := sql.prepare(&state.connection, &sql_save_scroll_position)!
	defer { statement.drop() }
	statement.bind_int64(1, i64(item_id))!; statement.bind_int64(2, i64(workspace_id))!
	statement.bind_int64(3, i64(top_row))!
	// Preserve query!'s argument order and original numbered placeholders.
	statement.bind_double(4, vertical_offset)!; statement.bind_double(5, horizontal_offset)!
	statement.exec()!
}

pub fn (db &EditorDb) get_editor_selections(editor_id u64, workspace_id u64) ![]Selection {
	mut state := unsafe { &DbState(db.state.get()) }
	state.lock.lock(); defer { state.lock.unlock() }
	mut statement := sql.prepare(&state.connection, &sql_get_editor_selections)!
	defer { statement.drop() }
	statement.bind_int64(1, i64(editor_id))!; statement.bind_int64(2, i64(workspace_id))!
	mut result := []Selection{}
	for statement.step()! == .row { result << Selection{u64(statement.column_int64(0)!), u64(statement.column_int64(1)!)} }
	return result
}

fn read_folds['a](mut statement sql.Statement['a]) ![]Fold {
	mut result := []Fold{}
	for statement.step()! == .row {
		start := u64(statement.column_int64(0)!)
		end := u64(statement.column_int64(1)!)
		start_fp := optional_text(mut statement, 2)!
		end_fp := optional_text(mut statement, 3)!
		result << Fold{start, end, start_fp.value, end_fp.value}
	}
	return result
}

pub fn (db &EditorDb) get_editor_folds(editor_id u64, workspace_id u64) ![]Fold {
	mut state := unsafe { &DbState(db.state.get()) }
	state.lock.lock(); defer { state.lock.unlock() }
	mut statement := sql.prepare(&state.connection, &sql_get_editor_folds)!
	defer { statement.drop() }
	statement.bind_int64(1, i64(editor_id))!; statement.bind_int64(2, i64(workspace_id))!
	return read_folds(mut statement)
}

pub fn (db &EditorDb) get_file_folds(workspace_id u64, path &PathValue) ![]Fold {
	mut state := unsafe { &DbState(db.state.get()) }
	state.lock.lock(); defer { state.lock.unlock() }
	mut statement := sql.prepare(&state.connection, &sql_get_file_folds)!
	defer { statement.drop() }
	statement.bind_int64(1, i64(workspace_id))!; statement.bind_blob(2, &path.raw)!
	return read_folds(mut statement)
}

pub fn (db &EditorDb) save_editor_selections(editor_id u64, workspace_id u64, selections []Selection) ! {
	mut last_selection := 0
	for last_selection < selections.len {
		first_selection := last_selection
		last_selection = math.min(selections.len, first_selection + max_query_placeholders / 4)
		count := last_selection - first_selection
		placeholders := []string{len: count, init: '(?1, ?2, ?, ?)'}.join(', ')
		query := 'DELETE FROM editor_selections WHERE editor_id = ?1 AND workspace_id = ?2;\nINSERT OR IGNORE INTO editor_selections (editor_id, workspace_id, start, end) VALUES ${placeholders};'
		mut state := unsafe { &DbState(db.state.get()) }
		state.lock.lock()
		defer { state.lock.unlock() }
		mut statement := sql.prepare(&state.connection, &query)!
		defer { statement.drop() }
		statement.bind_int64(1, i64(editor_id))!; statement.bind_int64(2, i64(workspace_id))!
		mut index := 3
		for selection in selections[first_selection .. last_selection] {
			statement.bind_int64(index, i64(selection.start))!; index++
			statement.bind_int64(index, i64(selection.end))!; index++
		}
		statement.exec()!
	}
}

pub fn (db &EditorDb) save_file_folds(workspace_id u64, path arc.Arc[PathValue], folds []FoldInput) ! {
	mut retained_path := path
	defer { retained_path.drop() }
	mut state := unsafe { &DbState(db.state.get()) }
	state.lock.lock(); defer { state.lock.unlock() }
	// Clear existing folds for this file
	delete_sql := 'DELETE FROM file_folds WHERE workspace_id = ?1 AND path = ?2;'
	mut deletion := sql.prepare(&state.connection, &delete_sql)!
	defer { deletion.drop() }
	deletion.bind_int64(1, i64(workspace_id))!; deletion.bind_blob(2, &retained_path.get().raw)!
	deletion.exec()!
	// Insert each fold (matches breakpoints pattern)
	insert_sql := 'INSERT INTO file_folds (workspace_id, path, start, end, start_fingerprint, end_fingerprint) VALUES (?1, ?2, ?3, ?4, ?5, ?6);'
	for fold in folds {
		mut statement := sql.prepare(&state.connection, &insert_sql)!
		defer { statement.drop() }
		statement.bind_int64(1, i64(workspace_id))!; statement.bind_blob(2, &retained_path.get().raw)!
		statement.bind_int64(3, i64(fold.start))!; statement.bind_int64(4, i64(fold.end))!
		statement.bind_text(5, &fold.start_fingerprint)!; statement.bind_text(6, &fold.end_fingerprint)!
		statement.exec()!
	}
}

pub fn (db &EditorDb) delete_file_folds(workspace_id u64, path arc.Arc[PathValue]) ! {
	mut retained_path := path
	defer { retained_path.drop() }
	mut state := unsafe { &DbState(db.state.get()) }
	state.lock.lock(); defer { state.lock.unlock() }
	query := 'DELETE FROM file_folds WHERE workspace_id = ?1 AND path = ?2;'
	mut statement := sql.prepare(&state.connection, &query)!
	defer { statement.drop() }
	statement.bind_int64(1, i64(workspace_id))!; statement.bind_blob(2, &retained_path.get().raw)!
	statement.exec()!
}
