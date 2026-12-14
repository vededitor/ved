// SPDX-License-Identifier: GPL-3.0-or-later
module gitgraph

import modules.project.gitstore

// Rust: git_graph.rs:226 ChangedFileEntry::from_commit_file
pub fn changed_file_from_commit_file(file &gitstore.CommitFile) ChangedFileEntry {
	path := file.path.trim_right('/')
	parts := path.split('/')
	name := if parts.len > 0 { parts.last().clone() } else { '' }
	directory := if parts.len > 1 { parts[..parts.len - 1].join('/') } else { '' }
	status := if file.old_text == none && file.new_text != none {
		FileChangeStatus.added
	} else if file.old_text != none && file.new_text == none {
		FileChangeStatus.deleted
	} else {
		FileChangeStatus.modified
	}
	return ChangedFileEntry{ status: status, index_status: status, file_name: name, dir_path: directory, repo_path: file.path.clone() }
}

// Rust: git_graph.rs:259 ChangedFileEntry::open_in_commit_view
pub fn (entry &ChangedFileEntry) open_in_commit_view(commit_sha string, repository WeakEntity, workspace WeakEntity, mut cx Host) {
	cx.request(NativeRequest{
		operation:       .open_commit_view
		sha:             commit_sha.clone()
		weak_repository: repository
		weak_workspace:  workspace
		file_filter:     entry.repo_path.clone()
	})
}

// Rust: git_graph.rs:280 ChangedFileEntry::render
pub fn (entry &ChangedFileEntry) render(ix int, depth int, directory_label ?string, commit_sha string, repository WeakEntity, workspace WeakEntity) UiElement {
	mut result := UiElement{
		kind:         'list_item'
		id:           'changed-file-${ix}'
		index:        ix
		depth:        depth
		icon:         entry.status.str()
		styles:       {
			'spacing':     'sparse'
			'indent_step': '${tree_indent}'
		}
		tooltip:      'View Changes'
		tooltip_meta: if entry.dir_path == '' {
			entry.file_name.clone()
		} else {
			'${entry.dir_path}/${entry.file_name}'
		}
		children:     [UiElement{
			kind:   'label'
			text:   entry.file_name.clone()
			styles: {
				'size':     'small'
				'truncate': 'true'
			}
		}]
		bindings:     [UiBinding{
			event:    'click'
			action:   'open_changed_file'
			text:     commit_sha.clone()
			path:     entry.repo_path.clone()
			weak:     repository
			focus_id: workspace.id
		}]
	}
	if label := directory_label {
		result.children << UiElement{
			kind:   'label'
			text:   label.clone()
			styles: {
				'size':     'small'
				'color':    'muted'
				'truncate': 'start'
			}
		}
	}
	return result
}

// Rust: git_graph.rs:347 ChangedFilesViewMode::toggled
pub fn (mode ChangedFilesViewMode) toggled() ChangedFilesViewMode {
	return if mode == .flat { .tree } else { .flat }
}

// Rust: git_graph.rs:354 ChangedFilesViewMode::is_tree
pub fn (mode ChangedFilesViewMode) is_tree() bool { return mode == .tree }

// Rust: git_graph.rs:367 ChangedFileDirectoryEntry::render
pub fn (entry &ChangedFileDirectoryEntry) render(ix int, graph WeakEntity, cx &Host) UiElement {
	icon := cx.folder_icons['${entry.path}:${entry.expanded}'] or {
		if entry.expanded {
			'folder_open'
		} else {
			'folder'
		}
	}
	return UiElement{
		kind:         'list_item'
		id:           'changed-file-dir-${ix}'
		index:        ix
		depth:        entry.depth
		icon:         icon
		text:         entry.name.clone()
		styles:       {
			'spacing':     'sparse'
			'indent_step': '${tree_indent}'
			'icon_size':   'small'
			'icon_color':  'muted'
			'label_size':  'small'
			'label_color': 'muted'
			'truncate':    'true'
		}
		tooltip:      'Toggle Folder'
		tooltip_meta: entry.name.clone()
		bindings:     [UiBinding{ event: 'click', action: 'toggle_directory', weak: graph, path: entry.path.clone(), flag: !entry.expanded }]
	}
}

// Rust: git_graph.rs:422 build_changed_file_tree_entries
pub fn build_changed_file_tree_entries(files []ChangedFileEntry, expanded_dirs &map[string]bool) []ChangedFileTreeEntry {
	mut sorted_files := files.clone()
	sorted_files.sort(a.repo_path < b.repo_path)
	mut nodes := [ChangedFileTreeNode{}]
	for file in sorted_files {
		components := file.repo_path.split('/').filter(it != '')
		if components.len == 0 {
			nodes[0].files << file.clone()
			continue
		}
		mut current := 0
		mut current_path := ''
		for ix, component in components {
			if ix == components.len - 1 {
				nodes[current].files << file.clone()
			} else {
				if current_path.len > 0 { current_path += '/' }
				current_path += component
				dir_path := gitstore.repo_path_from_proto(current_path.clone()) or { continue }
				if component in nodes[current].children {
					current = nodes[current].children[component]
				} else {
					child := nodes.len
					nodes << ChangedFileTreeNode{ name: component.clone(), path: dir_path }
					nodes[current].children[component] = child
					current = child
				}
			}
		}
	}
	return flatten_changed_file_tree(nodes, 0, 0, expanded_dirs)
}

// Rust: git_graph.rs:468 flatten_changed_file_tree
pub fn flatten_changed_file_tree(nodes &[]ChangedFileTreeNode, node_index int, depth int, expanded_dirs &map[string]bool) []ChangedFileTreeEntry {
	mut entries := []ChangedFileTreeEntry{}
	mut names := nodes[node_index].children.keys()
	names.sort()
	for name in names {
		child := nodes[node_index].children[name]
		chain := compact_changed_file_directory_chain(nodes, child)
		path := nodes[chain.terminal].path or { nodes[child].path or { continue } }
		expanded := expanded_dirs[path] or { true }
		children := flatten_changed_file_tree(nodes, chain.terminal, depth + 1, expanded_dirs)
		entries << ChangedFileTreeEntry{ is_directory: true, directory: ChangedFileDirectoryEntry{ path: path.clone(), name: chain.name.clone(), depth: depth, expanded: expanded }, depth: depth }
		if expanded { entries << children }
	}
	for file in nodes[node_index].files {
		entries << ChangedFileTreeEntry{ entry: file.clone(), depth: depth }
	}
	return entries
}

pub struct CompactedDirectory implements IClone {
pub:
	terminal int
	name     string
}

// Rust: git_graph.rs:504 compact_changed_file_directory_chain
pub fn compact_changed_file_directory_chain(nodes &[]ChangedFileTreeNode, start int) CompactedDirectory {
	mut node := start
	mut parts := [nodes[node].name.clone()]
	for nodes[node].files.len == 0 && nodes[node].children.len == 1 {
		children := nodes[node].children.values()
		if children.len == 0 { continue }
		child := children[0]
		if nodes[child].path == none { break }
		parts << nodes[child].name.clone()
		node = child
	}
	return CompactedDirectory{node, parts.join('/')}
}

pub fn (snapshot &ChangedFilesListSnapshot) render_range(start int, end int, cx &Host) []UiElement {
	mut rows := []UiElement{}
	for ix in start .. end {
		if snapshot.is_tree {
			if ix < 0 || ix >= snapshot.tree.len { continue }
			entry := snapshot.tree[ix].clone()
			if entry.is_directory {
				rows << entry.directory.render(ix, snapshot.graph, cx)
			} else {
				rows << entry.entry.render(ix, entry.depth, none, snapshot.commit_sha, snapshot.repository, snapshot.workspace)
			}
		} else {
			if ix < 0 || ix >= snapshot.flat.len { continue }
			entry := snapshot.flat[ix].clone()
			directory_label := if entry.dir_path != '' {
				?string(entry.dir_path.clone())
			} else {
				none
			}
			rows << entry.render(ix, 0, directory_label, snapshot.commit_sha, snapshot.repository, snapshot.workspace)
		}
	}
	return rows
}

pub fn (snapshot &ChangedFilesListSnapshot) compute_indents(start int, end int) []int {
	mut result := []int{}
	for ix in start .. end {
		result << if ix >= 0 && ix < snapshot.tree.len { snapshot.tree[ix].depth } else { 0 }
	}
	return result
}

// Rust: git_graph.rs:1373 compute_diff_stats. The sibling line_diff result is
// represented by typed per-file hunks; no absent hunk reply means zero changes.
pub struct LineDiffHunk {
pub:
	old_start int
	old_end   int
	new_start int
	new_end   int
}

pub struct LineDiffResult implements IClone {
pub:
	old_text string
	new_text string
	hunks    []LineDiffHunk
}

pub fn compute_diff_stats(diff &gitstore.CommitDiff, file_hunks []LineDiffResult) !DiffStats {
	if file_hunks.len != diff.files.len {
		return error('line_diff results missing for commit files')
	}
	mut stats := DiffStats{}
	for ix, file in diff.files {
		old_text := file.old_text or { '' }
		new_text := file.new_text or { '' }
		if file_hunks[ix].old_text != old_text || file_hunks[ix].new_text != new_text {
			return error('line_diff result does not match captured file text')
		}
		for hunk in file_hunks[ix].hunks {
			stats.added += hunk.new_end - hunk.new_start
			stats.removed += hunk.old_end - hunk.old_start
		}
	}
	return stats
}
