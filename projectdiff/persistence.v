// SPDX-License-Identifier: GPL-3.0-or-later
module projectdiff

import json2

pub const database_domain = 'ProjectDiffDb'
pub const database_dependencies = ['WorkspaceDb']

// Legacy databases stored branch diffs under the "ProjectDiff" item
// kind, disambiguated by the `diff_base` column. Step 1 rewrites those
// item kinds so that each diff view owns its serialized kind.
pub const migrations = [
	'CREATE TABLE project_diffs(
		workspace_id INTEGER,
		item_id INTEGER UNIQUE,
		diff_base TEXT,
		PRIMARY KEY(workspace_id, item_id),
		FOREIGN KEY(workspace_id) REFERENCES workspaces(workspace_id)
		ON DELETE CASCADE
	) STRICT;',
	"UPDATE items SET kind = 'BranchDiff'
	WHERE kind = 'ProjectDiff' AND EXISTS (
		SELECT 1 FROM project_diffs
		WHERE project_diffs.item_id = items.item_id
		AND project_diffs.workspace_id = items.workspace_id
		AND project_diffs.diff_base LIKE '{\"Merge\"%'
	);",
]
pub const save_diff_base_sql = 'INSERT OR REPLACE INTO project_diffs(item_id, workspace_id, diff_base) VALUES (?, ?, ?)'
pub const get_diff_base_sql = 'SELECT diff_base FROM project_diffs WHERE item_id = ? AND workspace_id = ?'

// This is the externally tagged serde representation of DiffBase from the
// pinned diff_buffer_list.rs. Strings are escaped by the current V JSON codec.
pub fn encode_diff_base(base &DiffBase) string {
	return match base.kind {
		.head { '"Head"'.to_owned() }
		.index { '"Index"'.to_owned() }
		.staged { '"Staged"'.to_owned() }
		.merge {
			encoded := json2.encode(base.base_ref.clone())
			'{"Merge":{"base_ref":' + encoded + '}}'
		}
	}
}

pub fn decode_diff_base(encoded &string) !DiffBase {
	value := json2.parse(encoded.clone())!
	if value is string {
		return match value {
			'Head' { DiffBase{ kind: .head } }
			'Index' { DiffBase{ kind: .index } }
			'Staged' { DiffBase{ kind: .staged } }
			else { return error('unknown DiffBase variant') }
		}
	}
	if value !is map[string]json2.Any { return error('expected externally tagged DiffBase') }
	object := value.as_map()
	if object.len != 1 { return error('expected one DiffBase variant') }
	merge := object['Merge'] or { return error('unknown DiffBase variant') }
	if merge !is map[string]json2.Any { return error('expected Merge fields') }
	fields := merge.as_map()
	base_ref := fields['base_ref'] or { return error('missing field base_ref') }
	if base_ref !is string { return error('base_ref must be a string') }
	return DiffBase{ kind: .merge, base_ref: base_ref.str() }
}

// A pending database write owns its payload until the adapter has consumed it.
pub struct SaveDiffBaseTask implements Owned {
	item_id u64
	workspace_id u64
	base DiffBase
}

pub fn save_project_diff_base(item_id u64, workspace_id u64, base DiffBase) SaveDiffBaseTask {
	return SaveDiffBaseTask{ item_id: item_id, workspace_id: workspace_id, base: base }
}

pub fn complete_save_project_diff_base(task SaveDiffBaseTask, host &Host) ! {
	encoded := encode_diff_base(&task.base)
	host.database_write(&save_diff_base_sql, task.item_id, task.workspace_id, &encoded) or {
		return error('exec_bound failed to execute or parse for: ${save_diff_base_sql}: ${err.msg()}')
	}
}

pub fn get_project_diff_base(item_id u64, workspace_id u64, host &Host) !DiffBase {
	rows := host.database_read(&get_diff_base_sql, item_id, workspace_id) or {
		return error('Error in get_diff_base, select_row_bound failed to execute or parse for: ${get_diff_base_sql}: ${err.msg()}')
	}
	assert rows.len <= 1
	if rows.len == 0 { return DiffBase{ kind: .head } }
	return decode_diff_base(&rows[0]) or {
		return error('deserializing diff base: ${err.msg()}')
	}
}
