// SPDX-License-Identifier: GPL-3.0-or-later
// Translated from crates/command_palette/src/persistence.rs at
// 1ee5d079e0c70319134f3579db345be210b808bb (top1000 rank 985).
module commandpalettepersistence

import db.sqlite
import strconv

pub const domain_name = 'CommandPaletteDB'
pub const migration = 'CREATE TABLE IF NOT EXISTS command_invocations(
	id INTEGER PRIMARY KEY AUTOINCREMENT,
	command_name TEXT NOT NULL,
	user_query TEXT NOT NULL,
	last_invoked INTEGER DEFAULT (unixepoch()) NOT NULL
) STRICT;'

pub struct SerializedCommandUsage implements IClone {
pub:
	command_name string
	invocations u16
	last_invoked i64
}

// Column conversion preserves the source's checked u16 and timestamp bounds.
pub fn column(row &sqlite.Row, start_index int) !(SerializedCommandUsage, int) {
	if start_index < 0 || start_index + 3 > row.vals.len {
		return error('command usage row has fewer than three columns')
	}
	command_name := row.vals[start_index].clone()
	invocations := strconv.parse_uint(row.vals[start_index + 1], 10, 16)!
	last_invoked := strconv.parse_int(row.vals[start_index + 2], 10, 64)!
	// time::OffsetDateTime accepts years -9999 through 9999 without large-dates.
	if last_invoked < i64(-377705116800) || last_invoked > i64(253402300799) {
		return error('timestamp is outside OffsetDateTime range')
	}
	return SerializedCommandUsage{command_name, u16(invocations), last_invoked}, start_index + 3
}

// A unique owner replaces the external ThreadSafeConnection wrapper. Mutable
// writes exclude concurrent borrows; the SQLite handle is closed at scope exit.
pub struct CommandPaletteDB implements Owned, Drop {
mut:
	connection sqlite.DB
}

pub fn open(path &string) !CommandPaletteDB {
	mut connection := sqlite.connect(*path)!
	connection.exec(migration) or {
		connection.close() or {}
		return err
	}
	return CommandPaletteDB{connection: connection}
}

pub fn (mut db CommandPaletteDB) drop() {
	if db.connection.is_open {
		db.connection.close() or {}
	}
}

pub fn (mut db CommandPaletteDB) write_command_invocation(command_name string, user_query string) ! {
	db.write_command_invocation_internal(command_name, user_query)!
}

pub fn (mut db CommandPaletteDB) delete_command_history(command_name string) ! {
	db.connection.exec_param('DELETE FROM command_invocations WHERE command_name = (?)', command_name)!
}

pub struct UsageResult {
 pub:
 value ?SerializedCommandUsage
}

pub fn (db &CommandPaletteDB) get_command_usage(command &string) !UsageResult {
	rows := db.connection.exec_param('SELECT command_name, COUNT(1), MAX(last_invoked)
		FROM command_invocations WHERE command_name=(?) GROUP BY command_name', *command)!
	if rows.len == 0 {
		return UsageResult{}
	}
	usage, _ := column(&rows[0], 0)!
	return UsageResult{value: usage}
}

fn (mut db CommandPaletteDB) write_command_invocation_internal(command_name string, user_query string) ! {
	db.connection.exec_param2('INSERT INTO command_invocations (command_name, user_query) VALUES ((?), (?))',
		command_name, user_query)!
	// Preserve the exact SQL behavior: remove one oldest id only when over 1000.
	db.connection.exec('DELETE FROM command_invocations WHERE id IN
		(SELECT MIN(id) FROM command_invocations HAVING COUNT(1) > 1000)')!
}

pub fn (db &CommandPaletteDB) list_commands_used() ![]SerializedCommandUsage {
	rows := db.connection.exec('SELECT command_name, COUNT(1), MAX(last_invoked)
		FROM command_invocations GROUP BY command_name ORDER BY COUNT(1) DESC')!
	mut usages := []SerializedCommandUsage{cap: rows.len}
	for row in rows {
		usage, _ := column(&row, 0)!
		usages << usage
	}
	return usages
}

pub fn (db &CommandPaletteDB) list_recent_queries() ![]string {
	rows := db.connection.exec('SELECT user_query FROM command_invocations
		WHERE user_query != "" GROUP BY user_query ORDER BY MAX(last_invoked) ASC')!
	mut queries := []string{cap: rows.len}
	for row in rows {
		queries << row.vals[0].clone()
	}
	return queries
}
