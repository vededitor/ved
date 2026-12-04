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
	// Parsing validates syntax before the span scanner below. Keep raw object
	// entries too: parsing into a map alone would hide duplicate serde fields.
	value := json2.parse(encoded.clone())!
	if value is string {
		return decode_unit_diff_base(value.str())
	}
	if value !is map[string]json2.Any { return error('expected externally tagged DiffBase') }
	variants := json_object_fields(encoded)!
	if variants.len != 1 { return error('expected one DiffBase variant') }
	variant := &variants[0]
	if variant.name != 'Merge' {
		unit := decode_unit_diff_base(variant.name.clone())!
		if variant.value.trim_space() != 'null' { return error('expected null for unit DiffBase variant') }
		return unit
	}
	payload := json2.parse(variant.value.clone())!
	if payload is []json2.Any {
		// serde's struct visitor also accepts its one field as a sequence.
		fields := payload.as_array()
		if fields.len != 1 { return error('Merge expects one field') }
		field := fields[0]
		if field !is string { return error('base_ref must be a string') }
		return DiffBase{ kind: .merge, base_ref: field.str() }
	}
	if payload !is map[string]json2.Any { return error('expected Merge fields') }
	fields := json_object_fields(&variant.value)!
	mut base_ref_fields := []string{}
	for field in fields {
		if field.name == 'base_ref' { base_ref_fields << field.value.clone() }
	}
	if base_ref_fields.len == 0 { return error('missing field base_ref') }
	if base_ref_fields.len > 1 { return error('duplicate field base_ref') }
	base_ref := json2.parse(base_ref_fields[0].clone())!
	if base_ref !is string { return error('base_ref must be a string') }
	return DiffBase{ kind: .merge, base_ref: base_ref.str() }
}

fn decode_unit_diff_base(name string) !DiffBase {
	return match name {
		'Head' { DiffBase{ kind: .head } }
		'Index' { DiffBase{ kind: .index } }
		'Staged' { DiffBase{ kind: .staged } }
		else { return error('unknown DiffBase variant') }
	}
}

struct JsonField {
	name string
	value string
}

// The input has already passed json2.parse. This scanner only keeps duplicate
// top-level keys and exact value spans; it never implements JSON unescaping.
fn json_object_fields(input &string) ![]JsonField {
	text := input.trim_space()
	if text.len < 2 || text[0] != 123 || text[text.len - 1] != 125 {
		return error('expected JSON object')
	}
	mut fields := []JsonField{}
	mut at := 1
	for at < text.len - 1 {
		for at < text.len && text[at] in [u8(32), 9, 10, 13] { at++ }
		if text[at] == 125 { break }
		key_start := at
		at++
		for at < text.len {
			if text[at] == 92 { at += 2; continue }
			if text[at] == 34 { at++; break }
			at++
		}
		name := json2.decode[string](text[key_start..at], strict: true)!
		for at < text.len && text[at] in [u8(32), 9, 10, 13] { at++ }
		at++ // validated colon
		value_start := at
		mut depth := 0
		mut quoted := false
		for at < text.len {
			c := text[at]
			if quoted {
				if c == 92 { at += 2; continue }
				if c == 34 { quoted = false }
			} else {
				if c == 34 { quoted = true }
				if c == 123 || c == 91 { depth++ }
				if c == 125 || c == 93 {
					if depth == 0 { break }
					depth--
				}
				if c == 44 && depth == 0 { break }
			}
			at++
		}
		fields << JsonField{ name: name, value: text[value_start..at] }
		if at < text.len && text[at] == 44 { at++ }
	}
	return fields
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
