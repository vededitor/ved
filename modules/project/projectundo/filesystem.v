// SPDX-License-Identifier: GPL-3.0-or-later
module projectundo

import sync.arc

fn (inner &Inner) workspace_owner() !arc.Arc[NativeHandle] {
	return inner.workspace.upgrade() or { return error('Failed to obtain workspace.') }
}

fn (inner &Inner) panel_owner() !arc.Arc[NativeHandle] {
	return inner.panel.upgrade() or { return error('entity is no longer alive') }
}

pub fn (inner &Inner) rename(from &ProjectPath, to &ProjectPath, mut host Host) !CreatedEntry {
	// Since the Project Panel's rename operation is used for both renaming
	// and moving files and directories, we'll assume that, if both paths
	// share the parent folder, then it was a simple rename, otherwise it
	// was a move.

	workspace := inner.workspace_owner()!
	defer { drop_owned(workspace) }
	project := host.project(workspace.get().id)
	defer { drop_owned(project) }
	style := host.path_style(project.get().id)
	from_name := project_path_display(&project, from, style, mut host)
	to_name := project_path_display(&project, to, style, mut host)
	operation := if parent_path(&from.path) == parent_path(&to.path) { 'rename' } else { 'move' }
	entry := host.entry_for_path(project.get().id, from) or { return error('Failed to ${operation} `${from_name}`. It no longer exists.') }
	return host.rename_entry(project.get().id, entry.id, project_path(to.worktree_id, to.path.clone())) or {
		if err is NativeFailure {
			if already_exists_error(&err) {
				return error('Failed to ${operation} `${from_name}` to `${to_name}`. A file or folder already exists there.')
			}
		}
		return err
	}
}

pub fn (inner &Inner) create_dir(path &ProjectPath, mut host Host) ! {
	/// Creates an empty directory at `path`, doing nothing if it already
	/// exists.

	workspace := inner.workspace_owner()!
	defer { drop_owned(workspace) }
	project := host.project(workspace.get().id)
	defer { drop_owned(project) }
	if host.entry_for_path(project.get().id, path) != none { return }
	host.create_entry(project.get().id, project_path(path.worktree_id, path.path.clone()), true)!
}

pub fn (inner &Inner) remove_dir(path &ProjectPath, mut host Host) ! {
	/// Removes the directory at `path`, but only if it still exists and is
	/// empty; otherwise it is left in place.

	workspace := inner.workspace_owner()!
	defer { drop_owned(workspace) }
	project := host.project(workspace.get().id)
	defer { drop_owned(project) }
	worktree := host.worktree(project.get().id, path.worktree_id) or { return }
	defer { drop_owned(worktree) }
	entry := host.worktree_entry(worktree.get().id, &path.path) or { return }
	if !entry.is_directory || host.has_child_entries(worktree.get().id, &path.path) { return }
	_ = host.delete_entry(project.get().id, entry.id)!
}

pub fn (inner &Inner) trash(path &ProjectPath, mut host Host) !TrashOutcome {
	/// Trashes the specified `project_path` after prompting the user for
	/// confirmation. If the path has unsaved changes, the prompt also lets the
	/// user save or discard them.
	///
	/// Returns `Ok(None)` if the user cancels the operation.

	workspace := inner.workspace_owner()!
	defer { drop_owned(workspace) }
	project := host.project(workspace.get().id)
	defer { drop_owned(project) }
	style := host.path_style(project.get().id)
	name := project_path_display(&project, path, style, mut host)
	if !inner.confirm_trash(path, &name, mut host)! { return TrashOutcome{} }
	return TrashOutcome{ value: inner.trash_without_confirmation(path, mut host)! }
}

pub fn (inner &Inner) trash_without_confirmation(path &ProjectPath, mut host Host) !u64 {
	/// Same as [`Self::trash`] but proceeds without confirming if the user
	/// wishes to trash the file.

	workspace := inner.workspace_owner()!
	defer { drop_owned(workspace) }
	project := host.project(workspace.get().id)
	defer { drop_owned(project) }
	name := project_path_display(&project, path, host.path_style(project.get().id), mut host)
	entry := host.entry_for_path(project.get().id, path) or { return error('Failed to trash `${name}`. It no longer exists.') }
	result := host.trash_entry(project.get().id, entry.id) or { return error('Failed to trash `${name}`.: ${err.msg()}') }
	return result.value or { return error('Failed to trash `${name}`.') }
}

pub fn (inner &Inner) restore(worktree_id u64, trash_id u64, mut host Host) !arc.Arc[ProjectPath] {
	workspace := inner.workspace_owner()!
	defer { drop_owned(workspace) }
	project := host.project(workspace.get().id)
	defer { drop_owned(project) }
	style := host.path_style(project.get().id)
	name := restore_name(&project, worktree_id, trash_id, style, mut host)
	return host.restore_entry(project.get().id, worktree_id, trash_id) or {
		if err is NativeFailure {
			if err.restore_collision {
				return error('Failed to restore `${name}`. Something already exists at its original location.')
			}
		}
		return error('Failed to restore `${name}`. It may have been permanently deleted.')
	}
}

fn restore_name(project &arc.Arc[NativeHandle], worktree_id u64, trash_id u64, style PathStyle, mut host Host) string {
	original := host.original_path_for_trash_id(project.get().id, trash_id) or { return 'item' }
	original_name := host.native_file_name(&original) or { host.native_path_display(&original) }
	worktree := host.worktree(project.get().id, worktree_id) or { return original_name }
	defer { drop_owned(worktree) }
	root := host.worktree_absolute_path(worktree.get().id)
	relative := host.strip_prefix(&original, &root) or { return original_name }
	normalized := host.normalize_relative(&relative, style) or { return original_name }
	path := project_path(worktree_id, normalized)
	return project_path_display(project, path.get(), style, mut host)
}

pub fn show_error(title string, workspace arc.Weak[NativeHandle], message string, mut host Host) {
	/// Displays a notification with the provided `title` and `error`. The
	/// `error` is rendered as markdown, so file names wrapped in backticks show
	/// up as inline code.

	defer { drop_owned(workspace) }
	if owner := workspace.upgrade() {
		defer { drop_owned(owner) }
		host.show_notification(owner.get().id, Notification{ title: title, markdown: message })
	}
}

pub fn (inner &Inner) confirm_trash(path &ProjectPath, name &string, mut host Host) !bool {
	/// Prompts the user to confirm whether they really want to trash the file.
	/// In the case the file has unsaved changes, the prompt will ask whether
	/// the user wants to save or discard these changes.
	///
	/// Returns `true` if the user confirmed they want to trash the file,
	/// `false` otherwise.

	selected := inner.select_dirty_item(path, mut host)!
	if selected.value != none {
		context := inner.prepare_save(mut host)!
		return host.save_item(context, selected.value.pane.clone(), selected.value.item.clone(), 'close')!
	}
	return inner.trash_prompt(&[name.clone()], 0, mut host)!
}

fn (inner &Inner) select_dirty_item(path &ProjectPath, mut host Host) !SelectedOutcome {
	workspace := inner.workspace_owner()!
	defer { drop_owned(workspace) }
	panes := host.panes(workspace.get().id)
	defer { drop_owned(panes) }
	for pane in panes {
		for item in pane.items {
			if !item.dirty { continue }
			for item_path in item.paths {
				if item_path.get().equals(path) {
					return SelectedOutcome{ value: SelectedItem{ pane: pane.owner.clone(), item: item.owner.clone() } }
				}
			}
		}
	}
	return SelectedOutcome{}
}

fn (inner &Inner) prepare_save(mut host Host) !SaveContext {
	panel := inner.panel_owner()!
	defer { drop_owned(panel) }
	return host.prepare_save(panel.get().id)!
}

pub fn (inner &Inner) confirm_batch_trash(paths &[]arc.Arc[ProjectPath], mut host Host) !bool {
	/// Prompts the user to confirm whether they really want to trash all of the
	/// provided `trash_paths`.
	///
	/// Meant to be used when executing a batch of operations that will lead to
	/// one or more paths being trashed.
	///
	/// Returns `true` if the user confirmed they want to trash the files,
	/// `false` otherwise.

	inputs := inner.batch_prompt_inputs(paths, mut host)!
	return inner.trash_prompt(&inputs.names, inputs.dirty_count, mut host)!
}

fn (inner &Inner) batch_prompt_inputs(paths &[]arc.Arc[ProjectPath], mut host Host) !BatchPromptInputs {
	workspace := inner.workspace_owner()!
	defer { drop_owned(workspace) }
	project := host.project(workspace.get().id)
	defer { drop_owned(project) }
	style := host.path_style(project.get().id)
	mut dirty_count := 0
	for dirty in host.dirty_buffers(project.get().id) {
		for path in *paths {
			if path.get().equals(dirty.get()) {
				dirty_count++
				break
			}
		}
	}
	mut names := []string{}
	for path in *paths { names << project_path_display(&project, path.get(), style, mut host) }
	return BatchPromptInputs{ names: names, dirty_count: dirty_count }
}

pub fn (inner &Inner) trash_prompt(names &[]string, dirty_buffers int, mut host Host) !bool {
	/// Prompts the user to confirm whether they actually want to trash the
	/// file.
	///
	/// Returns `true` if the user confirms, `false` otherwise.

	removal := host.build_removal_prompt(names, dirty_buffers)
	task := inner.create_prompt(Prompt{
		message: removal.message.clone()
		detail:  if removal.detail != none {
			removal.detail.clone()
		} else {
			none
		}
		buttons: [removal.confirmation_label.clone(), 'Cancel']
	}, mut host)!
	answer := host.await_prompt(task)!
	return answer == 0
}

fn (inner &Inner) create_prompt(prompt Prompt, mut host Host) !arc.Arc[NativeHandle] {
	panel := inner.panel_owner()!
	defer { drop_owned(panel) }
	return host.create_prompt(panel.get().id, prompt)!
}
