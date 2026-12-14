// SPDX-License-Identifier: GPL-3.0-or-later
module projectcore

pub fn (project &Project) create_entry(path ProjectPath, directory bool) !CreatedEntry {
	tree := project.worktree_for_id(path.worktree_id) or { return error('No worktree for path ${path}') }
	reply := project.call(.worktree, .create_entry, NativeRequest{ id: tree.id, path: path, flag: directory })!
	return reply.created_entry.clone()
}

// project.rs adapted L2726:C111
// Renames the project entry with given `entry_id`.
// end project.rs adapted L2726:C111
// project.rs adapted L2727:C112
// Source paragraph separator.
// end project.rs adapted L2727:C112
// project.rs adapted L2728:C113
// `new_path` is a relative path to worktree root.
// end project.rs adapted L2728:C113
// project.rs adapted L2729:C114
// If root entry is renamed then its new root name is used instead.
// end project.rs adapted L2729:C114
pub fn (mut project Project) rename_entry(entry_id u64, new_path ProjectPath) !CreatedEntry {
	tree := project.worktree_for_entry(entry_id) or { return error('No worktree for entry ${entry_id}') }
	entry := tree.entry_for_id(entry_id) or { return error('No worktree for entry ${entry_id}') }
	root_entry := project.entry_is_worktree_root(entry_id)
	old_abs := join_path(&tree.abs_path, &entry.path, tree.path_style)
	base := if root_entry {
		parent_path(&tree.abs_path, tree.path_style) or { return error('worktree root has no parent') }
	} else {
		tree.abs_path.clone()
	}
	new_abs := join_path(&base, &new_path.path, tree.path_style)
	// The will-rename transaction precedes the filesystem move; did-rename runs
	// only after a successful move and after the project event has been emitted.
	transaction := project.call(.lsp, .will_rename_entry, NativeRequest{ id: tree.id, text: old_abs.clone(), text2: new_abs.clone(), flag: entry.is_dir })!
	reply := project.call(.worktree, .rename_entry, NativeRequest{ id: entry_id, path: new_path.clone() })!
	project.emit(Event{ kind: .entry_renamed, transaction: transaction.transaction.clone(), project_path: new_path, text: old_abs.clone(), text2: new_abs.clone() })
	project.call(.lsp, .did_rename_entry, NativeRequest{ id: tree.id, text: old_abs, text2: new_abs, flag: entry.is_dir }) or {}
	return reply.created_entry.clone()
}

pub fn (mut project Project) trash_file(path ProjectPath) !Number {
	entry := project.entry_for_path(&path) or { return Number{} }
	return project.trash_entry(entry.id)
}

pub fn (mut project Project) delete_file(path ProjectPath) !bool {
	entry := project.entry_for_path(&path) or { return false }
	return project.delete_entry(entry.id)
}

pub fn (mut project Project) trash_entry(entry_id u64) !Number {
	tree := project.worktree_for_entry(entry_id) or { return Number{} }
	project.emit(Event{ kind: .deleted_entry, id: tree.id, id2: entry_id })
	reply := project.call(.worktree, .trash_entry, NativeRequest{ id: tree.id, id2: entry_id })!
	return Number{reply.present, reply.id}
}

pub fn (mut project Project) delete_entry(entry_id u64) !bool {
	tree := project.worktree_for_entry(entry_id) or { return false }
	project.emit(Event{ kind: .deleted_entry, id: tree.id, id2: entry_id })
	reply := project.call(.worktree, .delete_entry, NativeRequest{ id: tree.id, id2: entry_id })!
	return reply.present
}

pub fn (project &Project) restore_entry(worktree_id u64, trash_id u64) !ProjectPath {
	_ := project.worktree_for_id(worktree_id) or { return error('No worktree for id ${worktree_id}') }
	reply := project.call(.worktree, .restore_entry, NativeRequest{ id: worktree_id, id2: trash_id })!
	if reply.entry.len == 0 { return error('restore_entry returned no entry') }
	return ProjectPath{ worktree_id: worktree_id, path: reply.entry[0].path.clone() }
}

pub fn (project &Project) expand_entry(worktree_id u64, entry_id u64) !bool {
	_ := project.worktree_for_id(worktree_id) or { return false }
	reply := project.call(.worktree, .expand_entry, NativeRequest{ id: worktree_id, id2: entry_id })!
	return reply.present
}

pub fn (mut project Project) expand_all_for_entry(worktree_id u64, entry_id u64) !bool {
	_ := project.worktree_for_id(worktree_id) or { return false }
	reply := project.call(.worktree, .expand_all_for_entry, NativeRequest{ id: worktree_id, id2: entry_id })!
	if !reply.present { return error('no task') }
	project.emit(Event{ kind: .expanded_all_for_entry, id: worktree_id, id2: entry_id })
	return true
}
