// SPDX-License-Identifier: GPL-3.0-or-later
module projectundo

import sync.arc

pub fn (operation Operation) execute(manager &Inner, mut host Host) !ChangeOutcome {
	/// Attempts to execute the operation, returning an `Err` if the operation
	/// failed to execute or `Ok(None)` if the operation was cancelled by the
	/// user, for example, cancelling trashing a file with unsaved edits.

	mut owned := move_operation(operation)
	match owned.kind {
		.trash {
			path := owned.paths.pop()
			result := manager.trash(path.get(), mut host)!
			trash_id := result.value or { return ChangeOutcome{} }
			return ChangeOutcome{ value: trashed_change(path.get().worktree_id, trash_id) }
		}
		.batch {
			mut paths := []arc.Arc[ProjectPath]{}
			for child in owned.children { child.trash_paths(mut paths) }
			if paths.len > 0 && !manager.confirm_batch_trash(&paths, mut host)! {
				return ChangeOutcome{}
			}
			mut changes := []Change{}
			for owned.children.len > 0 {
				child := owned.children.pop_left()
				changes << child.execute_confirmed(manager, mut host)!
			}
			return ChangeOutcome{ value: batched_change(changes) }
		}
		else { return ChangeOutcome{ value: owned.execute_confirmed(manager, mut host)! } }
	}
}

pub fn (operation Operation) execute_confirmed(manager &Inner, mut host Host) !Change {
	/// Same as [`Self::execute`], but assumes the operation has already been
	/// confirmed in order to avoid showing confirmation modals to the user.
	///
	/// Useful in scenarios where undoing a batch of operations would lead to
	/// multiple files being trashed, in which case we only ask the user once
	/// whether they'd like to trash the files, and then execute each trash
	/// operation without confirming each file one by one.

	mut owned := move_operation(operation)
	match owned.kind {
		.trash {
			path := owned.paths.pop()
			trash_id := manager.trash_without_confirmation(path.get(), mut host)!
			return trashed_change(path.get().worktree_id, trash_id)
		}
		.rename {
			to := owned.paths.pop()
			from := owned.paths.pop()
			manager.rename(from.get(), to.get(), mut host)!
			return renamed_change(from, to)
		}
		.restore {
			return restored_change(manager.restore(owned.worktree_id, owned.trash_id, mut host)!)
		}
		.batch {
			mut changes := []Change{}
			for owned.children.len > 0 {
				child := owned.children.pop_left()
				changes << child.execute_confirmed(manager, mut host)!
			}
			return batched_change(changes)
		}
		.create_dir {
			path := owned.paths.pop()
			manager.create_dir(path.get(), mut host)!
			return dir_created_change(path)
		}
		.remove_dir {
			path := owned.paths.pop()
			manager.remove_dir(path.get(), mut host)!
			return dir_removed_change(path)
		}
	}
}

pub fn (operation &Operation) trash_paths(mut paths []arc.Arc[ProjectPath]) {
	match operation.kind {
		.trash { paths << operation.paths[0].clone() }
		.batch {
			for child in operation.children { child.trash_paths(mut paths) }
		}
		else {}
	}
}

pub fn (change Change) to_inverse() Operation {
	// When inverting a batch of operations, we reverse the order of
	// operations to handle dependencies between them. For example, if a
	// batch contains the following order of operations:
	//
	// 1. Create `src/`
	// 2. Create `src/main.rs`
	//
	// If we first tried to revert the directory creation, it would fail
	// because there's still files inside the directory.

	mut owned := move_change(change)
	match owned.kind {
		.created, .restored { return trash_operation(owned.paths.pop()) }
		.trashed { return restore_operation(owned.worktree_id, owned.trash_id) }
		.renamed {
			to := owned.paths.pop()
			from := owned.paths.pop()
			return rename_operation(to, from)
		}
		.dir_created { return remove_dir_operation(owned.paths.pop()) }
		.dir_removed { return create_dir_operation(owned.paths.pop()) }
		.batched {
			mut operations := []Operation{}
			for owned.children.len > 0 {
				child := owned.children.pop()
				operations << child.to_inverse()
			}
			return batch_operation(operations)
		}
	}
}

pub fn parent_path(path &string) ?string {
	if path.len == 0 { return none }
	if index := path.last_index('/') { return (*path)[..index].clone() }
	return ''
}

pub fn missing_parent_dirs(worktree &arc.Arc[NativeHandle], worktree_id u64, path &string, mut host Host) []arc.Arc[ProjectPath] {
	/// Returns the parent directories of `path` that do not yet exist in the given
	/// worktree and would therefore be created when an entry is placed at `path`,
	/// ordered from the deepest to the shallowest.

	mut dirs := []arc.Arc[ProjectPath]{}
	mut current := parent_path(path)
	for current != none {
		parent := current.clone()
		if parent.len == 0 { break }
		if host.worktree_entry(worktree.get().id, &parent) == none {
			dirs << project_path(worktree_id, parent.clone())
		}
		current = parent_path(&parent)
	}
	return dirs
}

pub fn project_path_display(project &arc.Arc[NativeHandle], path &ProjectPath, style PathStyle, mut host Host) string {
	if name := host.short_full_path(project.get().id, path) { return name }
	return if style == .windows { path.path.replace('/', '\\') } else { path.path.clone() }
}
