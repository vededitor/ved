// SPDX-License-Identifier: GPL-3.0-or-later
module threadworktreearchive

pub fn all_open_workspaces(ctx &Context) []Entity {
	h := ctx.host()
	windows := h.windows(&h.native)
	defer { drop_owned(windows) }
	mut result := []Entity{}
	for i in 0 .. windows.len {
		if !windows[i].multi_workspace { continue }
		mut workspaces := h.multi_workspaces(&h.native, &windows[i].entity) or { continue }
		for workspaces.len > 0 { result << workspaces.pop_left() }
	}
	return result
}

pub fn workspaces_for_archive(multi_workspace ?&Entity, ctx &Context) []Entity {
	h := ctx.host()
	mut result := []Entity{}
	if multi := multi_workspace {
		mut workspaces := h.multi_workspaces(&h.native, multi) or { []Entity{} }
		for workspaces.len > 0 { result << workspaces.pop_left() }
	}
	mut all := all_open_workspaces(ctx)
	for all.len > 0 {
		workspace := all.pop_left()
		mut found := false
		for i in 0 .. result.len {
			if result[i].id() == workspace.id() {
				found = true
				break
			}
		}
		if !found { result << workspace } else { drop_owned(workspace) }
	}
	return result
}

fn current_app_state(ctx &Context) ?Entity {
	workspaces := all_open_workspaces(ctx)
	defer { drop_owned(workspaces) }
	if workspaces.len == 0 { return none }
	h := ctx.host()
	return h.workspace_app_state(&h.native, &workspaces[0])
}

pub fn worktrees_base_for_repo(main_repo_path &string, path_style PathStyle, ctx &Context) ?string {
	h := ctx.host()
	setting := h.global_git_settings(&h.native)
	defer { drop_owned(setting) }
	return h.worktrees_directory(&h.native, main_repo_path, &setting.worktree_directory, path_style) or {
		ctx.log(.error, err.msg().clone())
		return none
	}
}

pub fn build_root_plan(path &string, remote &RemoteConnection, workspaces &[]Entity, ctx &Context) ?RootPlan {
	h := ctx.host()
	mut affected := []AffectedProject{}
	for i in 0 .. workspaces.len {
		project := h.workspace_project(&h.native, unsafe { &workspaces[i] })
		identity := h.project_remote(&h.native, &project)
		if !identity.same_identity(remote) {
			drop_owned(identity)
			drop_owned(project)
			continue
		}
		drop_owned(identity)
		visible := h.visible_worktrees(&h.native, &project)
		mut found := false
		mut worktree_id := u64(0)
		for j in 0 .. visible.len {
			if visible[j].path == *path {
				found = true
				worktree_id = visible[j].id
				break
			}
		}
		drop_owned(visible)
		if found { affected << AffectedProject{project, worktree_id} } else { drop_owned(project) }
	}
	if affected.len == 0 { return none }
	for i in 0 .. workspaces.len {
		project := h.workspace_project(&h.native, unsafe { &workspaces[i] })
		identity := h.project_remote(&h.native, &project)
		if !identity.same_identity(remote) {
			drop_owned(identity)
			drop_owned(project)
			continue
		}
		drop_owned(identity)
		repositories := h.repositories(&h.native, &project)
		drop_owned(project)
		for j in 0 .. repositories.len {
			snapshot := h.repository_snapshot(&h.native, &repositories[j])
			if !snapshot.linked || snapshot.root_path != *path {
				drop_owned(snapshot)
				continue
			}
			// Only linked worktrees can be archived to disk via `git worktree remove`.
			// Main worktrees must be left alone — git refuses to remove them.
			if !snapshot.main_repo_path.present {
				drop_owned(snapshot)
				drop_owned(repositories)
				return none
			}
			main_path := snapshot.main_repo_path.value.clone()
			base := worktrees_base_for_repo(&main_path, snapshot.path_style, ctx) or {
				drop_owned(snapshot)
				drop_owned(repositories)
				return none
			}
			if !h.path_starts_with(&h.native, path, &base) {
				drop_owned(snapshot)
				drop_owned(repositories)
				return none
			}
			time := h.recorded_created_at(&h.native, path, remote) or {
				drop_owned(snapshot)
				drop_owned(repositories)
				return none
			}
			root := RootPlan{ root_path: path.clone(), main_repo_path: main_path, affected_projects: affected, worktree_repo: repositories[j].clone(), branch_name: snapshot.branch_name.clone(), remote_connection: remote.clone(), recorded_created_at: time }
			drop_owned(snapshot)
			drop_owned(repositories)
			return root
		}
		drop_owned(repositories)
	}
	return none
}
