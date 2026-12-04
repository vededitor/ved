// SPDX-License-Identifier: GPL-3.0-or-later
module callroom

import sync.arc

pub fn handle_room_updated(owner &arc.Arc[callroom.RoomCell], rooms []RoomProto) ! {
	if rooms.len == 0 { return error('invalid room') }
	apply_room_update(owner, rooms[0].clone())!
}

pub fn apply_room_update(owner &arc.Arc[callroom.RoomCell], room RoomProto) ! {
	owner.get().host.log_message('room update ${room.id}')
	task := start_room_connection(owner, room)
	mut old := []Task{}
	{
		mut guard := owner.get().borrow_mut()
		for guard.data.pending_updates.len > 0 { old << guard.data.pending_updates.pop() }
		guard.data.pending_updates << task
		drop_owned(guard)
	}
	drop_owned(old)
	owner.get().host.notify(owner.get().entity_id)
}

fn start_room_connection(owner &arc.Arc[callroom.RoomCell], room RoomProto) Task {
	client := client_for(owner)
	user_id := owner.get().host.client_user_id(&client)
	drop_owned(client)
	// Filter ourselves out from the room's participants.
	mut remote_parts := room.participants.clone()
	mut local_parts := []ParticipantProto{}
	if id := user_id {
		mut index := -1
		for i := 0; i < remote_parts.len; i++ {
			if remote_parts[i].user_id == id {
				index = i
				break
			}
		}
		if index >= 0 {
			last := remote_parts.pop()
			if index == remote_parts.len {
				local_parts << last
			} else {
				mut tail := []ParticipantProto{}
				for remote_parts.len > index + 1 { tail << remote_parts.pop() }
				local_parts << remote_parts.pop()
				remote_parts << last
				for tail.len > 0 { remote_parts << tail.pop() }
			}
		}
	}
	mut remote_ids := []u64{}
	for i := 0; i < remote_parts.len; i++ { remote_ids << remote_parts[i].user_id }
	users := users_for(owner)
	defer { drop_owned(users) }
	remote_future := owner.get().host.begin(NativeRequest{ kind: .get_users, resources: [users.clone()], user_ids: remote_ids }) or { return failed_task(err.msg()) }
	pending_future := owner.get().host.begin(NativeRequest{ kind: .get_users, resources: [users.clone()], user_ids: room.pending_user_ids.clone() }) or {
		drop_owned(remote_future)
		return failed_task(err.msg())
	}
	return schedule(owner, JobData{
		kind:         .update
		local_parts:  local_parts
		remote_parts: remote_parts
		followers:    room.followers.clone()
		native:       [
			remote_future,
			pending_future,
		]
	})
}

struct UserFetch implements Owned {
mut:
	done   bool
	users  []arc.Arc[callroom.User]
	errors []string
}

struct UserFetches implements Owned {
mut:
	remote  UserFetch
	pending UserFetch
}

fn (job &Job) poll_users(future &Resource, mut fetch UserFetch) ! {
	if fetch.done { return }
	job.checkpoint()!
	if poll := job.host.poll(future) {
		if poll.ready {
			fetch.done = true
			for i := 0; i < poll.users.len; i++ { fetch.users << poll.users[i].clone() }
		}
		drop_owned(poll)
	} else {
		fetch.done = true
		fetch.errors << err.msg()
	}
	job.checkpoint()!
}

fn (job &Job) fetch_users(mut users UserFetches) ! {
	for !users.remote.done || !users.pending.done {
		job.poll_users(&job.data.get().native[0], mut users.remote)!
		job.poll_users(&job.data.get().native[1], mut users.pending)!
		if !users.remote.done || !users.pending.done { job.host.wait_io()! }
	}
}

fn (job &Job) complete_room_update() ! {
	mut users := UserFetches{}
	job.fetch_users(mut users) or {
		drop_owned(users)
		return err
	}
	job.apply_fetched_users(&users) or {
		drop_owned(users)
		return err
	}
	drop_owned(users)
}

fn (job &Job) apply_fetched_users(users &UserFetches) ! {
	owner := job.target_owner()!
	defer { drop_owned(owner) }
	{
		mut guard := owner.get().borrow_mut()
		guard.data.participant_ids.clear()
		drop_owned(guard)
	}
	apply_local_participant(&owner, &job.data.get().local_parts)
	live := arc.new(LiveSnapshot{ participants: live_participants(&owner) })
	defer { drop_owned(live) }
	if users.remote.errors.len == 0 {
		for i := 0; i < job.data.get().remote_parts.len && i < users.remote.users.len; i++ {
			participant := &job.data.get().remote_parts[i]
			peer := participant.peer_id or { continue }
			user := users.remote.users[i].clone()
			update_remote_participant(&owner, participant, peer, &user, &live.get().participants)
			drop_owned(user)
		}
		remove_departed_participants(&owner)
	} else {
		job.host.log_message(users.remote.errors[0].clone())
	}
	if users.pending.errors.len == 0 {
		mut old := []arc.Arc[callroom.User]{}
		{
			mut guard := owner.get().borrow_mut()
			for guard.data.pending.len > 0 { old << guard.data.pending.pop() }
			for i := 0; i < users.pending.users.len; i++ {
				guard.data.pending << users.pending.users[i].clone()
				id := users.pending.users[i].get().legacy_id
				if id !in guard.data.participant_ids { guard.data.participant_ids << id }
			}
			drop_owned(guard)
		}
		drop_owned(old)
	} else {
		job.host.log_message(users.pending.errors[0].clone())
	}
	update_followers(&owner, &job.data.get().followers)
	job.control.get().finishing()
	mut old_tasks := []Task{}
	mut guard := owner.get().borrow_mut()
	for guard.data.pending_updates.len > 0 { old_tasks << guard.data.pending_updates.pop() }
	empty := should_leave(guard.data)
	drop_owned(guard)
	drop_owned(old_tasks)
	if empty {
		job.host.log_message('room is empty, leaving')
		job.host.detach(leave(&owner))
	}
	mut indices := []ParticipantIndex{}
	snapshot := owner.get().borrow_mut()
	for i := 0; i < snapshot.data.remote.len; i++ {
		indices << ParticipantIndex{ user_id: snapshot.data.remote[i].user_id, index: snapshot.data.remote[i].participant_index }
	}
	user_store := snapshot.data.users.clone()
	drop_owned(snapshot)
	job.host.set_participant_indices(&user_store, &indices)
	drop_owned(user_store)
	check_invariants(&owner)
	{
		completion := owner.get().borrow_mut()
		completion.data.completed_senders[0].send()
		drop_owned(completion)
	}
	job.host.notify(owner.get().entity_id)
}

fn apply_local_participant(owner &arc.Arc[callroom.RoomCell], parts &[]ParticipantProto) {
	mut guard := owner.get().borrow_mut()
	if parts.len == 0 {
		guard.data.local.projects.clear()
		drop_owned(guard)
		return
	}
	role := parts[0].role
	changed := guard.data.local.role != role
	guard.data.local.projects = parts[0].projects.clone()
	guard.data.local.role = role
	drop_owned(guard)
	if changed {
		if role == .guest {
			mut shared := []arc.Weak[callroom.Resource]{}
			{
				mut locked := owner.get().borrow_mut()
				for locked.data.shared_projects.len > 0 {
					shared << locked.data.shared_projects.pop()
				}
				drop_owned(locked)
			}
			for i := 0; i < shared.len; i++ {
				if project := shared[i].upgrade() {
					unshare_project(owner, project) or { owner.get().host.log_message(err.msg()) }
				}
			}
			drop_owned(shared)
			{
				mut locked := owner.get().borrow_mut()
				locked.data.local.projects.clear()
				drop_owned(locked)
			}
			stop_publishing(owner)
		}
		set_joined_role(owner, role)
	}
}

fn set_joined_role(owner &arc.Arc[callroom.RoomCell], role Role) {
	mut old := []arc.Weak[callroom.Resource]{}
	{
		mut guard := owner.get().borrow_mut()
		for guard.data.joined_projects.len > 0 { old << guard.data.joined_projects.pop() }
		drop_owned(guard)
	}
	mut retained := []arc.Weak[callroom.Resource]{}
	for old.len > 0 {
		weak := old.pop()
		if project := weak.upgrade() {
			owner.get().host.project_set_role(&project, role)
			drop_owned(project)
			retained << weak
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

struct LiveSnapshot implements Owned {
	participants []LiveParticipant
}

fn live_participants(owner &arc.Arc[callroom.RoomCell]) []LiveParticipant {
	room := live_room(owner) or { return []LiveParticipant{} }
	defer { drop_owned(room) }
	return owner.get().host.remote_live_participants(&room)
}

fn update_remote_participant(owner &arc.Arc[callroom.RoomCell], proto &ParticipantProto, peer u64, user &arc.Arc[callroom.User], live &[]LiveParticipant) {
	mut old_ids := []u64{}
	mut new_ids := []u64{}
	mut guard := owner.get().borrow_mut()
	if proto.user_id !in guard.data.participant_ids { guard.data.participant_ids << proto.user_id }
	index := remote_index(guard.data, proto.user_id)
	if index >= 0 {
		for i := 0; i < guard.data.remote[index].projects.len; i++ {
			id := guard.data.remote[index].projects[i].id
			if id !in old_ids { old_ids << id }
		}
	}
	drop_owned(guard)
	for i := 0; i < proto.projects.len; i++ {
		id := proto.projects[i].id
		if id !in new_ids { new_ids << id }
		if id !in old_ids {
			owner.get().host.emit(owner.get().entity_id, Event{ kind: .remote_project_shared, users: [user.clone()], project_id: id, worktree_root_names: proto.projects[i].worktree_root_names.clone() })
		}
	}
	for id in old_ids {
		if id !in new_ids {
			retain_joined(owner, id)
			owner.get().host.emit(owner.get().entity_id, Event{ kind: .remote_project_unshared, project_id: id })
		}
	}
	location := proto.location or { Location{ kind: .external } }
	mut locked := owner.get().borrow_mut()
	existing := remote_index(locked.data, proto.user_id)
	if existing >= 0 {
		changed := locked.data.remote[existing].location != location || locked.data.remote[existing].role != proto.role
		locked.data.remote[existing].peer_id = peer
		locked.data.remote[existing].projects = proto.projects.clone()
		locked.data.remote[existing].participant_index = proto.participant_index
		locked.data.remote[existing].location = location
		locked.data.remote[existing].role = proto.role
		drop_owned(locked)
		if changed {
			owner.get().host.emit(owner.get().entity_id, Event{ kind: .participant_location_changed, participant_id: peer })
		}
		return
	}
	locked.data.remote << RemoteParticipant{ user_id: proto.user_id, user: user.clone(), participant_index: proto.participant_index, peer_id: peer, projects: proto.projects.clone(), location: location, role: proto.role, muted: true }
	sort_remote(mut locked.data.remote)
	count := locked.data.remote.len
	created := locked.data.created
	drop_owned(locked)
	// When joining a room start_room_connection gets
	// called but we have already played the join sound.
	// Dont play extra sounds over that.
	if owner.get().host.now_ms() > created + 100 {
		if proto.role == .guest {
			owner.get().host.sound(.guest_joined)
		}
		// Do not play join sound in large meetings
		else if count < 10 {
			owner.get().host.sound(.joined)
		}
	}
	identity := '${user.get().legacy_id}'
	for i := 0; i < live.len; i++ {
		if live[i].identity != identity { continue }
		for j := 0; j < live[i].publications.len; j++ {
			publication := &live[i].publications[j]
			if publication.tracks.len > 0 {
				event := LiveEvent{ kind: .track_subscribed, identity: live[i].identity.clone(), tracks: [publication.tracks[0].clone()], publications: [publication.publication.clone()] }
				livekit_room_updated(owner, event) or { owner.get().host.log_message(err.msg()) }
			}
		}
		break
	}
}

fn remove_departed_participants(owner &arc.Arc[callroom.RoomCell]) {
	mut removed := []RemoteParticipant{}
	mut guard := owner.get().borrow_mut()
	for i := guard.data.remote.len - 1; i >= 0; i-- {
		if guard.data.remote[i].user_id !in guard.data.participant_ids {
			if item := take_remote(mut guard.data, i) { removed << item }
		}
	}
	drop_owned(guard)
	for i := 0; i < removed.len; i++ {
		for j := 0; j < removed[i].projects.len; j++ {
			owner.get().host.emit(owner.get().entity_id, Event{ kind: .remote_project_unshared, project_id: removed[i].projects[j].id })
		}
		for j := 0; j < removed[i].video_tracks.len; j++ {
			owner.get().host.emit(owner.get().entity_id, Event{ kind: .remote_video_track_unsubscribed, sid: removed[i].video_tracks[j].sid.clone() })
		}
		if removed[i].video_tracks.len > 0 {
			owner.get().host.emit(owner.get().entity_id, Event{ kind: .remote_video_tracks_changed, participant_id: removed[i].peer_id })
		}
	}
	drop_owned(removed)
}

fn update_followers(owner &arc.Arc[callroom.RoomCell], followers &[]Follower) {
	mut entries := []Followers{}
	for i := 0; i < followers.len; i++ {
		leader := followers[i].leader_id or {
			owner.get().host.log_message('Follower message missing some state')
			continue
		}
		follower := followers[i].follower_id or {
			owner.get().host.log_message('Follower message missing some state')
			continue
		}
		mut found := -1
		for j := 0; j < entries.len; j++ {
			if entries[j].leader_id == leader && entries[j].project_id == followers[i].project_id {
				found = j
				break
			}
		}
		if found < 0 {
			entries << Followers{ leader_id: leader, project_id: followers[i].project_id, followers: [follower] }
		} else if follower !in entries[found].followers {
			entries[found].followers << follower
		}
	}
	mut guard := owner.get().borrow_mut()
	guard.data.follows = entries
	drop_owned(guard)
}

pub fn check_invariants(owner &arc.Arc[callroom.RoomCell]) {
	// The Rust checks are guarded by cfg(test/test-support). Enable the same
	// production-source assertions with -d callroom_test_support.
	$if callroom_test_support ? {
		client := client_for(owner)
		local_id := owner.get().host.client_user_id(&client) or { panic('missing local user') }
		drop_owned(client)
		guard := owner.get().borrow_mut()
		for i := 0; i < guard.data.remote.len; i++ {
			id := guard.data.remote[i].user.get().legacy_id
			assert id in guard.data.participant_ids
			assert id != local_id
		}
		for i := 0; i < guard.data.pending.len; i++ {
			id := guard.data.pending[i].get().legacy_id
			assert id in guard.data.participant_ids
			assert id != local_id
		}
		assert guard.data.participant_ids.len == guard.data.remote.len + guard.data.pending.len
		drop_owned(guard)
	}
}
