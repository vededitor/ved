// SPDX-License-Identifier: GPL-3.0-or-later
module callroom

import sync.arc

pub fn call(owner &arc.Arc[callroom.RoomCell], called_user_id u64, initial_project_id ?u64) Task {
	mut guard := owner.get().borrow_mut()
	if guard.data.status.is_offline() {
		drop_owned(guard)
		return failed_task('room is offline')
	}
	id := guard.data.id
	client := guard.data.client.clone()
	guard.data.pending_calls++
	drop_owned(guard)
	owner.get().host.notify(owner.get().entity_id)
	return schedule(owner, JobData{ kind: .call_user, resources: [client], requests: [Request{ kind: .call_user, room_id: id, user_id: called_user_id, initial_project_id: initial_project_id }] })
}

fn (job &Job) complete_call() ! {
	mut failures := []string{}
	if poll := job.begin(NativeRequest{ kind: .rpc, resources: [job.data.get().resources[0].clone()], request: job.data.get().requests[0].clone() }) {
		drop_owned(poll)
	} else {
		failures << err.msg()
	}
	owner := job.target_owner()!
	defer { drop_owned(owner) }
	mut guard := owner.get().borrow_mut()
	guard.data.pending_calls--
	empty := should_leave(guard.data)
	drop_owned(guard)
	if empty { detach_log(leave(&owner), &job.host) }
	if failures.len > 0 { return error(failures[0].clone()) }
}

pub fn join_project(owner &arc.Arc[callroom.RoomCell], id u64, language_registry arc.Arc[callroom.Resource], fs arc.Arc[callroom.Resource]) Task {
	client := client_for(owner)
	users := users_for(owner)
	owner.get().host.emit(owner.get().entity_id, Event{ kind: .remote_project_joined, project_id: id })
	return schedule(owner, JobData{ kind: .join_project, id: id, resources: [client, users,
		language_registry, fs] })
}

fn (job &Job) complete_join_project() !TaskResult {
	poll := arc.new(job.begin(NativeRequest{ kind: .project_in_room, project_id: job.data.get().id, resources: clone_resources(&job.data.get().resources) })!)
	defer { drop_owned(poll) }
	if poll.get().resources.len == 0 { return error('Project::in_room returned no project') }
	project := poll.get().resources[0].clone()
	defer { drop_owned(project) }
	owner := job.target_owner()!
	defer { drop_owned(owner) }
	retain_joined(&owner, none)
	{
		mut guard := owner.get().borrow_mut()
		insert_weak(mut guard.data.joined_projects, &project)
		drop_owned(guard)
	}
	return TaskResult{ done: true, resources: [project.clone()] }
}

pub fn share_project(owner &arc.Arc[callroom.RoomCell], project arc.Arc[callroom.Resource]) Task {
	snapshot := arc.new(owner.get().host.project_snapshot(&project))
	defer { drop_owned(snapshot) }
	if id := snapshot.get().remote_id {
		drop_owned(project)
		return ready_task(TaskResult{ done: true, id: id })
	}
	guard := owner.get().borrow_mut()
	client := guard.data.client.clone()
	rpc_room_id := guard.data.id
	drop_owned(guard)
	request := Request{ kind: .share_project, room_id: rpc_room_id, worktrees: snapshot.get().metadata.clone(), is_ssh_project: snapshot.get().via_remote_server, windows_paths: snapshot.get().windows_paths, features: owner.get().host.project_features() }
	future := owner.get().host.begin(NativeRequest{ kind: .rpc, resources: [client], request: request }) or {
		drop_owned(project)
		return failed_task(err.msg())
	}
	return schedule(owner, JobData{ kind: .share_project, resources: [project], native: [future] })
}

fn (job &Job) complete_share_project() !TaskResult {
	poll := arc.new(job.native(&job.data.get().native[0])!)
	defer { drop_owned(poll) }
	id := poll.get().response.project_id
	job.host.project_shared(&job.data.get().resources[0], id)!
	// If the user's location is in this project, it changes from UnsharedProject to SharedProject.
	owner := job.target_owner()!
	defer { drop_owned(owner) }
	mut guard := owner.get().borrow_mut()
	insert_weak(mut guard.data.shared_projects, &job.data.get().resources[0])
	active := active_is(guard.data, &job.data.get().resources[0])
	drop_owned(guard)
	if active {
		task := set_location(&owner, [job.data.get().resources[0].clone()])
		result := job.child(&task) or {
			drop_owned(task)
			return err
		}
		drop_owned(result)
		drop_owned(task)
	}
	return TaskResult{ done: true, id: id }
}

pub fn unshare_project(owner &arc.Arc[callroom.RoomCell], project arc.Arc[callroom.Resource]) ! {
	defer { drop_owned(project) }
	snapshot := arc.new(owner.get().host.project_snapshot(&project))
	defer { drop_owned(snapshot) }
	id := snapshot.get().remote_id or { return }
	client := client_for(owner)
	defer { drop_owned(client) }
	request := Request{ kind: .unshare_project, project_id: id }
	owner.get().host.send(&client, &request)!
	owner.get().host.project_unshare(&project)!
	guard := owner.get().borrow_mut()
	active := active_is(guard.data, &project)
	drop_owned(guard)
	if active { detach_log(set_location(owner, [project.clone()]), &owner.get().host) }
}

pub fn set_location(owner &arc.Arc[callroom.RoomCell], projects []arc.Arc[callroom.Resource]) Task {
	defer { drop_owned(projects) }
	guard := owner.get().borrow_mut()
	offline := guard.data.status.is_offline()
	drop_owned(guard)
	if offline { return failed_task('room is offline') }
	location := location_for(&projects, &owner.get().host)
	mut old := []arc.Weak[callroom.Resource]{}
	mut locked := owner.get().borrow_mut()
	for locked.data.local.active_projects.len > 0 { old << locked.data.local.active_projects.pop() }
	if projects.len > 0 { locked.data.local.active_projects << projects[0].downgrade() }
	client := locked.data.client.clone()
	id := locked.data.id
	drop_owned(locked)
	drop_owned(old)
	owner.get().host.notify(owner.get().entity_id)
	return schedule_free(JobData{ kind: .rpc_request, resources: [client], requests: [Request{ kind: .update_location, room_id: id, location: location }] }, &owner.get().host)
}

fn location_for(projects &[]arc.Arc[callroom.Resource], host &Host) Location {
	if projects.len == 0 { return Location{ kind: .external } }
	project := projects[0].clone()
	snapshot := arc.new(host.project_snapshot(&project))
	drop_owned(project)
	defer { drop_owned(snapshot) }
	if id := snapshot.get().remote_id { return Location{ kind: .shared_project, project_id: id } }
	return Location{ kind: .unshared_project }
}

fn active_is(data &RoomData, project &arc.Arc[callroom.Resource]) bool {
	if data.local.active_projects.len == 0 { return false }
	active := data.local.active_projects[0].upgrade() or { return false }
	same := active.get().id == project.get().id
	drop_owned(active)
	return same
}

fn insert_weak(mut entries []arc.Weak[callroom.Resource], project &arc.Arc[callroom.Resource]) {
	for i := 0; i < entries.len; i++ {
		if live := entries[i].upgrade() {
			same := live.get().id == project.get().id
			drop_owned(live)
			if same { return }
		}
	}
	entries << project.downgrade()
}

// With no ID this implements join_project's disconnected-project pruning;
// with an ID it implements the participant update's unshared-project branch.
fn retain_joined(owner &arc.Arc[callroom.RoomCell], unshared_id ?u64) {
	mut previous := []arc.Weak[callroom.Resource]{}
	{
		mut guard := owner.get().borrow_mut()
		for guard.data.joined_projects.len > 0 { previous << guard.data.joined_projects.pop() }
		drop_owned(guard)
	}
	mut retained := []arc.Weak[callroom.Resource]{}
	for previous.len > 0 {
		weak := previous.pop()
		if project := weak.upgrade() {
			snapshot := arc.new(owner.get().host.project_snapshot(&project))
			keep := if id := unshared_id {
				snapshot.get().remote_id != ?u64(id)
			} else {
				!snapshot.get().disconnected
			}
			if keep {
				retained << weak
			} else {
				if unshared_id != none { owner.get().host.project_disconnect(&project) }
				drop_owned(weak)
			}
			drop_owned(snapshot)
			drop_owned(project)
		} else {
			drop_owned(weak)
		}
	}
	{
		mut guard := owner.get().borrow_mut()
		for retained.len > 0 { guard.data.joined_projects << retained.pop() }
		drop_owned(guard)
	}
}
