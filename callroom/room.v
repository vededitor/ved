// SPDX-License-Identifier: GPL-3.0-or-later
module callroom

import sync.arc

pub fn new_room(id u64, channel_id ?u64, connections []ConnectionInfo, client arc.Arc[callroom.Resource], users arc.Arc[callroom.Resource], host Host) arc.Arc[callroom.RoomCell] {
	signal := new_watch()
	owner := arc.new(RoomCell{ entity_id: host.next_entity_id(), host: host, states: [RoomData{ id: id, channel_id: channel_id, client: client, users: users, local: host.default_local_participant(), completed_senders: [WatchSender{ signal: signal.clone() }], completed_receivers: [signal] }] })
	{
		mut cell := unsafe { owner.get() }
		cell.mutex.value.init()
		cell.mutex.initialized = true
	}
	spawn_room_connection(&owner, connections)
	client_owner := client_for(&owner)
	maintain := schedule(&owner, JobData{ kind: .maintain, resources: [client_owner] })
	{
		mut guard := owner.get().borrow_mut()
		guard.data.maintain << maintain
		drop_owned(guard)
	}
	host.sound(.joined)
	for kind in [SubscriptionKind.room_updated, .released, .app_quit] {
		mut clients := []arc.Arc[callroom.Resource]{}
		if kind == .room_updated { clients << client_for(&owner) }
		subscription := host.subscribe(SubscriptionSpec{ kind: kind, target: owner.downgrade(), client: clients })
		mut guard := owner.get().borrow_mut()
		if kind == .room_updated {
			guard.data.client_subscriptions << subscription
		} else {
			guard.data.subscriptions << subscription
		}
		drop_owned(guard)
	}
	created := host.now_ms()
	{
		mut guard := owner.get().borrow_mut()
		guard.data.created = created
		drop_owned(guard)
	}
	return owner
}

fn client_for(owner &arc.Arc[callroom.RoomCell]) arc.Arc[callroom.Resource] {
	guard := owner.get().borrow_mut()
	client := guard.data.client.clone()
	drop_owned(guard)
	return client
}

fn users_for(owner &arc.Arc[callroom.RoomCell]) arc.Arc[callroom.Resource] {
	guard := owner.get().borrow_mut()
	users := guard.data.users.clone()
	drop_owned(guard)
	return users
}

fn live_room(owner &arc.Arc[callroom.RoomCell]) ?arc.Arc[callroom.Resource] {
	guard := owner.get().borrow_mut()
	if guard.data.live_kit.len == 0 {
		drop_owned(guard)
		return none
	}
	room := guard.data.live_kit[0].room.clone()
	drop_owned(guard)
	return room
}

pub fn (view &RoomView) id() u64 { return view.guard.data.id }

pub fn (view &RoomView) channel_id() ?u64 { return view.guard.data.channel_id }

pub fn (view &RoomView) is_sharing_project() bool { return view.guard.data.shared_projects.len > 0 }

pub fn (view &RoomView) status() RoomStatus { return view.guard.data.status }

pub fn (view &'a RoomView) diagnostics['a]() ?&'a arc.Arc[callroom.Resource] {
	if view.guard.data.diagnostics.len == 0 { return none }
	return &view.guard.data.diagnostics[0]
}

pub fn (view &'a RoomView) local_participant['a]() &'a LocalParticipant {
	return &view.guard.data.local
}

pub fn (view &'a RoomView) remote_participants['a]() &'a []RemoteParticipant {
	return &view.guard.data.remote
}

pub fn (view &'a RoomView) remote_participant_for_peer_id['a](id u64) ?&'a RemoteParticipant {
	for i := 0; i < view.guard.data.remote.len; i++ {
		if view.guard.data.remote[i].peer_id == id { return &view.guard.data.remote[i] }
	}
	return none
}

pub fn (view &RoomView) role_for_user(id u64) ?Role {
	index := remote_index(view.guard.data, id)
	if index < 0 { return none }
	return view.guard.data.remote[index].role
}

pub fn (view &RoomView) local_participant_is_guest() bool {
	return view.guard.data.local.role == .guest
}

pub fn (view &'a RoomView) pending_participants['a]() &'a []arc.Arc[callroom.User] {
	return &view.guard.data.pending
}

pub fn (view &'a RoomView) followers_for['a](leader_id u64, project_id u64) &'a []u64 {
	for i := 0; i < view.guard.data.follows.len; i++ {
		if view.guard.data.follows[i].leader_id == leader_id && view.guard.data.follows[i].project_id == project_id {
			return &view.guard.data.follows[i].followers
		}
	}
	return &view.guard.data.empty_followers
}

pub fn (view &RoomView) should_leave() bool { return should_leave(view.guard.data) }

fn should_leave(data &RoomData) bool {
	return data.leave_when_empty && data.pending_updates.len == 0 && data.pending.len == 0 && data.remote.len == 0 && data.pending_calls == 0
}

pub fn is_connected(owner &arc.Arc[callroom.RoomCell]) bool {
	room := live_room(owner) or { return false }
	defer { drop_owned(room) }
	return owner.get().host.live_connected(&room)
}

pub fn connection_quality(owner &arc.Arc[callroom.RoomCell]) ConnectionQuality {
	room := live_room(owner) or { return .lost }
	defer { drop_owned(room) }
	return owner.get().host.live_quality(&room)
}

pub fn local_participant_user(owner &arc.Arc[callroom.RoomCell]) ?arc.Arc[callroom.User] {
	users := users_for(owner)
	defer { drop_owned(users) }
	return owner.get().host.current_user(&users)
}

pub fn mute_on_join(host &Host) bool { return host.mute_on_join() || host.impersonating() }

pub fn input_lag(owner &arc.Arc[callroom.RoomCell]) ?u64 {
	guard := owner.get().borrow_mut()
	if guard.data.live_kit.len == 0 || guard.data.live_kit[0].input_lag.len == 0 {
		drop_owned(guard)
		return none
	}
	lag := guard.data.live_kit[0].input_lag[0].clone()
	drop_owned(guard)
	defer { drop_owned(lag) }
	microseconds := owner.get().host.input_lag_relaxed(&lag)
	if microseconds > 0 { return microseconds }
	return none
}

pub fn room_id(owner &arc.Arc[callroom.RoomCell]) Task {
	room := live_room(owner) or { return ready_task(TaskResult{ done: true }) }
	return schedule(owner, JobData{ kind: .room_id, resources: [room] })
}

pub fn get_stats(owner &arc.Arc[callroom.RoomCell]) Task {
	room := live_room(owner) or { return ready_task(TaskResult{ done: true }) }
	future := owner.get().host.begin(NativeRequest{ kind: .room_stats, resources: [room] }) or { return ready_task(TaskResult{ done: true }) }
	return schedule(owner, JobData{ kind: .stats, native: [future] })
}

pub fn set_participant_role(owner &arc.Arc[callroom.RoomCell], user_id u64, role Role) Task {
	guard := owner.get().borrow_mut()
	id := guard.data.id
	client := guard.data.client.clone()
	drop_owned(guard)
	return schedule(owner, JobData{ kind: .rpc_request, resources: [client], requests: [Request{ kind: .set_participant_role, room_id: id, user_id: user_id, role: role }] })
}

struct ClearedProjects implements Owned {
mut:
	shared []arc.Weak[callroom.Resource]
	joined []arc.Weak[callroom.Resource]
}

struct ClearedState implements Owned {
mut:
	live                 []LiveKitRoom
	diagnostics          []arc.Arc[callroom.Resource]
	participants         []RemoteParticipant
	pending              []arc.Arc[callroom.User]
	client_subscriptions []Resource
	updates              []Task
	maintain             []Task
}

fn drain_projects(mut data RoomData) ClearedProjects {
	mut removed := ClearedProjects{}
	for data.shared_projects.len > 0 { removed.shared << data.shared_projects.pop() }
	for data.joined_projects.len > 0 { removed.joined << data.joined_projects.pop() }
	return removed
}

fn close_projects(projects &ClearedProjects, host &Host) {
	for i := 0; i < projects.shared.len; i++ {
		if project := projects.shared[i].upgrade() {
			host.project_unshare(&project) or { host.log_message(err.msg()) }
			drop_owned(project)
		}
	}
	for i := 0; i < projects.joined.len; i++ {
		if project := projects.joined[i].upgrade() {
			host.project_disconnect(&project)
			host.project_close(&project)
			drop_owned(project)
		}
	}
}

fn drain_state(mut data RoomData) ClearedState {
	mut removed := ClearedState{}
	data.status = .offline
	for data.remote.len > 0 { removed.participants << data.remote.pop() }
	for data.pending.len > 0 { removed.pending << data.pending.pop() }
	data.participant_ids.clear()
	for data.client_subscriptions.len > 0 {
		removed.client_subscriptions << data.client_subscriptions.pop()
	}
	for data.live_kit.len > 0 { removed.live << data.live_kit.pop() }
	for data.diagnostics.len > 0 { removed.diagnostics << data.diagnostics.pop() }
	for data.pending_updates.len > 0 { removed.updates << data.pending_updates.pop() }
	for data.maintain.len > 0 { removed.maintain << data.maintain.pop() }
	return removed
}

pub fn clear_state(owner &arc.Arc[callroom.RoomCell]) {
	mut guard := owner.get().borrow_mut()
	projects := drain_projects(mut guard.data)
	drop_owned(guard)
	close_projects(&projects, &owner.get().host)
	drop_owned(projects)
	mut second := owner.get().borrow_mut()
	removed := drain_state(mut second.data)
	drop_owned(second)
	drop_owned(removed)
}

fn clear_state_data(mut state RoomData, host &Host) {
	projects := drain_projects(mut state)
	close_projects(&projects, host)
	drop_owned(projects)
	removed := drain_state(mut state)
	drop_owned(removed)
}

fn leave_state(mut state RoomData, host &Host) Task {
	if state.status.is_offline() { return failed_task('room is offline') }
	host.log_message('leaving room')
	host.sound(.leave)
	clear_state_data(mut state, host)
	future := host.begin(NativeRequest{ kind: .rpc, resources: [state.client.clone()], request: Request{ kind: .leave_room } }) or { return failed_task(err.msg()) }
	return schedule_free(JobData{ kind: .rpc_future, native: [future] }, host)
}

pub fn leave_internal(owner &arc.Arc[callroom.RoomCell]) Task {
	guard := owner.get().borrow_mut()
	offline := guard.data.status.is_offline()
	drop_owned(guard)
	if offline { return failed_task('room is offline') }
	owner.get().host.log_message('leaving room')
	owner.get().host.sound(.leave)
	clear_state(owner)
	client := client_for(owner)
	future := owner.get().host.begin(NativeRequest{ kind: .rpc, resources: [client], request: Request{ kind: .leave_room } }) or { return failed_task(err.msg()) }
	return schedule_free(JobData{ kind: .rpc_future, native: [future] }, &owner.get().host)
}

pub fn emit_video_track_unsubscribed_events(owner &arc.Arc[callroom.RoomCell]) {
	mut ids := []string{}
	guard := owner.get().borrow_mut()
	for i := 0; i < guard.data.remote.len; i++ {
		for j := 0; j < guard.data.remote[i].video_tracks.len; j++ {
			ids << guard.data.remote[i].video_tracks[j].sid.clone()
		}
	}
	drop_owned(guard)
	for i := 0; i < ids.len; i++ {
		owner.get().host.emit(owner.get().entity_id, Event{ kind: .remote_video_track_unsubscribed, sid: ids[i].clone() })
	}
}

pub fn leave(owner &arc.Arc[callroom.RoomCell]) Task {
	owner.get().host.notify(owner.get().entity_id)
	emit_video_track_unsubscribed_events(owner)
	return leave_internal(owner)
}

pub fn released(owner &arc.Arc[callroom.RoomCell]) {
	guard := owner.get().borrow_mut()
	online := guard.data.status.is_online()
	drop_owned(guard)
	if online { detach_log(leave_internal(owner), &owner.get().host) }
}

pub fn app_will_quit(owner &arc.Arc[callroom.RoomCell]) Task {
	guard := owner.get().borrow_mut()
	online := guard.data.status.is_online()
	drop_owned(guard)
	if !online { return ready_task(TaskResult{ done: true }) }
	task := leave_internal(owner)
	return schedule_free(JobData{ kind: .ignore_child, children: [task] }, &owner.get().host)
}

pub fn room_update_completed(owner &arc.Arc[callroom.RoomCell]) Task {
	guard := owner.get().borrow_mut()
	signal := guard.data.completed_receivers[0].clone()
	drop_owned(guard)
	return schedule_free(JobData{ kind: .watch_completed, signals: [signal] }, &owner.get().host)
}

/// Returns the most 'active' projects, defined as most people in the project
pub fn most_active_project(owner &arc.Arc[callroom.RoomCell]) ?ActiveProject {
	mut counts := []ProjectCount{}
	mut local_ids := []u64{}
	guard := owner.get().borrow_mut()
	for i := 0; i < guard.data.remote.len; i++ {
		participant := &guard.data.remote[i]
		if participant.location.kind == .shared_project {
			index := ensure_count(mut counts, participant.location.project_id)
			counts[index].count++
		}
		for j := 0; j < participant.projects.len; j++ {
			index := ensure_count(mut counts, participant.projects[j].id)
			counts[index].host = participant.user.get().legacy_id
		}
	}
	for i := 0; i < guard.data.local.projects.len; i++ {
		local_ids << guard.data.local.projects[i].id
	}
	users := guard.data.users.clone()
	drop_owned(guard)
	if user := owner.get().host.current_user(&users) {
		for id in local_ids {
			index := ensure_count(mut counts, id)
			counts[index].host = user.get().legacy_id
		}
		drop_owned(user)
	}
	drop_owned(users)
	mut maximum := u32(0)
	mut result := []ActiveProject{}
	for i := 0; i < counts.len; i++ {
		if host_id := counts[i].host {
			if result.len == 0 || counts[i].count >= maximum {
				maximum = counts[i].count
				result.clear()
				result << ActiveProject{ project_id: counts[i].id, host_id: host_id }
			}
		}
	}
	if result.len == 0 { return none }
	return result[0]
}

fn ensure_count(mut counts []ProjectCount, id u64) int {
	for i := 0; i < counts.len; i++ { if counts[i].id == id { return i } }
	counts << ProjectCount{ id: id }
	return counts.len - 1
}
