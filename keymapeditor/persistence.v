// SPDX-License-Identifier: GPL-3.0-or-later
module keymapeditor

pub const database_domain = 'KeybindingEditorDb'
pub const database_dependencies = ['WorkspaceDb']
pub const migration_sql = 'CREATE TABLE keybinding_editors (
 workspace_id INTEGER,
 item_id INTEGER UNIQUE,
 PRIMARY KEY(workspace_id, item_id),
 FOREIGN KEY(workspace_id) REFERENCES workspaces(workspace_id)
 ON DELETE CASCADE
) STRICT;'
pub const save_keybinding_editor_sql = 'INSERT OR REPLACE INTO keybinding_editors(item_id, workspace_id) VALUES (?, ?)'
pub const get_keybinding_editor_sql = 'SELECT item_id FROM keybinding_editors WHERE item_id = ? AND workspace_id = ?'

pub fn save_keybinding_editor(item_id u64, workspace_id u64, host &Host) ! {
	request := SqlRequest{ sql: save_keybinding_editor_sql, item_id: item_id, workspace_id: workspace_id }
	host.sql_execute(&request)!
}

pub fn get_keybinding_editor(item_id u64, workspace_id u64, host &Host) ![]u64 {
	request := SqlRequest{ sql: get_keybinding_editor_sql, item_id: item_id, workspace_id: workspace_id }
	return host.sql_lookup(&request)
}

pub fn serialized_item_kind() string { return 'KeymapEditor' }

pub fn cleanup(workspace_id u64, alive_items []u64, host &Host) ! {
	request := SqlRequest{ workspace_id: workspace_id, alive_items: alive_items }
	table := 'keybinding_editors'
	host.cleanup_items(&request, &table)!
}

pub fn deserialize(workspace WeakHandle, workspace_id u64, item_id u64, host &Host) !KeymapEditor {
	found := get_keybinding_editor(item_id, workspace_id, host)!
	if found.len == 0 { return error('No keybinding editor to deserialize') }
	return new_keymap_editor(workspace, host)
}

pub fn serialize(workspace_id ?u64, item_id u64, host &Host) !bool {
	id := workspace_id or { return false }
	save_keybinding_editor(item_id, id, host)!
	return true
}

pub fn should_serialize() bool { return false }
