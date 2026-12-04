// SPDX-License-Identifier: GPL-3.0-or-later
module callroom

import sync.arc

pub enum JobKind {
	create
	join
	rpc_request
	rpc_future
	ignore_child
	maintain
	rejoin
	room_id
	stats
	update
	connect
	events
	watch_completed
	call_user
	join_project
	share_project
	microphone
	screen
	wayland
	unpublish
	wayland_watch
}

struct JobData implements Owned {
	kind              JobKind
	id                u64
	publish_id        u64
	publications      []arc.Arc[callroom.Publication]
	resources         []arc.Arc[callroom.Resource]
	native            []Resource
	requests          []Request
	connections       []ConnectionInfo
	projects          []ProjectOwner
	local_parts       []ParticipantProto
	remote_parts      []ParticipantProto
	followers         []Follower
	signals           []arc.Arc[callroom.Watch]
	children          []Task
	ids               []string
	user_name         string
	is_staff          bool
	continue_on_error bool
	native_kind       NativeKind
}

pub struct Job implements Owned, Drop {
	target  arc.Weak[callroom.RoomCell]
	control arc.Arc[callroom.Control]
	data    arc.Arc[callroom.JobData]
	host    Host
mut:
	released bool
}

@[markused]
fn (mut job Job) drop() {
	if job.released { return }
	job.released = true
	job.target.drop()
	job.control.drop()
	job.data.drop()
}

fn schedule(owner &arc.Arc[callroom.RoomCell], data JobData) Task {
	return schedule_weak(owner.downgrade(), data, &owner.get().host)
}

fn schedule_free(data JobData, host &Host) Task {
	return schedule_weak(arc.Weak[callroom.RoomCell]{}, data, host)
}

fn schedule_weak(target arc.Weak[callroom.RoomCell], data JobData, host &Host) Task {
	control := new_control()
	job := Job{ target: target, control: control.clone(), data: arc.new(data), host: *host }
	native := host.enqueue(job) or { return failed_task(err.msg()) }
	return Task{ lease: arc.new(TaskLease{ control: control, native: native }) }
}

fn detach_log(task Task, host &Host) {
	wrapper := schedule_free(JobData{ kind: .ignore_child, children: [task] }, host)
	host.detach(wrapper)
}

pub fn run_job(job Job) {
	defer { drop_owned(job) }
	result := job.execute() or {
		job.control.get().finish(failed_result(err.msg()))
		return
	}
	job.control.get().finish(result)
}

fn (job &Job) checkpoint() ! { job.control.get().checkpoint()! }

fn (job &Job) target_owner() !arc.Arc[callroom.RoomCell] {
	job.checkpoint()!
	return job.target.upgrade() or { return error('room was dropped') }
}

fn (job &Job) native(future &Resource) !NativePoll {
	for {
		job.checkpoint()!
		poll := job.host.poll(future)!
		job.checkpoint() or {
			drop_owned(poll)
			return err
		}
		if poll.ready { return poll }
		drop_owned(poll)
		job.host.wait_io()!
	}
	return error('unreachable room native wait')
}

fn (job &Job) begin(request NativeRequest) !NativePoll {
	future := job.host.begin(request)!
	defer { drop_owned(future) }
	return job.native(&future)!
}

fn (job &Job) child(task &Task) !TaskResult {
	for {
		job.checkpoint()!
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
	return error('unreachable room child wait')
}

fn (job &Job) execute() !TaskResult {
	job.checkpoint()!
	match job.data.get().kind {
		.create { return job.create_room()! }
		.join {
			poll := arc.new(job.begin(NativeRequest{ kind: .rpc, resources: [job.data.get().resources[0].clone()], request: job.data.get().requests[0].clone() })!)
			defer { drop_owned(poll) }
			room := from_join_response(&poll.get().response, job.data.get().resources[0].clone(), job.data.get().resources[1].clone(), job.host)!
			return TaskResult{ done: true, rooms: [room] }
		}
		.rpc_request {
			poll := job.begin(NativeRequest{ kind: .rpc, resources: [job.data.get().resources[0].clone()], request: job.data.get().requests[0].clone() })!
			drop_owned(poll)
			return TaskResult{ done: true }
		}
		.rpc_future {
			poll := job.native(&job.data.get().native[0])!
			drop_owned(poll)
			return TaskResult{ done: true }
		}
		.ignore_child {
			if result := job.child(&job.data.get().children[0]) {
				drop_owned(result)
			} else {
				job.host.log_message(err.msg())
			}
			return TaskResult{ done: true }
		}
		.maintain {
			job.maintain_connection() or { job.host.log_message(err.msg()) }
			return TaskResult{ done: true }
		}
		.rejoin {
			job.complete_rejoin()!
			return TaskResult{ done: true }
		}
		.room_id {
			poll := arc.new(job.begin(NativeRequest{ kind: .room_sid, resources: [job.data.get().resources[0].clone()] })!)
			defer { drop_owned(poll) }
			name := job.host.live_name(&job.data.get().resources[0])
			return TaskResult{ done: true, text: '${name} (sid: ${poll.get().text})' }
		}
		.stats {
			poll := job.native(&job.data.get().native[0]) or { return TaskResult{ done: true } }
			result := TaskResult{ done: true, resources: clone_resources(&poll.resources) }
			drop_owned(poll)
			return result
		}
		.watch_completed {
			for {
				job.checkpoint()!
				guard := job.data.get().signals[0].get().borrow_mut()
				done := guard.data.completed || guard.data.closed
				drop_owned(guard)
				if done { return TaskResult{ done: true } }
				job.host.wait_io()!
			}
			return TaskResult{ done: true }
		}
		.connect {
			job.complete_connection()!
			return TaskResult{ done: true }
		}
		.events {
			job.handle_live_events()!
			return TaskResult{ done: true }
		}
		.update {
			job.complete_room_update()!
			return TaskResult{ done: true }
		}
		.call_user {
			job.complete_call()!
			return TaskResult{ done: true }
		}
		.join_project { return job.complete_join_project()! }
		.share_project { return job.complete_share_project()! }
		.microphone, .screen, .wayland {
			job.publish_media()!
			return TaskResult{ done: true }
		}
		.unpublish {
			job.unpublish()!
			return TaskResult{ done: true }
		}
		.wayland_watch {
			job.watch_wayland()!
			return TaskResult{ done: true }
		}
	}
}

fn clone_resources(resources &[]arc.Arc[callroom.Resource]) []arc.Arc[callroom.Resource] {
	mut result := []arc.Arc[callroom.Resource]{}
	for i := 0; i < resources.len; i++ { result << resources[i].clone() }
	return result
}

fn clone_users(users &[]arc.Arc[callroom.User]) []arc.Arc[callroom.User] {
	mut result := []arc.Arc[callroom.User]{}
	for i := 0; i < users.len; i++ { result << users[i].clone() }
	return result
}

pub fn create(called_user_id u64, initial_projects []arc.Arc[callroom.Resource], client arc.Arc[callroom.Resource], users arc.Arc[callroom.Resource], host Host) Task {
	mut resources := []arc.Arc[callroom.Resource]{}
	resources << client
	resources << users
	for i := 0; i < initial_projects.len; i++ { resources << initial_projects[i].clone() }
	drop_owned(initial_projects)
	return schedule_free(JobData{ kind: .create, id: called_user_id, resources: resources }, &host)
}

pub fn join_channel(channel_id u64, client arc.Arc[callroom.Resource], users arc.Arc[callroom.Resource], host Host) Task {
	return schedule_free(JobData{ kind: .join, resources: [client, users], requests: [Request{ kind: .join_channel, channel_id: channel_id }] }, &host)
}

pub fn join(room_id u64, client arc.Arc[callroom.Resource], users arc.Arc[callroom.Resource], host Host) Task {
	return schedule_free(JobData{ kind: .join, resources: [client, users], requests: [Request{ kind: .join_room, room_id: room_id }] }, &host)
}

fn from_join_response(response &Response, client arc.Arc[callroom.Resource], users arc.Arc[callroom.Resource], host Host) !arc.Arc[callroom.RoomCell] {
	if response.rooms.len == 0 { return error('invalid room') }
	room := new_room(response.rooms[0].id, response.channel_id, response.connections.clone(), client, users, host)
	{
		mut guard := room.get().borrow_mut()
		guard.data.leave_when_empty = guard.data.channel_id == none
		drop_owned(guard)
	}
	apply_room_update(&room, response.rooms[0].clone())!
	return room
}

fn (job &Job) create_room() !TaskResult {
	poll := arc.new(job.begin(NativeRequest{ kind: .rpc, resources: [job.data.get().resources[0].clone()], request: Request{ kind: .create_room } })!)
	defer { drop_owned(poll) }
	if poll.get().response.rooms.len == 0 { return error('invalid room') }
	proto := &poll.get().response.rooms[0]
	room := new_room(proto.id, none, poll.get().response.connections.clone(), job.data.get().resources[0].clone(), job.data.get().resources[1].clone(), job.host)
	defer { drop_owned(room) }
	if proto.participants.len > 0 {
		mut guard := room.get().borrow_mut()
		guard.data.local.role = proto.participants[0].role
		drop_owned(guard)
	}
	mut initial_id := ?u64(none)
	if job.data.get().resources.len > 2 {
		task := share_project(&room, job.data.get().resources[2].clone())
		result := job.child(&task) or {
			drop_owned(task)
			return err
		}
		initial_id = result.id
		drop_owned(result)
		drop_owned(task)
	}
	{
		mut guard := room.get().borrow_mut()
		guard.data.leave_when_empty = true
		drop_owned(guard)
	}
	task := call(&room, job.data.get().id, initial_id)
	defer { drop_owned(task) }
	result := job.child(&task) or { return error('room creation failed: ${err.msg()}') }
	drop_owned(result)
	return TaskResult{ done: true, rooms: [room.clone()] }
}

fn (job &Job) complete_connection() ! {
	mut poll := job.begin(NativeRequest{ kind: .connect, connection: job.data.get().connections[0].clone() })!
	if poll.resources.len == 0 || poll.events.len == 0 {
		drop_owned(poll)
		return error('LiveKit connect returned no room or event stream')
	}
	room := poll.resources[0].clone()
	events := take_event_stream(mut poll)
	drop_owned(poll)
	owner := job.target_owner()!
	defer { drop_owned(owner) }
	updates := schedule(&owner, JobData{ kind: .events, native: [events] })
	muted := mute_on_join(&job.host)
	diagnostic := job.host.diagnostics(owner.downgrade())
	mut old := []LiveKitRoom{}
	mut old_diagnostics := []arc.Arc[callroom.Resource]{}
	mut guard := owner.get().borrow_mut()
	for guard.data.live_kit.len > 0 { old << guard.data.live_kit.pop() }
	for guard.data.diagnostics.len > 0 { old_diagnostics << guard.data.diagnostics.pop() }
	guard.data.live_kit << LiveKitRoom{ room: room, muted_by_user: muted, updates: [updates] }
	guard.data.diagnostics << diagnostic
	drop_owned(guard)
	drop_owned(old)
	drop_owned(old_diagnostics)
	// Always open the microphone track on join, even when
	// `muted_by_user` is set. Note that the microphone will still
	// be muted, as it is still gated in `share_microphone` by
	// `muted_by_user`. For users that have `mute_on_join` enabled,
	// this moves the Bluetooth profile switch (A2DP -> HFP) (which
	// can cause 1-2 seconds of audio silence on some Bluetooth
	// headphones) from first unmute to channel join, where
	// instability is expected.
	if can_use_microphone(&owner) {
		task := share_microphone(&owner)
		result := job.child(&task) or {
			drop_owned(task)
			return err
		}
		drop_owned(result)
		drop_owned(task)
	}
}

fn take_event_stream(mut poll NativePoll) Resource { return poll.events.pop() }

fn spawn_room_connection(owner &arc.Arc[callroom.RoomCell], connections []ConnectionInfo) {
	if connections.len > 0 {
		task := schedule(owner, JobData{ kind: .connect, connections: connections })
		detach_log(task, &owner.get().host)
	}
}

fn (job &Job) handle_live_events() ! {
	for {
		job.checkpoint()!
		mut poll := job.host.event_next(&job.data.get().native[0])!
		if poll.closed {
			drop_owned(poll)
			return
		}
		if !poll.ready {
			drop_owned(poll)
			job.host.wait_io()!
			continue
		}
		poll.events.reverse_in_place()
		for poll.events.len > 0 {
			event := take_live_event(mut poll)
			disconnected := event.kind == .disconnected
			owner := job.target.upgrade() or {
				drop_owned(event)
				drop_owned(poll)
				return
			}
			if disconnected { job.control.get().finishing() }
			livekit_room_updated(&owner, event) or { job.host.log_message(err.msg()) }
			drop_owned(owner)
			if disconnected {
				drop_owned(poll)
				return
			}
		}
		drop_owned(poll)
	}
}

fn take_live_event(mut poll EventPoll) LiveEvent { return poll.events.pop() }
