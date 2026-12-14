// SPDX-License-Identifier: GPL-3.0-or-later
module callroom

import sync.arc

struct CbFuture implements Owned {
	id      u64
	request arc.Arc[callroom.NativeRequest]
}

struct CbProject {
	id u64
mut:
	remote_id    ?u64
	disconnected bool
	role         Role
}

__global (
	cb_next              u64
	cb_ids               []u64
	cb_releases          map[u64]int
	cb_jobs              []Job
	cb_job_ids           []u64
	cb_detached          []Task
	cb_specs             []SubscriptionSpec
	cb_spec_ids          []u64
	cb_futures           []CbFuture
	cb_users             []arc.Arc[callroom.User]
	cb_projects          []CbProject
	cb_actions           []string
	cb_requests          []Request
	cb_events            []Event
	cb_live_events       []LiveEvent
	cb_now               u64
	cb_status            ClientStatus
	cb_status_changes    []ClientStatus
	cb_rejoin_failures   int
	cb_user_delays       map[u64]int
	cb_users_fail        bool
	cb_call_fail         bool
	cb_mute_join         bool
	cb_join_response     Response
	cb_notifications     int
	cb_publication_count u64
)

fn cb_release(id u64) {
	cb_releases[id] = (cb_releases[id] or { 0 }) + 1
	mut jobs := []Job{}
	mut ids := []u64{}
	for cb_jobs.len > 0 {
		job := cb_jobs.pop()
		job_id := cb_job_ids.pop()
		if job_id == id {
			drop_owned(job)
		} else {
			jobs << job
			ids << job_id
		}
	}
	for jobs.len > 0 {
		cb_jobs << jobs.pop()
		cb_job_ids << ids.pop()
	}
	mut specs := []SubscriptionSpec{}
	mut spec_ids := []u64{}
	for cb_specs.len > 0 {
		spec := cb_specs.pop()
		spec_id := cb_spec_ids.pop()
		if spec_id == id {
			drop_owned(spec)
		} else {
			specs << spec
			spec_ids << spec_id
		}
	}
	for specs.len > 0 {
		cb_specs << specs.pop()
		cb_spec_ids << spec_ids.pop()
	}
	mut futures := []CbFuture{}
	for cb_futures.len > 0 {
		future := cb_futures.pop()
		if future.id == id { drop_owned(future) } else { futures << future }
	}
	for futures.len > 0 { cb_futures << futures.pop() }
}

fn cb_resource() Resource {
	cb_next++
	cb_ids << cb_next
	return Resource{ id: cb_next, release: cb_release }
}

fn cb_arc() arc.Arc[callroom.Resource] { return arc.new(cb_resource()) }

fn cb_user(id u64) arc.Arc[callroom.User] {
	for i := 0; i < cb_users.len; i++ {
		if cb_users[i].get().legacy_id == id { return cb_users[i].clone() }
	}
	user := arc.new(User{ legacy_id: id, name: 'User ${id}', native: cb_resource() })
	cb_users << user.clone()
	return user
}

fn cb_project(id ?u64) arc.Arc[callroom.Resource] {
	project := cb_arc()
	cb_projects << CbProject{ id: project.get().id, remote_id: id }
	return project
}

fn cb_project_index(project &arc.Arc[callroom.Resource]) int {
	for i := 0; i < cb_projects.len; i++ { if cb_projects[i].id == project.get().id { return i } }
	panic('missing fixture project')
}

fn cb_cleanup() {
	for cb_events.len > 0 {
		event := cb_events.pop()
		drop_owned(event)
	}
	for cb_live_events.len > 0 {
		event := cb_live_events.pop()
		drop_owned(event)
	}
	for cb_detached.len > 0 {
		task := cb_detached.pop()
		drop_owned(task)
	}
	for cb_jobs.len > 0 {
		job := cb_jobs.pop()
		cb_job_ids.pop()
		drop_owned(job)
	}
	for cb_specs.len > 0 {
		spec := cb_specs.pop()
		cb_spec_ids.pop()
		drop_owned(spec)
	}
	for cb_users.len > 0 {
		user := cb_users.pop()
		drop_owned(user)
	}
	for cb_requests.len > 0 {
		request := cb_requests.pop()
		drop_owned(request)
	}
}

fn cb_reset() {
	cb_cleanup()
	cb_next = 2000
	cb_ids = []u64{}
	cb_releases = map[u64]int{}
	cb_job_ids = []u64{}
	cb_spec_ids = []u64{}
	cb_projects = []CbProject{}
	cb_actions = []string{}
	cb_status = .connected
	cb_status_changes = []ClientStatus{}
	cb_rejoin_failures = 0
	cb_user_delays = map[u64]int{}
	cb_users_fail = false
	cb_call_fail = false
	cb_mute_join = false
	cb_now = 0
	cb_notifications = 0
	cb_publication_count = 0
	cb_join_response = Response{
		rooms:      [RoomProto{
			id:           70
			participants: [
				ParticipantProto{ user_id: 1, peer_id: 11, role: .member },
				ParticipantProto{ user_id: 2, peer_id: 22, role: .member },
			]
		}]
		channel_id: 10
	}
}

fn cb_assert_released() {
	cb_cleanup()
	for id in cb_ids {
		assert (cb_releases[id] or { 0 }) == 1, 'native ${id} releases ${(cb_releases[id] or { 0 })}; ${cb_actions}'
	}
	assert cb_futures.len == 0
}

fn cb_enqueue(job Job) !Resource {
	resource := cb_resource()
	cb_jobs << job
	cb_job_ids << resource.id
	return resource
}

fn cb_detach(task Task) { cb_detached << task }

fn cb_ready_data(data &JobData) bool {
	if data.kind in [.maintain, .events] { return false }
	if data.kind == .ignore_child {
		result := data.children[0].poll()
		ready := result.done || result.cancelled
		drop_owned(result)
		return ready
	}
	return true
}

fn cb_ready_at(jobs &[]Job, index int) bool {
	data := jobs[index].data.clone()
	ready := cb_ready_data(data.get())
	drop_owned(data)
	return ready
}

fn cb_take_job(index int) Job {
	mut selected := []Job{}
	mut retained := []Job{}
	mut ids := []u64{}
	for cb_jobs.len > 0 {
		position := cb_jobs.len - 1
		job := cb_jobs.pop()
		id := cb_job_ids.pop()
		if position == index {
			selected << job
		} else {
			retained << job
			ids << id
		}
	}
	for retained.len > 0 {
		cb_jobs << retained.pop()
		cb_job_ids << ids.pop()
	}
	return selected.pop()
}

fn cb_wait() ! {
	cb_now += 1000
	for i := 0; i < cb_jobs.len; i++ {
		if cb_ready_at(&cb_jobs, i) {
			job := cb_take_job(i)
			run_job(job)
			return
		}
	}
}

fn cb_drain() {
	for {
		mut found := -1
		for i := 0; i < cb_jobs.len; i++ {
			if cb_ready_at(&cb_jobs, i) {
				found = i
				break
			}
		}
		if found < 0 { break }
		job := cb_take_job(found)
		run_job(job)
	}
}

fn cb_run_kind(kind JobKind) {
	for i := 0; i < cb_jobs.len; i++ {
		if cb_jobs[i].data.get().kind == kind {
			job := cb_take_job(i)
			run_job(job)
			return
		}
	}
	panic('no queued ${kind}')
}

fn cb_begin(request NativeRequest) !Resource {
	cb_actions << 'begin:${request.kind}'
	if request.kind == .rpc {
		cb_requests << request.request.clone()
		cb_actions << 'request:${request.request.kind}'
	}
	resource := cb_resource()
	if request.kind == .get_users && request.user_ids.len > 0 && request.user_ids[0] == 2 {
		cb_user_delays[resource.id] = 2
	}
	cb_futures << CbFuture{ id: resource.id, request: arc.new(request) }
	return resource
}

fn cb_poll(resource &Resource) !NativePoll {
	mut index := -1
	for i := 0; i < cb_futures.len; i++ {
		if cb_futures[i].id == resource.id {
			index = i
			break
		}
	}
	assert index >= 0
	request_owner := cb_futures[index].request.clone()
	defer { drop_owned(request_owner) }
	request := request_owner.get()
	match request.kind {
		.get_users {
			cb_actions << 'poll_users:${request.user_ids}'
			if cb_users_fail && u64(2) in request.user_ids { return error('user lookup failed') }
			delay := cb_user_delays[resource.id] or { 0 }
			if delay > 0 {
				cb_user_delays[resource.id] = delay - 1
				return NativePoll{}
			}
			mut users := []arc.Arc[callroom.User]{}
			for id in request.user_ids { users << cb_user(id) }
			return NativePoll{ ready: true, users: users }
		}
		.rpc {
			match request.request.kind {
				.create_room, .join_channel, .join_room {
					return NativePoll{ ready: true, response: cb_join_response.clone() }
				}
				.share_project {
					return NativePoll{ ready: true, response: Response{ project_id: 55 } }
				}
				.rejoin_room {
					if cb_rejoin_failures > 0 {
						cb_rejoin_failures--
						return error('rejoin failed')
					}
					return NativePoll{ ready: true, response: Response{ rooms: [RoomProto{ id: 70, participants: [ParticipantProto{ user_id: 1, peer_id: 11, role: .member }] }], message_id: 91 } }
				}
				.call_user {
					if cb_call_fail { return error('call failed') }
					return NativePoll{ ready: true }
				}
				else { return NativePoll{ ready: true } }
			}
		}
		.connect {
			return NativePoll{ ready: true, resources: [cb_arc()], events: [cb_resource()] }
		}
		.project_in_room {
			return NativePoll{ ready: true, resources: [cb_project(request.project_id)] }
		}
		.room_sid { return NativePoll{ ready: true, text: 'sid-1' } }
		.room_stats { return NativePoll{ ready: true, resources: [cb_arc()] } }
		.publish_microphone, .publish_screen, .publish_wayland {
			cb_publication_count++
			publication := arc.new(Publication{ native: cb_resource(), sid: 'track-${cb_publication_count}', is_audio: request.kind == .publish_microphone })
			return NativePoll{
				ready:        true
				publications: [PublicationResult{
					publication: publication
					streams:     [cb_resource()]
					input_lag:   if request.kind == .publish_microphone {
						[cb_arc()]
					} else {
						[]arc.Arc[callroom.Resource]{}
					}
					failures:    if request.kind == .publish_wayland {
						[cb_resource()]
					} else {
						[]Resource{}
					}
				}]
			}
		}
		.unpublish_local, .unpublish_track {
			cb_actions << 'unpublish:${request.sid}'
			return NativePoll{ ready: true }
		}
	}
}

fn cb_id() u64 { return 42 }

fn cb_clock() u64 { return cb_now }

fn cb_client_id(_ &arc.Arc[callroom.Resource]) ?u64 { return 1 }

fn cb_current_user(_ &arc.Arc[callroom.Resource]) ?arc.Arc[callroom.User] { return cb_user(1) }

fn cb_default_local() LocalParticipant { return LocalParticipant{ role: .member } }

fn cb_subscribe(spec SubscriptionSpec) Resource {
	resource := cb_resource()
	cb_specs << spec
	cb_spec_ids << resource.id
	return resource
}

fn cb_send(_ &arc.Arc[callroom.Resource], request &Request) ! {
	cb_requests << request.clone()
	cb_actions << 'send:${request.kind}'
}

fn cb_notify(_ u64) { cb_notifications++ }

fn cb_emit(_ u64, event Event) {
	cb_actions << 'event:${event.kind}:${event.project_id}:${event.participant_id}:${event.sid}'
	cb_events << event
	old := cb_events.pop()
	drop_owned(old)
}

fn cb_sound(sound Sound) { cb_actions << 'sound:${sound}' }

fn cb_log(message &string) { cb_actions << 'log:${*message}' }

fn cb_mute_setting() bool { return cb_mute_join }

fn cb_false() bool { return false }

fn cb_snapshot(project &arc.Arc[callroom.Resource]) ProjectSnapshot {
	index := cb_project_index(project)
	return ProjectSnapshot{ remote_id: cb_projects[index].remote_id, disconnected: cb_projects[index].disconnected, metadata: [WorktreeMetadata{ id: 1 }], worktrees: [WorktreeState{ id: 1, completed_scan_id: 9 }], repositories: [RepositoryState{ id: 2, scan_id: 8 }], via_remote_server: true, windows_paths: true }
}

fn cb_features() []string { return ['feature'] }

fn cb_shared(project &arc.Arc[callroom.Resource], id u64) ! {
	index := cb_project_index(project)
	cb_projects[index].remote_id = id
	cb_actions << 'shared:${id}'
}

fn cb_unshare(project &arc.Arc[callroom.Resource]) ! {
	index := cb_project_index(project)
	cb_projects[index].remote_id = none
	cb_actions << 'unshared:${project.get().id}'
}

fn cb_disconnect(project &arc.Arc[callroom.Resource]) {
	index := cb_project_index(project)
	cb_projects[index].disconnected = true
	cb_actions << 'disconnect:${project.get().id}'
}

fn cb_close(project &arc.Arc[callroom.Resource]) { cb_actions << 'close:${project.get().id}' }

fn cb_role(project &arc.Arc[callroom.Resource], role Role) {
	index := cb_project_index(project)
	cb_projects[index].role = role
	cb_actions << 'role:${role}'
}

fn cb_reshared(_ &arc.Arc[callroom.Resource], response &ProjectResponse) ! {
	cb_actions << 'reshared:${response.id}'
}

fn cb_rejoined(_ &arc.Arc[callroom.Resource], response &ProjectResponse, message_id u32) ! {
	cb_actions << 'rejoined:${response.id}:${message_id}'
}

fn cb_indices(_ &arc.Arc[callroom.Resource], indices &[]ParticipantIndex) {
	cb_actions << 'indices:${indices.len}'
}

fn cb_status_stream(_ &arc.Arc[callroom.Resource]) Resource { return cb_resource() }

fn cb_status_try(_ &Resource) {}

fn cb_status_current(_ &Resource) ClientStatus { return cb_status }

fn cb_status_next(_ &Resource) !StatusPoll {
	if cb_status_changes.len == 0 { return StatusPoll{} }
	cb_status_changes.reverse_in_place()
	cb_status = cb_status_changes.pop()
	cb_status_changes.reverse_in_place()
	return StatusPoll{ ready: true }
}

fn cb_connected(_ &arc.Arc[callroom.Resource]) bool { return true }

fn cb_name(_ &arc.Arc[callroom.Resource]) string { return 'fixture' }

fn cb_quality(_ &arc.Arc[callroom.Resource]) ConnectionQuality { return .good }

fn cb_live_participant(_ &arc.Arc[callroom.Resource]) arc.Arc[callroom.Resource] { return cb_arc() }

fn cb_live_participants(_ &arc.Arc[callroom.Resource]) []LiveParticipant {
	return []LiveParticipant{}
}

fn cb_event_next(_ &Resource) !EventPoll {
	if cb_live_events.len == 0 { return EventPoll{ closed: true } }
	cb_live_events.reverse_in_place()
	event := cb_live_events.pop()
	cb_live_events.reverse_in_place()
	return EventPoll{ ready: true, events: [event] }
}

fn cb_audio(_ &arc.Arc[callroom.Resource], _ &arc.Arc[callroom.Resource]) !Resource {
	cb_actions << 'play_audio'
	return cb_resource()
}

fn cb_enabled(publication &arc.Arc[callroom.Publication], enabled bool) {
	cb_actions << 'enabled:${publication.get().sid}:${enabled}'
}

fn cb_muted(publication &arc.Arc[callroom.Publication], muted bool) {
	cb_actions << 'muted:${publication.get().sid}:${muted}'
}

fn cb_tokio() Resource { return cb_resource() }

fn cb_lag(_ &arc.Arc[callroom.Resource]) u64 { return 71 }

fn cb_metadata(_ &Resource) ?u64 { return 9 }

fn cb_failure(_ &Resource) !StatusPoll { return StatusPoll{ ready: true, closed: true } }

fn cb_diagnostics(target arc.Weak[callroom.RoomCell]) arc.Arc[callroom.Resource] {
	drop_owned(target)
	return cb_arc()
}

fn cb_host() Host {
	return Host{ enqueue: cb_enqueue, detach: cb_detach, wait_io: cb_wait, begin: cb_begin, poll: cb_poll, next_entity_id: cb_id, now_ms: cb_clock, client_user_id: cb_client_id, current_user: cb_current_user, default_local_participant: cb_default_local, subscribe: cb_subscribe, send: cb_send, notify: cb_notify, emit: cb_emit, sound: cb_sound, log: cb_log, mute_on_join: cb_mute_setting, impersonating: cb_false, is_staff: cb_false, project_snapshot: cb_snapshot, project_features: cb_features, project_shared: cb_shared, project_unshare: cb_unshare, project_disconnect: cb_disconnect, project_close: cb_close, project_set_role: cb_role, project_reshared: cb_reshared, project_rejoined: cb_rejoined, set_participant_indices: cb_indices, status_stream: cb_status_stream, status_try_recv: cb_status_try, status_current: cb_status_current, status_next: cb_status_next, live_connected: cb_connected, live_name: cb_name, live_quality: cb_quality, local_live_participant: cb_live_participant, remote_live_participants: cb_live_participants, event_next: cb_event_next, play_audio: cb_audio, publication_enabled: cb_enabled, publication_mute: cb_muted, tokio_handle: cb_tokio, input_lag_relaxed: cb_lag, screen_metadata_id: cb_metadata, wayland_failure: cb_failure, diagnostics: cb_diagnostics }
}

fn cb_room() arc.Arc[callroom.RoomCell] {
	return new_room(70, 10, [], cb_arc(), cb_arc(), cb_host())
}

fn cb_await(task &Task) TaskResult {
	host := cb_host()
	return task.await_result(&host) or { panic(err) }
}

fn cb_expect_error(task &Task, message string) {
	host := cb_host()
	if _ := task.await_result(&host) {
		assert false
	} else {
		assert err.msg().contains(message), err.msg()
	}
}

fn cb_update(owner &arc.Arc[callroom.RoomCell], room RoomProto) {
	apply_room_update(owner, room) or { panic(err) }
	cb_drain()
}

fn cb_count(prefix string) int {
	mut count := 0
	for i := 0; i < cb_actions.len; i++ { if cb_actions[i].starts_with(prefix) { count++ } }
	return count
}

fn cb_request_count(kind RequestKind) int {
	mut count := 0
	for i := 0; i < cb_requests.len; i++ { if cb_requests[i].kind == kind { count++ } }
	return count
}

fn cb_constructor_scope() {
	owner := cb_room()
	weak := owner.downgrade()
	{
		state := view(&owner)
		assert state.id() == 70
		assert state.channel_id() == ?u64(10)
		assert state.status() == .online
		assert !state.local_participant_is_guest()
		assert state.local_participant().role == .member
		assert state.remote_participants().len == 0
		assert state.pending_participants().len == 0
		assert state.followers_for(1, 2).len == 0
		assert !state.is_sharing_project()
		assert !state.should_leave()
		drop_owned(state)
	}
	assert !is_connected(&owner)
	assert connection_quality(&owner) == .lost
	assert input_lag(&owner) == none
	user := local_participant_user(&owner) or { panic('missing current user') }
	assert user.get().legacy_id == 1
	drop_owned(user)
	watch := room_update_completed(&owner)
	drop_owned(owner)
	if unexpected := weak.upgrade() {
		drop_owned(unexpected)
		assert false
	}
	result := cb_await(&watch)
	assert result.done
	drop_owned(result)
	drop_owned(watch)
	drop_owned(weak)
	cb_drain()
	assert cb_request_count(.leave_room) == 1
	assert cb_count('sound:joined') == 1
	assert cb_count('sound:leave') == 1
}

fn cb_rejoining_drop_scope() {
	owner := cb_room()
	{
		mut guard := owner.get().borrow_mut()
		guard.data.status = .rejoining
		drop_owned(guard)
	}
	drop_owned(owner)
	cb_drain()
	assert cb_request_count(.leave_room) == 0
}

fn test_room_constructor_borrowed_queries_watch_and_exact_release() {
	cb_reset()
	cb_constructor_scope()
	cb_assert_released()
	cb_reset()
	cb_rejoining_drop_scope()
	cb_assert_released()
}

fn cb_participants_scope() {
	owner := cb_room()
	cb_now = 200
	cb_update(&owner, RoomProto{
		id:               70
		participants:     [
			ParticipantProto{ user_id: 2, peer_id: 22, participant_index: 5, role: .member, projects: [RemoteProject{ id: 20, worktree_root_names: ['remote'] }], location: Location{ kind: .shared_project, project_id: 20 } },
			ParticipantProto{ user_id: 1, peer_id: 11, role: .member, projects: [RemoteProject{ id: 10 }] },
			ParticipantProto{ user_id: 3, role: .guest },
		]
		pending_user_ids: [u64(4)]
		followers:        [Follower{ project_id: 20, leader_id: 22, follower_id: 44 },
			Follower{ project_id: 20, leader_id: 22, follower_id: 44 },
			Follower{ project_id: 20, follower_id: 66 }]
	})
	{
		state := view(&owner)
		assert state.remote_participants().len == 1
		assert (*state.remote_participants())[0].user_id == 2
		assert (*state.remote_participants())[0].participant_index == 5
		assert state.pending_participants().len == 1
		assert (*state.pending_participants())[0].get().legacy_id == 4
		assert *state.followers_for(22, 20) == [u64(44)]
		assert state.role_for_user(2) == ?Role(.member)
		assert state.role_for_user(3) == none
		drop_owned(state)
	}
	assert cb_count('begin:get_users') == 2
	assert cb_count('poll_users:[4]') == 1
	assert cb_count('poll_users:[2, 3]') == 3
	active := most_active_project(&owner) or { panic('missing active project') }
	assert active.project_id == 20 && active.host_id == 2
	joined := cb_project(20)
	shared := cb_project(30)
	{
		mut guard := owner.get().borrow_mut()
		insert_weak(mut guard.data.joined_projects, &joined)
		insert_weak(mut guard.data.shared_projects, &shared)
		drop_owned(guard)
	}
	before_locations := cb_count('event:participant_location_changed:')
	cb_update(&owner, RoomProto{
		id:           70
		participants: [
			ParticipantProto{ user_id: 1, peer_id: 11, role: .member },
			ParticipantProto{ user_id: 2, peer_id: 23, role: .member, projects: [RemoteProject{ id: 21 }], location: Location{ kind: .shared_project, project_id: 20 } },
		]
	})
	assert cb_count('event:participant_location_changed:') == before_locations
	assert cb_count('disconnect:${joined.get().id}') == 1
	assert cb_count('event:remote_project_shared:21:') == 1
	assert cb_count('event:remote_project_unshared:20:') == 1
	cb_update(&owner, RoomProto{
		id:           70
		participants: [
			ParticipantProto{ user_id: 1, peer_id: 11, role: .guest, projects: [RemoteProject{ id: 30 }] },
			ParticipantProto{ user_id: 2, peer_id: 23, role: .member, projects: [RemoteProject{ id: 21 }] },
		]
	})
	{
		state := view(&owner)
		assert state.local_participant_is_guest()
		assert state.local_participant().projects.len == 0
		assert !state.is_sharing_project()
		drop_owned(state)
	}
	assert cb_count('unshared:${shared.get().id}') == 1
	cb_users_fail = true
	cb_update(&owner, RoomProto{
		id:           70
		participants: [
			ParticipantProto{ user_id: 1, role: .guest },
			ParticipantProto{ user_id: 2, peer_id: 24, role: .admin },
		]
	})
	cb_users_fail = false
	{
		state := view(&owner)
		assert state.remote_participants().len == 1
		assert (*state.remote_participants())[0].peer_id == 23
		drop_owned(state)
	}
	assert cb_count('log:user lookup failed') == 1
	cb_update(&owner, RoomProto{ id: 70, participants: [ParticipantProto{ user_id: 1, role: .guest }] })
	{
		state := view(&owner)
		assert state.remote_participants().len == 0
		drop_owned(state)
	}
	apply_room_update(&owner, RoomProto{ id: 70, participants: [ParticipantProto{ user_id: 1, role: .guest }], pending_user_ids: [u64(6)] }) or { panic(err) }
	apply_room_update(&owner, RoomProto{ id: 70, participants: [ParticipantProto{ user_id: 1, role: .guest }], pending_user_ids: [u64(7)] }) or { panic(err) }
	cb_drain()
	assert cb_count('poll_users:[6]') == 0
	{
		state := view(&owner)
		assert state.pending_participants().len == 1
		assert (*state.pending_participants())[0].get().legacy_id == 7
		drop_owned(state)
	}
	drop_owned(joined)
	drop_owned(shared)
	drop_owned(owner)
	cb_drain()
}

fn test_participant_join_diff_roles_followers_and_lookup_failure() {
	cb_reset()
	cb_participants_scope()
	cb_assert_released()
}

fn cb_track_event(owner &arc.Arc[callroom.RoomCell], kind LiveEventKind, track_kind TrackKind, sid string, identity string, muted bool) ! {
	publication := arc.new(Publication{ native: cb_resource(), sid: sid.clone(), is_audio: track_kind == .audio, is_muted: muted })
	track := RemoteTrack{ kind: track_kind, sid: sid.clone(), native: cb_arc() }
	livekit_room_updated(owner, LiveEvent{ kind: kind, identity: identity.clone(), tracks: [track], publications: [publication] })!
}

fn cb_event_scope() {
	owner := cb_room()
	cb_update(&owner, RoomProto{
		id:           70
		participants: [
			ParticipantProto{ user_id: 1, role: .member },
			ParticipantProto{ user_id: 2, peer_id: 22, role: .member },
		]
	})
	{
		mut guard := owner.get().borrow_mut()
		guard.data.live_kit << LiveKitRoom{ room: cb_arc(), deafened: true }
		drop_owned(guard)
	}
	cb_track_event(&owner, .track_subscribed, .audio, 'audio', '2', false) or { panic(err) }
	assert cb_actions.index('enabled:audio:false') < cb_actions.index('event:remote_audio_tracks_changed:0:22:')
	assert cb_actions.index('event:remote_audio_tracks_changed:0:22:') < cb_actions.index('play_audio')
	cb_track_event(&owner, .track_subscribed, .audio, 'audio', '2', false) or { panic(err) }
	cb_track_event(&owner, .track_muted, .audio, 'absent', '2', true) or { panic(err) }
	{
		state := view(&owner)
		assert (*state.remote_participants())[0].audio_tracks.len == 1
		assert !(*state.remote_participants())[0].muted
		drop_owned(state)
	}
	cb_track_event(&owner, .track_muted, .audio, 'audio', '2', true) or { panic(err) }
	livekit_room_updated(&owner, LiveEvent{
		kind:     .active_speakers_changed
		speakers: [
			'junk',
			'-2',
			'+2',
			'1',
		]
	}) or { panic(err) }
	{
		guard := owner.get().borrow_mut()
		assert guard.data.remote[0].muted
		assert guard.data.remote[0].speaking
		assert guard.data.live_kit[0].speaking
		drop_owned(guard)
	}
	cb_track_event(&owner, .track_unsubscribed, .audio, 'audio', '2', false) or { panic(err) }
	cb_track_event(&owner, .track_subscribed, .video, 'screen', '2', false) or { panic(err) }
	cb_track_event(&owner, .track_unsubscribed, .video, 'screen', '2', false) or { panic(err) }
	assert cb_count('event:remote_video_track_unsubscribed:0:0:screen') == 1
	for invalid in ['', '-', '-2', ' 2', '2 ', '18446744073709551616'] {
		if _ := participant_user_id(&invalid) {
			assert false
		}
	}
	maximum := '18446744073709551615'
	assert participant_user_id(&maximum) or { panic(err) } == u64(18446744073709551615)
	if _ := cb_track_event(&owner, .track_subscribed, .video, 'unknown', '9', false) {
		assert false
	} else {
		assert err.msg().contains('unknown participant')
	}
	local_publication := arc.new(Publication{ native: cb_resource(), sid: 'local-audio', is_audio: true })
	{
		mut guard := owner.get().borrow_mut()
		guard.data.live_kit[0].microphone_tracks << LocalTrack{ kind: .published, publications: [local_publication.clone()], streams: [cb_resource()] }
		guard.data.live_kit[0].input_lag << cb_arc()
		drop_owned(guard)
	}
	livekit_room_updated(&owner, LiveEvent{ kind: .local_track_unpublished, publications: [local_publication] }) or { panic(err) }
	{
		guard := owner.get().borrow_mut()
		assert guard.data.live_kit[0].microphone_tracks.len == 0
		assert guard.data.live_kit[0].input_lag.len == 1
		drop_owned(guard)
	}
	livekit_room_updated(&owner, LiveEvent{ kind: .disconnected, reason: 'fixture' }) or { panic(err) }
	cb_drain()
	{
		state := view(&owner)
		assert state.status().is_offline()
		assert state.remote_participants().len == 0
		drop_owned(state)
	}
	drop_owned(owner)
}

fn test_native_events_audio_video_identity_and_disconnect() {
	cb_reset()
	cb_event_scope()
	cb_assert_released()
}

fn cb_project_scope() {
	owner := cb_room()
	project := cb_project(none)
	location_task := set_location(&owner, [project.clone()])
	drop_owned(cb_await(&location_task))
	drop_owned(location_task)
	share_task := share_project(&owner, project.clone())
	share_result := cb_await(&share_task)
	assert share_result.id == ?u64(55)
	drop_owned(share_result)
	drop_owned(share_task)
	mut share_index := -1
	for i := 0; i < cb_requests.len; i++ {
		if cb_requests[i].kind == .share_project { share_index = i }
	}
	assert share_index >= 0
	assert cb_requests[share_index].is_ssh_project
	assert cb_requests[share_index].windows_paths == ?bool(true)
	assert cb_requests[share_index].features == ['feature']
	assert cb_requests[share_index].worktrees[0].id == 1
	assert cb_requests.last().location == ?Location(Location{ kind: .shared_project, project_id: 55 })
	unshare_project(&owner, project.clone()) or { panic(err) }
	cb_drain()
	assert cb_actions.index('send:unshare_project') < cb_actions.index('unshared:${project.get().id}')
	assert cb_requests.last().location == ?Location(Location{ kind: .unshared_project })
	{
		state := view(&owner)
		assert state.is_sharing_project()
		drop_owned(state)
	}
	joined_task := join_project(&owner, 90, cb_arc(), cb_arc())
	joined_result := cb_await(&joined_task)
	assert joined_result.resources.len == 1
	assert cb_projects[cb_project_index(&joined_result.resources[0])].remote_id == ?u64(90)
	drop_owned(joined_result)
	drop_owned(joined_task)
	role_task := set_participant_role(&owner, 9, .talker)
	drop_owned(cb_await(&role_task))
	drop_owned(role_task)
	assert cb_requests.last().user_id == 9 && cb_requests.last().role == .talker
	{
		mut guard := owner.get().borrow_mut()
		guard.data.leave_when_empty = true
		drop_owned(guard)
	}
	cb_call_fail = true
	call_task := call(&owner, 8, 55)
	cb_expect_error(&call_task, 'call failed')
	drop_owned(call_task)
	cb_drain()
	{
		guard := owner.get().borrow_mut()
		assert guard.data.pending_calls == 0
		assert guard.data.status == .offline
		drop_owned(guard)
	}
	offline := set_location(&owner, [])
	cb_expect_error(&offline, 'room is offline')
	drop_owned(offline)
	drop_owned(project)
	drop_owned(owner)
}

fn cb_factory_scope() {
	join_task := join_channel(10, cb_arc(), cb_arc(), cb_host())
	joined := cb_await(&join_task)
	assert joined.rooms.len == 1
	cb_drain()
	{
		state := view(&joined.rooms[0])
		assert state.channel_id() == ?u64(10)
		assert state.remote_participants().len == 1
		drop_owned(state)
	}
	drop_owned(joined)
	drop_owned(join_task)
	cb_drain()
	cb_join_response = Response{ rooms: [RoomProto{ id: 71, participants: [ParticipantProto{ user_id: 1, role: .talker }] }] }
	initial_project := cb_project(none)
	create_task := create(8, [initial_project.clone()], cb_arc(), cb_arc(), cb_host())
	created := cb_await(&create_task)
	assert created.rooms.len == 1
	{
		state := view(&created.rooms[0])
		assert state.id() == 71
		assert state.channel_id() == none
		assert state.local_participant().role == .talker
		drop_owned(state)
	}
	assert cb_request_count(.create_room) == 1
	mut initial_id := ?u64(none)
	for i := 0; i < cb_requests.len; i++ {
		if cb_requests[i].kind == .call_user { initial_id = cb_requests[i].initial_project_id }
	}
	assert initial_id == ?u64(55)
	drop_owned(created)
	drop_owned(create_task)
	drop_owned(initial_project)
	cb_drain()
	cb_call_fail = true
	failed_create := create(9, [], cb_arc(), cb_arc(), cb_host())
	cb_expect_error(&failed_create, 'room creation failed')
	drop_owned(failed_create)
	cb_call_fail = false
	cb_drain()
	cb_join_response = Response{}
	invalid_task := join(99, cb_arc(), cb_arc(), cb_host())
	cb_expect_error(&invalid_task, 'invalid room')
	drop_owned(invalid_task)
}

fn test_project_requests_location_call_failure_and_join_factories() {
	cb_reset()
	cb_project_scope()
	cb_assert_released()
	cb_reset()
	cb_factory_scope()
	cb_assert_released()
}

fn cb_connection_scope() {
	cb_mute_join = true
	owner := new_room(70, 10, [ConnectionInfo{ server_url: 'ws://fixture', token: 'fixture' }], cb_arc(), cb_arc(), cb_host())
	cb_drain()
	assert is_connected(&owner)
	assert connection_quality(&owner) == .good
	assert input_lag(&owner) == ?u64(71)
	assert cb_count('muted:track-1:true') == 1
	{
		guard := owner.get().borrow_mut()
		assert guard.data.live_kit.len == 1
		assert guard.data.live_kit[0].microphone_tracks[0].kind == .published
		assert guard.data.live_kit[0].muted_by_user
		assert guard.data.diagnostics.len == 1
		drop_owned(guard)
	}
	id_task := room_id(&owner)
	id_result := cb_await(&id_task)
	assert id_result.text == ?string('fixture (sid: sid-1)')
	drop_owned(id_result)
	drop_owned(id_task)
	stats_task := get_stats(&owner)
	stats := cb_await(&stats_task)
	assert stats.resources.len == 1
	weak := owner.downgrade()
	drop_owned(owner)
	if unexpected := weak.upgrade() {
		drop_owned(unexpected)
		assert false
	}
	drop_owned(weak)
	drop_owned(stats)
	drop_owned(stats_task)
	cb_drain()
}

fn test_connection_publication_diagnostics_and_stats_owner_lifetimes() {
	cb_reset()
	cb_connection_scope()
	cb_assert_released()
}

fn cb_reconnect_scope(timeout bool) {
	owner := cb_room()
	shared := cb_project(50)
	joined := cb_project(60)
	{
		mut guard := owner.get().borrow_mut()
		insert_weak(mut guard.data.shared_projects, &shared)
		insert_weak(mut guard.data.joined_projects, &joined)
		drop_owned(guard)
	}
	cb_status = .disconnected
	if !timeout {
		cb_rejoin_failures = 2
		cb_status_changes = [.connected, .connected, .connected, .signed_out]
	}
	cb_run_kind(.maintain)
	cb_drain()
	{
		state := view(&owner)
		assert state.status() == .offline
		drop_owned(state)
	}
	if timeout {
		assert cb_count('log:room reconnection timeout expired') == 1
		assert cb_request_count(.rejoin_room) == 0
	} else {
		assert cb_request_count(.rejoin_room) == 3
		assert cb_count('log:successfully reconnected to room') == 1
		for i := 0; i < cb_requests.len; i++ {
			if cb_requests[i].kind != .rejoin_room { continue }
			assert cb_requests[i].resends_worktree_settings
			assert cb_requests[i].reshared[0].project_id == 50
			assert cb_requests[i].rejoined[0].id == 60
			assert cb_requests[i].rejoined[0].worktrees[0].completed_scan_id == 9
			assert cb_requests[i].rejoined[0].repositories[0].scan_id == 8
		}
	}
	assert cb_request_count(.leave_room) == 1
	drop_owned(shared)
	drop_owned(joined)
	drop_owned(owner)
}

fn test_reconnect_retries_rejoin_metadata_and_deadline() {
	cb_reset()
	cb_reconnect_scope(false)
	cb_assert_released()
	cb_reset()
	cb_reconnect_scope(true)
	cb_assert_released()
}
