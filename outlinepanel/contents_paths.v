// SPDX-License-Identifier: GPL-3.0-or-later
module outlinepanel

// RelPath is an external, validated POSIX path. These component operations
// preserve its empty root instead of treating a mere string prefix as a parent.
fn contents_parent(path string) ?string {
	if path.len == 0 { return none }
	index := path.last_index('/') or { return '' }
	return path[..index].clone()
}

fn contents_components(path string) []string {
	if path.len == 0 { return []string{} }
	return path.split('/')
}

fn contents_starts_with(path string, prefix string) bool {
	return prefix.len == 0 || path == prefix || path.starts_with(prefix + '/')
}

fn contents_ancestor_directories(path string) []string {
	mut result := []string{}
	mut current := path.clone()
	for {
		parent := contents_parent(current.clone()) or { break }
		result << parent.clone()
		current = parent.clone()
	}
	result.reverse_in_place()
	return result
}

fn contents_directory_key(worktree_id u64, path string) string {
	return '${worktree_id}:${path.len}:${path}'
}

pub fn (panel &OutlinePanel) buffer_snapshot_for_id(buffer_id u64, cx &OutlineContext) ?BufferSnapshot {
	editor_id := panel.active_editor() or { return none }
	editor := cx.editor(editor_id) or { return none }
	return editor.buffer.buffer_for_id(buffer_id)
}

pub fn (panel &OutlinePanel) abs_path(entry &PanelEntry, cx &OutlineContext) ?string {
	match entry.kind {
		.fs {
			if entry.fs.kind == .directory {
				worktree := cx.worktree(entry.fs.directory.worktree_id) or { return none }
				return worktree.absolutize(entry.fs.directory.entry.path)
			}
			buffer_id := entry.fs.buffer_id() or { return none }
			buffer := panel.buffer_snapshot_for_id(buffer_id, cx) or { return none }
			file := buffer.file or { return none }
			if !file.is_project { return none }
			worktree := cx.worktree(file.worktree_id) or { return none }
			return worktree.absolutize(file.path)
		}
		.folded_dirs {
			if entry.folded.entries.len == 0 { return none }
			worktree := cx.worktree(entry.folded.worktree_id) or { return none }
			return worktree.absolutize(entry.folded.entries.last().path)
		}
		else { return none }
	}
}

pub fn (panel &OutlinePanel) relative_path(entry &FsEntry, cx &OutlineContext) ?string {
	return match entry.kind {
		.directory { entry.directory.entry.path.clone() }
		.file { entry.file.entry.path.clone() }
		.external_file {
			buffer := panel.buffer_snapshot_for_id(entry.external_file.buffer_id, cx) or { return none }
			file := buffer.file or { return none }
			file.path.clone()
		}
	}
}

pub fn (panel &OutlinePanel) dir_names_string(entries []FsEntryPath, worktree_id u64, cx &OutlineContext) string {
	mut names := []string{}
	for entry in entries { names << panel.entry_name(worktree_id, &entry, cx) }
	// PathBuf collection in the source uses the host platform's separator.
	return names.join(cx.path_separator)
}

pub fn (panel &OutlinePanel) query(cx &OutlineContext) ?string {
	editor := cx.editor(panel.filter_editor) or { return none }
	query := editor.buffer.text.clone()
	if query.trim_space().len == 0 { return none }
	return query
}

pub fn (panel &OutlinePanel) is_expanded(entry &FsEntry) bool {
	collapsed := match entry.kind {
		.external_file {
			CollapsedEntry{ kind: .external_file, buffer_id: entry.external_file.buffer_id }
		}
		.file {
			CollapsedEntry{ kind: .file, worktree_id: entry.file.worktree_id, buffer_id: entry.file.buffer_id }
		}
		.directory {
			CollapsedEntry{ kind: .dir, worktree_id: entry.directory.worktree_id, path: entry.directory.entry.path.clone() }
		}
	}
	return !panel.is_collapsed(collapsed)
}

pub fn (panel &OutlinePanel) buffers_inside_directory(worktree_id u64, directory &FsEntryPath) map[u64]bool {
	mut result := map[u64]bool{}
	for entry in panel.fs_entries {
		if entry.kind == .file && entry.file.worktree_id == worktree_id && entry.file.entry.path != directory.path && contents_starts_with(entry.file.entry.path, directory.path) {
			result[entry.file.buffer_id] = true
		}
	}
	return result
}
