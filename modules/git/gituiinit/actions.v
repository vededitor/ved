module gituiinit

pub fn init(mut app App) {
	for name in ['blame_renderer', 'commit_view', 'git_graph', 'branch_picker_builder',
		'file_history_opener', 'editor_observer', 'workspace_observer'] {
		app.registrations << Registration{ name: name.clone(), callback: match name {
			'branch_picker_builder' { 'build_branch_picker' }
			'file_history_opener' { 'open_file_history' }
			'editor_observer' { 'observe_editor' }
			'workspace_observer' { 'observe_workspace' }
			else { name.clone() }
		} }
	}
}

pub fn build_branch_picker(workspace &Workspace, repository &Repository, mut host Host) !Reply {
	return host.invoke(Request{ operation: .branch_picker, workspace: workspace.identity.get().id, entity: repository.identity.get().id, text: 'Branches', other: '34rem' })
}

pub fn open_file_history(workspace &Workspace, project_path string, mut host Host) ! {
	result := host.invoke(Request{ operation: .resolve_file_history, workspace: workspace.identity.get().id, text: project_path })!
	if !result.flag || result.ids.len == 0 { return }
	host.invoke(Request{ operation: .open_graph, workspace: workspace.identity.get().id, entity: result.ids[0], text: result.text.clone() })!
}

pub fn observe_editor(editor_id u64, buffer_id u64, mut host Host) ! {
	host.invoke(Request{ operation: .register_editor, entity: editor_id, workspace: buffer_id })!
}

pub fn observe_workspace(workspace &Workspace, mut app App) []Action {
	for name in ['ProjectDiff', 'StagedDiff', 'UnstagedDiff', 'BranchDiff', 'CommitModal', 'GitPanel',
		'RepositorySelector', 'GitPicker'] {
		app.registrations << Registration{ name: name.clone(), callback: 'register' }
	}
	mut actions := [Action.create_worktree, .switch_worktree, .worktree, .open_worktree_new_window]
	if workspace.read_only { return actions }
	if !workspace.via_collab {
		actions << [Action.create_pull_request, .fetch, .fetch_from, .push, .push_to, .force_push,
			.pull, .pull_rebase]
	}
	actions << [Action.stash_all, .stash_staged, .stash_tracked, .stash_pop, .stash_apply, .stage_all,
		.unstage_all, .uncommit, .git_init, .clone_repository, .open_modified_files, .open_file_diff,
		.rename_branch, .create_tag_at_head, .copy_branch_name, .view_commit, .diff_clipboard]
	return actions
}

pub fn dispatch_panel_action(workspace &Workspace, action Action, text string, mut host Host) ! {
	if action == .create_worktree || action == .switch_worktree {
		host.invoke(Request{ operation: if action == .create_worktree {
			.create_worktree
		} else {
			.switch_worktree
		}, workspace: workspace.identity.get().id, text: text })!
		return
	}
	if action == .worktree {
		host.invoke(Request{ operation: .worktree_picker, workspace: workspace.identity.get().id, text: workspace.focused_dock.clone() })!
		return
	}
	if action == .open_worktree_new_window {
		host.invoke(Request{ operation: .open_worktree_paths, workspace: workspace.identity.get().id, paths: [text] })!
		return
	}
	if action == .diff_clipboard {
		host.invoke(Request{ operation: .text_diff, workspace: workspace.identity.get().id, text: text })!
		return
	}
	if workspace.panels.len == 0 { return }
	host.invoke(Request{ operation: .panel_action, entity: workspace.panels[0].get().id, workspace: workspace.identity.get().id, action: action, text: text, flag: action in [
		.fetch,
		.force_push,
		.pull_rebase,
	], flag2: action == .push_to })!
}

pub fn open_file_diff(entry GitStatusEntry, repository Repository, workspace &Workspace, mut cx Context) {
	cx.tasks << Task{ operation: .open_diff, repository: repository.identity.clone(), weak_workspace: [workspace.identity.downgrade()], text: entry.repo_path, prompt: 'Failed to open diff' }
}

pub struct DiffEntry {
pub:
	entry      GitStatusEntry
	repository Repository
}

pub fn file_diff_entry(workspace &Workspace) ?DiffEntry {
	if workspace.active_path.len == 0 { return none }
	for i in 0 .. workspace.repositories.len {
		repo := &workspace.repositories[i]
		for j in 0 .. repo.entries.len {
			if repo.entries[j].project_path == workspace.active_path {
				return DiffEntry{ entry: repo.entries[j].clone(), repository: repo.clone() }
			}
		}
	}
	return none
}

pub fn open_modified_files(workspace &Workspace, mut host Host) ! {
	if workspace.panels.len == 0 || workspace.active_repository < 0 || workspace.active_repository >= workspace.repositories.len {
		return
	}
	repo := &workspace.repositories[workspace.active_repository]
	for i in 0 .. repo.entries.len {
		if repo.entries[i].status == .modified && repo.entries[i].project_path.len > 0 {
			host.invoke(Request{ operation: .open_path, workspace: workspace.identity.get().id, text: repo.entries[i].project_path.clone(), flag: true })!
		}
	}
}

pub fn rename_current_branch(workspace &Workspace, mut host Host) ![]RenameBranchModal {
	if workspace.panels.len == 0 || workspace.active_repository < 0 || workspace.active_repository >= workspace.repositories.len {
		return []
	}
	repo := &workspace.repositories[workspace.active_repository]
	if repo.branches.len == 0 { return [] }
	return [new_rename_branch_modal(repo.branches[0].name.clone(), repo.identity.clone(), mut host)!]
}

pub fn create_tag_at_head(workspace &Workspace, mut host Host) ![]CreateTagModal {
	if workspace.active_repository < 0 || workspace.active_repository >= workspace.repositories.len {
		return []
	}
	repo := &workspace.repositories[workspace.active_repository]
	if repo.head_commit.len != 40 || !repo.head_commit.bytes().all(it.is_hex_digit()) { return [] }
	return [create_tag_at_commit(repo.head_commit.clone(), true, repo.identity.clone(), workspace, mut host)!]
}

pub fn copy_branch_name(workspace &Workspace, mut host Host) ! {
	if workspace.panels.len == 0 || workspace.active_repository < 0 || workspace.active_repository >= workspace.repositories.len {
		return
	}
	repo := &workspace.repositories[workspace.active_repository]
	if repo.branches.len > 0 {
		host.invoke(Request{ operation: .clipboard, text: repo.branches[0].name.clone() })!
	}
}

pub fn show_ref_picker(workspace &Workspace, mut host Host) ![]RefPickerModal {
	if workspace.active_repository < 0 || workspace.active_repository >= workspace.repositories.len {
		return []
	}
	return [new_ref_picker_modal(workspace.repositories[workspace.active_repository].identity.clone(), workspace.identity.clone(), mut host)!]
}
