// SPDX-License-Identifier: GPL-3.0-or-later
module markdownpreview

// The Rust Domain and query! macros are concrete SQL, not opaque macro stubs.
pub const database_domain = 'MarkdownPreviewDb'
pub const database_dependencies = ['WorkspaceDb']
pub const migration_sql = 'CREATE TABLE markdown_previews (
    workspace_id INTEGER,
    item_id INTEGER,
    abs_path BLOB,
    mode INTEGER NOT NULL DEFAULT 0,
    PRIMARY KEY(workspace_id, item_id),
    FOREIGN KEY(workspace_id) REFERENCES workspaces(workspace_id)
    ON DELETE CASCADE
) STRICT;'
pub const save_preview_sql = 'INSERT OR REPLACE INTO markdown_previews(item_id, workspace_id, abs_path, mode)
VALUES (?, ?, ?, ?)'
pub const get_preview_sql = 'SELECT abs_path, mode
FROM markdown_previews
WHERE item_id = ? AND workspace_id = ?'

pub fn serialized_item_kind() string { return 'MarkdownPreviewView' }

pub fn save_preview(host &Host, item_id u64, workspace_id u64, path string, mode i64) ! {
	row := PreviewRow{ item_id: item_id, workspace_id: workspace_id, abs_path: path, mode: mode }
	host.database_write(&save_preview_sql, &row)!
}

pub fn get_preview(host &Host, item_id u64, workspace_id u64) ![]PreviewRecord {
	records := host.database_read(&get_preview_sql, item_id, workspace_id)!
	assert records.len <= 1
	return records
}

// Invoke on the host's window task executor. After this database read the
// request owns the project and asks for find_or_create_worktree(path, false)
// followed by open_buffer; completion constructs the native Editor and view.
pub fn deserialize(host &Host, project NativeHandle, workspace WeakHandle, workspace_id u64, item_id u64) !Request {
	mut records := get_preview(host, item_id, workspace_id)!
	if records.len == 0 { return error('No markdown preview entry found') }
	record := records.pop()
	return Request{ kind: .deserialize, owners: [project], workspace: [workspace], workspace_id: workspace_id, item_id: item_id, path: record.abs_path.clone(), mode: from_db(record.mode) }
}

pub fn complete_deserialize(workspace &WorkspaceState, request &Request, buffer OpenedBuffer) !MarkdownPreviewView {
	if request.kind != .deserialize || request.workspace.len != 1 || request.workspace[0].id != workspace.handle.id {
		return error('invalid preview deserialize continuation')
	}
	editor := workspace.host.create_editor(&buffer, &workspace.project)!
	return create_view(workspace, editor, request.mode)
}

pub fn cleanup(workspace_id u64, alive_items []u64) Request {
	return Request{ kind: .cleanup, workspace_id: workspace_id, alive_items: alive_items, path: 'markdown_previews' }
}

pub fn serialize(view &MarkdownPreviewView, workspace &WorkspaceState, item_id u64) []Request {
	workspace_id := workspace.database_id or { return []Request{} }
	if view.active_editor.len != 1 || !view.active_editor[0].singleton || !view.active_editor[0].file_exists || view.active_editor[0].file_path.len != 1 {
		return []Request{}
	}
	for i in 0 .. workspace.project.worktrees.len {
		if workspace.project.worktrees[i].id == view.active_editor[0].file_path[0].worktree_id {
			path := join_path(&workspace.project.worktrees[i].root, &view.active_editor[0].file_path[0].path, workspace.project.worktrees[i].path_style)
			return [Request{ kind: .serialize, item_id: item_id, workspace_id: workspace_id, path: path, mode: view.mode }]
		}
	}
	return []Request{}
}

pub fn execute_serialize(request Request, host &Host) ! {
	if request.kind != .serialize { return error('invalid serialization request') }
	save_preview(host, request.item_id, request.workspace_id, request.path.clone(), to_db(request.mode))!
}

pub fn should_serialize(_ MarkdownPreviewEvent) bool { return true }
