// SPDX-License-Identifier: GPL-3.0-or-later
module threadworktreearchive

pub fn find_or_create_repository(repo_path &string, remote &RemoteConnection, ctx &Context) !RepositoryProject {
	h := ctx.host()
	workspaces := all_open_workspaces(ctx)
	for i in 0 .. workspaces.len {
		project := h.workspace_project(&h.native, &workspaces[i])
		identity := h.project_remote(&h.native, &project)
		if !identity.same_identity(remote) {
			drop_owned(identity)
			drop_owned(project)
			continue
		}
		drop_owned(identity)
		repositories := h.repositories(&h.native, &project)
		for j in 0 .. repositories.len {
			snapshot := h.repository_snapshot(&h.native, &repositories[j])
			matches := snapshot.root_path == *repo_path
			drop_owned(snapshot)
			if matches {
				pair := RepositoryProject{ repository: repositories[j].clone(), project: project }
				drop_owned(repositories)
				drop_owned(workspaces)
				return pair
			}
		}
		drop_owned(repositories)
		drop_owned(project)
	}
	drop_owned(workspaces)
	app := current_app_state(ctx) or { return error('no app state available for temporary project') }
	defer { drop_owned(app) }
	mut projects := []Entity{}
	if remote.present {
		if !h.has_active_connection(&h.native, remote) {
			return error('cannot open repository on disconnected remote machine')
		}
		mut connection := ctx.request(none, Request{ kind: .connect_reusing_pool, remote: remote.clone() })!
		defer { drop_owned(connection) }
		checked(&connection, 'remote connection was canceled', '')!
		if connection.get().entities.len == 0 { return error('remote connection was canceled') }
		client := take_entity(mut connection)
		projects << h.create_remote_project(&h.native, &app, client, false)
	} else {
		projects << h.create_local_project(&h.native, &app)
	}
	temp_project := projects.pop()
	defer { drop_owned(temp_project) }
	created := ctx.request(&temp_project, Request{ kind: .create_worktree, path: repo_path.clone(), flag: true })!
	defer { drop_owned(created) }
	checked(&created, 'worktree creation was canceled', '')!
	initial_scan := ctx.request(&temp_project, Request{ kind: .initial_scan })!
	drop_owned(initial_scan)
	repositories := h.repositories(&h.native, &temp_project)
	defer { drop_owned(repositories) }
	mut found := []Entity{}
	for i in 0 .. repositories.len {
		snapshot := h.repository_snapshot(&h.native, &repositories[i])
		matches := snapshot.root_path == *repo_path
		drop_owned(snapshot)
		if matches {
			found << repositories[i].clone()
			break
		}
	}
	if found.len == 0 { return error('failed to resolve temporary repository handle') }
	repository := found.pop()
	defer { drop_owned(repository) }
	barrier := ctx.request(&repository, Request{ kind: .barrier })!
	defer { drop_owned(barrier) }
	if barrier.get().canceled { return error('temporary repository barrier canceled') }
	return RepositoryProject{ repository: repository.clone(), project: temp_project.clone() }
}

pub fn verify_created_by_zed(root &RootPlan, ctx &Context) ! {
	reply := ctx.request(&root.worktree_repo, Request{ kind: .worktree_created_at, path: root.root_path.clone() })!
	defer { drop_owned(reply) }
	checked(&reply, 'worktree creation time check was canceled', 'refusing to delete worktree at ${root.root_path}: failed to verify that Zed created it')!
	if time := reply.get().created_at {
		if time != root.recorded_created_at {
			forget_created(root, ctx)
			return error('refusing to delete worktree at ${root.root_path}: it is not the worktree Zed created (it was likely removed and recreated outside Zed)')
		}
	}
}

fn forget_created(root &RootPlan, ctx &Context) {
	reply := ctx.request(none, Request{ kind: .forget_created, path: root.root_path.clone(), remote: root.remote_connection.clone() }) or {
		ctx.log(.error, err.msg().clone())
		return
	}
	log_reply(ctx, &reply, 'forget_created_worktree canceled', '')
	drop_owned(reply)
}

pub fn remove_root(root RootPlan, ctx &Context) ! {
	root_owner := new_root_owner(root)
	defer { drop_owned(root_owner) }
	remove_owned_root(root_owner.get(), ctx)!
}

fn remove_owned_root(root &RootPlan, ctx &Context) ! {
	verify_created_by_zed(root, ctx)!
	release_batch := detach_affected_projects(root, ctx)!
	remove_root_after_worktree_removal(root, release_batch, ctx) or {
		rollback_root(root, ctx)
		return err
	}
	forget_created(root, ctx)
}

pub struct ReleaseTasks implements Owned {
mut:
	values []NativeFuture
}

fn detach_affected_projects(root &RootPlan, ctx &Context) !ReleaseTasks {
	h := ctx.host()
	mut native_releases := []NativeFuture{}
	for i in 0 .. root.affected_projects.len {
		affected := &root.affected_projects[i]
		native_releases << ctx.begin(&affected.project, Request{ kind: .wait_for_release, id: i64(affected.worktree_id) })!
		h.remove_project_worktree(&h.native, &affected.project, affected.worktree_id)
	}
	return ReleaseTasks{ values: native_releases }
}

pub fn remove_root_after_worktree_removal(root &RootPlan, tasks ReleaseTasks, ctx &Context) ! {
	mut awaited_releases := tasks
	for awaited_releases.values.len > 0 {
		reply := await_native(awaited_releases.values.pop_left())
		checked(&reply, 'worktree release wait canceled', '') or { ctx.log(.error, 'Failed waiting for worktree release: ${err.msg().clone()}') }
		drop_owned(reply)
	}
	mut pair := find_or_create_repository(&root.main_repo_path, &root.remote_connection, ctx)!
	defer { drop_owned(pair) }
	reply := ctx.request(&pair.repository, Request{ kind: .remove_worktree, path: root.root_path.clone(), flag: true })!
	defer { drop_owned(reply) }
	if reply.get().canceled { return error('git worktree metadata cleanup was canceled') }
	pair.project.drop()
	checked(&reply, 'git worktree metadata cleanup was canceled', 'git worktree metadata cleanup failed')!
}

pub fn rollback_root(root &RootPlan, ctx &Context) {
	for i in 0 .. root.affected_projects.len {
		reply := ctx.request(&root.affected_projects[i].project, Request{ kind: .create_worktree, path: root.root_path.clone(), flag: true }) or {
			ctx.log(.error, err.msg().clone())
			continue
		}
		log_reply(ctx, &reply, 'worktree creation was canceled', '')
		drop_owned(reply)
	}
}
