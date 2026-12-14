// SPDX-License-Identifier: GPL-3.0-or-later
module callroom

import sync.arc

enum ReconnectOutcome {
	success
	failure
	timeout
}

fn (job &Job) next_status(stream &Resource, deadline ?u64) !bool {
	for {
		job.checkpoint()!
		if limit := deadline {
			if job.host.now_ms() >= limit { return error('room reconnection timeout expired') }
		}
		poll := job.host.status_next(stream)!
		if poll.ready { return !poll.closed }
		job.host.wait_io()!
	}
	return false
}

fn (job &Job) maintain_connection() ! {
	stream := job.host.status_stream(&job.data.get().resources[0])
	defer { drop_owned(stream) }
	for {
		job.checkpoint()!
		job.host.status_try_recv(&stream)
		connected := job.host.status_current(&stream) == .connected
		// Even if we're initially connected, any future change of the status means we momentarily disconnected.
		changed := if connected { job.next_status(&stream, none)! } else { false }
		if !connected || changed {
			job.host.log_message('detected client disconnection')
			owner := job.target_owner()!
			{
				mut guard := owner.get().borrow_mut()
				guard.data.status = .rejoining
				drop_owned(guard)
			}
			job.host.notify(owner.get().entity_id)
			drop_owned(owner)
			// Wait for client to re-establish a connection to the server.
			outcome := job.reconnect(&stream)!
			if outcome == .success {
				job.host.log_message('successfully reconnected to room')
				// If we successfully joined the room, go back around the loop
				// waiting for future connection status changes.
				continue
			}
			if outcome == .timeout { job.host.log_message('room reconnection timeout expired') }
			break
		}
	}
	// The client failed to re-establish a connection to the server
	// or an error occurred while trying to re-join the room. Either way
	// we leave the room and return an error.
	if owner := job.target.upgrade() {
		defer { drop_owned(owner) }
		job.host.log_message('reconnection failed, leaving room')
		job.control.get().finishing()
		task := leave(&owner)
		result := job.child(&task) or {
			drop_owned(task)
			return err
		}
		drop_owned(result)
		drop_owned(task)
	}
	return error("can't reconnect to room: client failed to re-establish connection")
}

fn (job &Job) reconnect(stream &Resource) !ReconnectOutcome {
	deadline := job.host.now_ms() + reconnect_timeout_ms
	mut remaining := 3
	for remaining > 0 {
		job.checkpoint()!
		if job.host.now_ms() >= deadline { return .timeout }
		status := job.host.status_current(stream)
		if status == .connected {
			job.host.log_message('client reconnected, attempting to rejoin room')
			owner := job.target.upgrade() or { break }
			task := rejoin(&owner)
			drop_owned(owner)
			if result := job.child_before(&task, deadline) {
				drop_owned(result)
				drop_owned(task)
				return .success
			} else {
				timed_out := job.host.now_ms() >= deadline
				job.host.log_message(err.msg())
				drop_owned(task)
				if timed_out { return .timeout }
				remaining--
			}
		} else if status == .signed_out {
			return .failure
		}
		job.host.log_message('waiting for client status change, remaining attempts ${remaining}')
		job.next_status(stream, deadline) or {
			if job.host.now_ms() >= deadline { return .timeout }
			return err
		}
	}
	return .failure
}

fn (job &Job) child_before(task &Task, deadline u64) !TaskResult {
	for {
		job.checkpoint()!
		if job.host.now_ms() >= deadline { return error('room reconnection timeout expired') }
		result := task.poll()
		if result.done {
			result.ensure() or {
				drop_owned(result)
				return err
			}
			return result
		}
		if result.cancelled {
			drop_owned(result)
			return error('room task cancelled')
		}
		drop_owned(result)
		job.host.wait_io()!
	}
	return error('unreachable rejoin wait')
}

pub fn rejoin(owner &arc.Arc[callroom.RoomCell]) Task {
	mut shared := []arc.Weak[callroom.Resource]{}
	mut joined := []arc.Weak[callroom.Resource]{}
	mut guard := owner.get().borrow_mut()
	for guard.data.shared_projects.len > 0 { shared << guard.data.shared_projects.pop() }
	for guard.data.joined_projects.len > 0 { joined << guard.data.joined_projects.pop() }
	id := guard.data.id
	client := guard.data.client.clone()
	drop_owned(guard)
	mut projects := []ProjectOwner{}
	mut reshared := []ProjectUpdate{}
	mut rejoined := []RejoinProject{}
	mut retained_shared := []arc.Weak[callroom.Resource]{}
	mut retained_joined := []arc.Weak[callroom.Resource]{}
	collect_rejoin(&owner.get().host, mut shared, mut joined, mut projects, mut reshared, mut rejoined, mut retained_shared, mut retained_joined)
	{
		mut locked := owner.get().borrow_mut()
		for retained_shared.len > 0 { locked.data.shared_projects << retained_shared.pop() }
		for retained_joined.len > 0 { locked.data.joined_projects << retained_joined.pop() }
		drop_owned(locked)
	}
	future := owner.get().host.begin(NativeRequest{ kind: .rpc, resources: [client], request: Request{ kind: .rejoin_room, room_id: id, reshared: reshared, rejoined: rejoined, resends_worktree_settings: true } }) or {
		drop_owned(projects)
		return failed_task(err.msg())
	}
	return schedule(owner, JobData{ kind: .rejoin, native: [future], projects: projects })
}

fn collect_rejoin(host &Host, mut shared []arc.Weak[callroom.Resource], mut joined []arc.Weak[callroom.Resource], mut projects []ProjectOwner, mut reshared []ProjectUpdate, mut rejoined []RejoinProject, mut retained_shared []arc.Weak[callroom.Resource], mut retained_joined []arc.Weak[callroom.Resource]) {
	for shared.len > 0 {
		weak := shared.pop()
		if project := weak.upgrade() {
			snapshot := arc.new(host.project_snapshot(&project))
			if id := snapshot.get().remote_id {
				put_project_owner(mut projects, id, project.clone())
				reshared << ProjectUpdate{ project_id: id, worktrees: snapshot.get().metadata.clone() }
				retained_shared << weak
			} else {
				drop_owned(weak)
			}
			drop_owned(snapshot)
			drop_owned(project)
		} else {
			drop_owned(weak)
		}
	}
	for joined.len > 0 {
		weak := joined.pop()
		if project := weak.upgrade() {
			snapshot := arc.new(host.project_snapshot(&project))
			if id := snapshot.get().remote_id {
				put_project_owner(mut projects, id, project.clone())
				mut worktrees := []WorktreeState{}
				mut repositories := []RepositoryState{}
				for i := 0; i < snapshot.get().worktrees.len; i++ {
					worktree := snapshot.get().worktrees[i]
					worktrees << WorktreeState{ id: worktree.id, completed_scan_id: worktree.completed_scan_id }
				}
				for i := 0; i < snapshot.get().repositories.len; i++ {
					repository := snapshot.get().repositories[i]
					repositories << RepositoryState{ id: repository.id, scan_id: repository.scan_id }
				}
				rejoined << RejoinProject{ id: id, worktrees: worktrees, repositories: repositories }
			}
			retained_joined << weak
			drop_owned(snapshot)
			drop_owned(project)
		} else {
			drop_owned(weak)
		}
	}
}

fn put_project_owner(mut projects []ProjectOwner, id u64, owner arc.Arc[callroom.Resource]) {
	mut retained := []ProjectOwner{}
	for projects.len > 0 {
		old := projects.pop()
		if old.id == id { drop_owned(old) } else { retained << old }
	}
	retained.reverse_in_place()
	retained << ProjectOwner{ id: id, owner: owner }
	retained.reverse_in_place()
	for retained.len > 0 { projects << take_project_owner(mut retained) }
}

fn take_project_owner(mut projects []ProjectOwner) ProjectOwner { return projects.pop() }

fn (job &Job) complete_rejoin() ! {
	poll := arc.new(job.native(&job.data.get().native[0])!)
	defer { drop_owned(poll) }
	if poll.get().response.rooms.len == 0 { return error('invalid room') }
	owner := job.target_owner()!
	defer { drop_owned(owner) }
	{
		mut guard := owner.get().borrow_mut()
		guard.data.status = .online
		drop_owned(guard)
	}
	apply_room_update(&owner, poll.get().response.rooms[0].clone())!
	for i := 0; i < poll.get().response.reshared.len; i++ {
		response := &poll.get().response.reshared[i]
		for j := 0; j < job.data.get().projects.len; j++ {
			if job.data.get().projects[j].id == response.id {
				job.host.project_reshared(&job.data.get().projects[j].owner, response) or { job.host.log_message(err.msg()) }
				break
			}
		}
	}
	for i := 0; i < poll.get().response.rejoined.len; i++ {
		response := &poll.get().response.rejoined[i]
		for j := 0; j < job.data.get().projects.len; j++ {
			if job.data.get().projects[j].id == response.id {
				job.host.project_rejoined(&job.data.get().projects[j].owner, response, poll.get().response.message_id) or { job.host.log_message(err.msg()) }
				break
			}
		}
	}
}
