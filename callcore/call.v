module callcore

import sync.arc

// Translation of crates/call/src/call_impl/mod.rs. Native entities are represented
// by stable IDs plus snapshots; their services retain actual Arc ownership.
pub struct User implements IClone {
pub:
	id u64
	name string
}
pub struct Project {
pub:
	id u64
	name string
}
pub struct Participant implements IClone {
pub:
	user User
	peer_id u64
	location ?u64
	participant_index int
	video_tracks []string
}
pub struct Room implements IClone {
pub:
	id u64
	channel_id ?u64
	offline bool
	participants []Participant
	sharing_project bool
	sharing_screen bool
	guest bool
	most_active_project ?[2]u64
	diagnostics ?string
}
pub struct IncomingCall implements IClone {
pub:
	room_id u64
	calling_user User
	participants []User
	initial_project ?u64
}
pub enum EventKind { participant_location_changed remote_video_tracks_changed local_screen_share_started local_screen_share_stopped room_left room_joined remote_video_track_unsubscribed other }
pub struct Event implements IClone {
pub:
	kind EventKind
	participant_id u64
	channel_id ?u64
	track_sid string
}
pub struct SharedScreen implements IClone {
pub:
	peer_id u64
	user User
	track_sid string
pub mut:
	closed bool
}
pub fn (mut screen SharedScreen) observe(event &Event, room_released bool, view_closed bool) {
	if room_released || view_closed || (event.kind == .remote_video_track_unsubscribed && event.track_sid == screen.track_sid) { screen.closed = true }
}
pub fn clone_remote_video_track_view(view &SharedScreen) SharedScreen { return view.clone() }

pub struct Services {
pub:
	get_user fn (u64) !User = fn (_ u64) !User { return error('user store adapter unavailable') }
	create_room fn (u64, ?u64) !Room = fn (_ u64, _ ?u64) !Room { return error('room creation adapter unavailable') }
	join_room fn (u64) !Room = fn (_ u64) !Room { return error('room join adapter unavailable') }
	join_channel fn (u64) !Room = fn (_ u64) !Room { return error('channel join adapter unavailable') }
	call_user fn (u64, u64, ?u64) ! = fn (_ u64, _ u64, _ ?u64) ! { return error('call adapter unavailable') }
	cancel_call fn (u64, u64) ! = fn (_ u64, _ u64) ! { return error('cancel-call adapter unavailable') }
	decline_call fn (u64) ! = fn (_ u64) ! { return error('decline-call adapter unavailable') }
	leave_room fn (u64) ! = fn (_ u64) ! { return error('leave-room adapter unavailable') }
	share_project fn (u64, u64) !u64 = fn (_ u64, _ u64) !u64 { return error('share-project adapter unavailable') }
	unshare_project fn (u64, u64) ! = fn (_ u64, _ u64) ! { return error('unshare-project adapter unavailable') }
	join_project fn (u64, u64) !Project = fn (_ u64, _ u64) !Project { return error('join-project adapter unavailable') }
	set_location fn (u64, ?u64) ! = fn (_ u64, _ ?u64) ! { return error('room location adapter unavailable') }
	clear_state fn (u64) = fn (_ u64) {}
	room_update_completed fn (u64) ! = fn (_ u64) ! { return error('room update adapter unavailable') }
	install_handlers fn () = fn () {}
	update_active_view_for_followers fn () = fn () {}
	notify fn () = fn () {}
	emit fn (Event) = fn (_ Event) {}
	telemetry fn (string, u64, ?u64) = fn (_ string, _ u64, _ ?u64) {}
	end_audio fn () = fn () {}
	log_error fn (string) = fn (_ string) {}
}
pub struct Client {
pub:
	services Services
	share_on_join bool
	always_active bool
}

// Dropping the owner or starting another operation cancels the first token.
// The host polls owned JoinTasks; cancelled callbacks are never invoked.
pub struct OneAtATime implements Drop {
mut:
	cancel ?arc.Atomic[bool]
}
pub struct JoinTask implements Drop {
mut:
	finished bool
	cancel arc.Atomic[bool]
	action fn () !Room = fn () !Room { return error('join operation unavailable') }
}
pub struct JoinResult {
pub:
	room ?Room
}
pub fn (mut serial OneAtATime) spawn(action fn () !Room) JoinTask {
	if previous := serial.cancel { previous.store(true) }
	flag := arc.new_atomic(false)
	serial.cancel = flag.clone()
	return JoinTask{cancel: flag, action: action}
}
pub fn (serial &OneAtATime) running() bool {
	if flag := serial.cancel { return !flag.load() }
	return false
}
pub fn (mut serial OneAtATime) drop() { if flag := serial.cancel { flag.store(true) } }
pub fn (mut task JoinTask) run() !JoinResult {
	if task.finished { return error('join task already consumed') }
	task.finished = true
	if task.cancel.load() { return JoinResult{} }
	defer { task.cancel.store(true) }
	room := task.action() or { if task.cancel.load() { return JoinResult{} }; return err }
	if task.cancel.load() { return JoinResult{} }
	return JoinResult{room: room}
}

pub struct ActiveCall {
mut:
	current_room ?Room
	last_call_diagnostics ?string
	pending_room_creation ?arc.Arc[RoomCreation]
	current_location ?arc.Weak[Project]
	join_debouncer OneAtATime
	invites map[u64]bool
	incoming_call ?IncomingCall
	incoming_version u64
	client_handle arc.Arc[Client]
}

pub fn new(client arc.Arc[Client]) ActiveCall {
	client.get().services.install_handlers()
	return ActiveCall{client_handle: client}
}
pub fn init(client arc.Arc[Client]) ActiveCall { return new(client) }
pub fn (call &ActiveCall) entity() &ActiveCall { return call }
pub fn (call &ActiveCall) is_in_room() bool { return call.current_room != none }
pub fn (call &ActiveCall) room_id() ?u64 { if room := call.room() { return room.id }; return none }
pub fn (call &ActiveCall) channel_id() ?u64 { if room := call.room() { return room.channel_id }; return none }
pub fn (call &ActiveCall) room() ?Room { if room := call.current_room { return room.clone() }; return none }
pub fn (call &ActiveCall) client() arc.Arc[Client] { return call.client_handle.clone() }
pub fn (call &ActiveCall) share_on_join() bool { return call.client_handle.get().share_on_join }
pub fn (call &ActiveCall) is_sharing_project() bool { if room := call.room() { return room.sharing_project }; return false }
pub fn (call &ActiveCall) is_sharing_screen() bool { if room := call.room() { return room.sharing_screen }; return false }
pub fn (call &ActiveCall) has_remote_participants() bool { if room := call.room() { return room.participants.len > 0 }; return false }
pub fn (call &ActiveCall) local_participant_is_guest() bool { if room := call.room() { return room.guest }; return false }
pub fn (call &ActiveCall) most_active_project() ?[2]u64 { if room := call.room() { return room.most_active_project }; return none }
pub fn (call &ActiveCall) room_update_completed() ! { if room := call.room() { call.client_handle.get().services.room_update_completed(room.id)! } }
pub fn (call &ActiveCall) remote_participant_for_peer_id(peer_id u64) ?Participant {
	if room := call.room() { for participant in room.participants { if participant.peer_id == peer_id { return participant.clone() } } }
	return none
}
pub fn (call &ActiveCall) peer_id_for_user_in_room(user_id u64) ?u64 {
	if room := call.room() { for participant in room.participants { if participant.user.id == user_id { return participant.peer_id } } }
	return none
}
pub fn (call &ActiveCall) peer_ids_with_video_tracks() []u64 {
	mut ids := []u64{}
	if room := call.room() { for participant in room.participants { if participant.video_tracks.len > 0 { ids << participant.peer_id } } }
	return ids
}
pub fn (call &ActiveCall) create_shared_screen(peer_id u64, pane []SharedScreen) ?SharedScreen {
	participant := call.remote_participant_for_peer_id(peer_id) or { return none }
	if participant.video_tracks.len == 0 { return none }
	for item in pane { if item.peer_id == peer_id { return item.clone() } }
	return SharedScreen{peer_id: peer_id, user: participant.user.clone(), track_sid: participant.video_tracks[0].clone()}
}
pub fn subscribe(event &Event, handler fn (&Event)) {
	if event.kind in [.participant_location_changed, .remote_video_tracks_changed, .local_screen_share_started, .local_screen_share_stopped, .room_left] { handler(event) }
}

pub struct Registry['a] {
pub:
	active ?&'a ActiveCall
}
pub fn try_global['a](registry &Registry['a]) ?&'a ActiveCall { return registry.active }
pub fn global['a](registry &Registry['a]) &'a ActiveCall { return try_global(registry) or { panic('ActiveCall not initialized') } }

pub fn (mut call ActiveCall) handle_incoming_call(room_id u64, caller_id u64, participant_ids []u64, initial_project ?u64) ! {
	mut users := []User{}
	for id in participant_ids { users << call.client_handle.get().services.get_user(id)! }
	caller := call.client_handle.get().services.get_user(caller_id)!
	call.incoming_call = IncomingCall{room_id: room_id, calling_user: caller, participants: users, initial_project: initial_project}
	call.incoming_version++
}
pub fn (mut call ActiveCall) handle_call_canceled(room_id u64) {
	if incoming := call.incoming() { if incoming.room_id == room_id { call.incoming_call = none; call.incoming_version++ } }
}
pub fn (call &ActiveCall) incoming() ?IncomingCall { if incoming := call.incoming_call { return incoming.clone() }; return none }
pub fn (call &ActiveCall) incoming_revision() u64 { return call.incoming_version }
pub fn (call &ActiveCall) pending_invites() &map[u64]bool { return &call.invites }

// A shared, single-assignment room-creation result. Each waiter owns an Arc
// clone and receives an independent room snapshot of the same native entity ID.
pub struct RoomCreation implements Drop {
	result chan CreationResult
	completed arc.Atomic[bool]
}
struct CreationResult {
	room ?Room
	failure string
}
fn new_room_creation() arc.Arc[RoomCreation] {
	return arc.new(RoomCreation{result: chan CreationResult{cap: 1}, completed: arc.new_atomic(false)})
}
fn (creation &RoomCreation) complete(room ?Room, failure string) {
	if !creation.completed.compare_and_swap(false, true) { panic('room creation completed twice') }
	creation.result <- CreationResult{room: room, failure: failure}
}
fn (result &CreationResult) snapshot() !Room {
	if result.failure.len > 0 { return error(result.failure) }
	if room := result.room { return room.clone() }
	return error('room creation completed without a room')
}
fn (creation &RoomCreation) wait() !Room {
	mut result := <-creation.result
	failure := result.failure.clone()
	room := result.room or { Room{} }
	creation.result <- CreationResult{room: room.clone(), failure: failure.clone()}
	if failure.len > 0 { return error(failure) }
	return room
}

pub enum InviteKind { existing_room creation_owner creation_waiter debounced }
pub struct InviteTask {
	kind InviteKind
	called_user_id u64
	initial_project ?u64
	client arc.Arc[Client]
	room ?Room
	creation ?arc.Arc[RoomCreation]
}
pub struct InviteResolution {
	kind InviteKind
	called_user_id u64
	room ?Room
	creation ?arc.Arc[RoomCreation]
}
fn (call &ActiveCall) room_creation() ?arc.Arc[RoomCreation] {
	if creation := call.pending_room_creation { return creation.clone() }
	return none
}
fn (mut call ActiveCall) clear_room_creation() { call.pending_room_creation = none }

// Separate submission, asynchronous resolution and UI completion mirrors the
// source releasing its mutable entity borrow while awaiting the shared task.
pub fn (mut call ActiveCall) begin_invite(called_user_id u64, initial_project ?u64) !InviteTask {
	if called_user_id in call.invites { return error('user was already invited') }
	call.invites[called_user_id] = true
	call.client_handle.get().services.notify()
	if call.join_debouncer.running() {
		return InviteTask{kind: .debounced, called_user_id: called_user_id, client: call.client()}
	}
	if room := call.room() {
		return InviteTask{kind: .existing_room, room: room, called_user_id: called_user_id, initial_project: initial_project, client: call.client()}
	}
	if creation := call.room_creation() {
		return InviteTask{kind: .creation_waiter, creation: creation, called_user_id: called_user_id, initial_project: initial_project, client: call.client()}
	}
	creation := new_room_creation()
	call.pending_room_creation = creation.clone()
	return InviteTask{kind: .creation_owner, creation: creation, called_user_id: called_user_id, initial_project: initial_project, client: call.client()}
}
pub fn (task InviteTask) resolve() !InviteResolution {
	if task.kind == .debounced { return InviteResolution{kind: .debounced, called_user_id: task.called_user_id} }
	if task.kind == .creation_owner {
		creation := task.creation or { panic('missing shared creation') }
		room := task.client.get().services.create_room(task.called_user_id, task.initial_project) or {
			creation.get().complete(none, err.msg())
			return err
		}
		return InviteResolution{kind: .creation_owner, called_user_id: task.called_user_id, room: room, creation: creation}
	}
	room := if existing := task.room { existing.clone() } else {
		creation := task.creation or { panic('missing pending room') }
		creation.get().wait()!
	}
	mut project_id := ?u64(none)
	if project := task.initial_project { project_id = task.client.get().services.share_project(room.id, project)! }
	task.client.get().services.call_user(room.id, task.called_user_id, project_id)!
	return InviteResolution{kind: task.kind, called_user_id: task.called_user_id}
}
pub fn (mut call ActiveCall) finish_invite(result InviteResolution) ! {
	if result.kind == .debounced { return }
	defer { call.invites.delete(result.called_user_id); call.client_handle.get().services.notify() }
	if result.kind == .creation_owner {
		creation := result.creation or { panic('missing shared creation') }
		room := result.room or { panic('missing created room') }
		call.set_room(room.clone()) or {
			creation.get().complete(none, err.msg())
			call.clear_room_creation()
			call.client_handle.get().services.log_error('invite failed: ${err}')
			return err
		}
		call.clear_room_creation()
		creation.get().complete(room, '')
	}
	call.report_call_event('Participant Invited')
}
pub fn (mut call ActiveCall) finish_invite_failure(called_user_id u64, creation_owner bool, failure string) {
	if creation_owner { call.clear_room_creation() }
	call.invites.delete(called_user_id)
	call.client_handle.get().services.log_error('invite failed: ${failure}')
	call.client_handle.get().services.notify()
}
pub fn (mut call ActiveCall) invite(called_user_id u64, initial_project ?u64) ! {
	task := call.begin_invite(called_user_id, initial_project)!
	owner := task.kind == .creation_owner
	result := task.resolve() or {
		call.finish_invite_failure(called_user_id, owner, err.msg())
		return err
	}
	call.finish_invite(result)!
}
pub fn (call &ActiveCall) cancel_invite(called_user_id u64) ! {
	room := call.room() or { return error('no active call') }
	call.client_handle.get().services.cancel_call(room.id, called_user_id)!
}
pub fn (mut call ActiveCall) accept_incoming() ! {
	if call.current_room != none { return error('cannot join while on another call') }
	incoming := call.incoming() or { return error('no incoming call') }
	call.incoming_call = none
	call.incoming_version++
	if call.pending_room_creation != none { return }
	client := call.client_handle.clone()
	id := incoming.room_id
	mut task := call.join_debouncer.spawn(fn [client, id] () !Room { return client.get().services.join_room(id)! })
	result := task.run()!
	call.set_room(result.room)!
	call.report_call_event('Incoming Call Accepted')
}
pub fn (mut call ActiveCall) decline_incoming() ! {
	incoming := call.incoming() or { return error('no incoming call') }
	call.incoming_call = none
	call.incoming_version++
	call.client_handle.get().services.telemetry('Incoming Call Declined', incoming.room_id, none)
	call.client_handle.get().services.decline_call(incoming.room_id)!
}
pub fn (mut call ActiveCall) begin_join_channel(channel_id u64) JoinTask {
	client := call.client_handle.clone()
	return call.join_debouncer.spawn(fn [client, channel_id] () !Room { return client.get().services.join_channel(channel_id)! })
}
pub fn (mut call ActiveCall) finish_join(mut task JoinTask, operation string) !bool {
	result := task.run()!
	joined := result.room != none
	call.set_room(result.room)!
	call.report_call_event(operation)
	return joined
}
pub fn (mut call ActiveCall) join_channel(channel_id u64) !bool {
	if room := call.room() {
		if room.channel_id == ?u64(channel_id) { return true }
		call.client_handle.get().services.clear_state(room.id)
	}
	if call.pending_room_creation != none { return false }
	mut task := call.begin_join_channel(channel_id)
	return call.finish_join(mut task, 'Channel Joined')!
}
pub fn (mut call ActiveCall) hang_up() ! {
	call.client_handle.get().services.notify()
	call.report_call_event('Call Ended')
	call.client_handle.get().services.end_audio()
	channel := call.channel_id()
	call.retain_room_diagnostics()
	if room := call.room() {
		id := room.id
		call.clear_current_room()
		call.client_handle.get().services.emit(Event{kind: .room_left, channel_id: channel})
		call.client_handle.get().services.leave_room(id)!
	}
}
pub fn (call &ActiveCall) share_project(project_id u64) !u64 {
	room := call.room() or { return error('no active call') }
	call.report_call_event('Project Shared')
	return call.client_handle.get().services.share_project(room.id, project_id)!
}
pub fn (call &ActiveCall) unshare_project(project_id u64) ! {
	room := call.room() or { return error('no active call') }
	call.report_call_event('Project Unshared')
	call.client_handle.get().services.unshare_project(room.id, project_id)!
}
pub fn (call &ActiveCall) join_project(project_id u64) !Project {
	room := call.room() or { return error('not in a call') }
	return call.client_handle.get().services.join_project(room.id, project_id)!
}
pub fn (call &ActiveCall) location() ?arc.Weak[Project] {
	if location := call.current_location { return location.clone() }
	return none
}
pub fn (mut call ActiveCall) set_location(project ?&arc.Arc[Project]) ! {
	if project != none || !call.client_handle.get().always_active {
		mut id := ?u64(none)
		if owner := project { call.current_location = owner.downgrade(); id = owner.get().id }
		else { call.current_location = none }
		if room := call.room() { call.client_handle.get().services.set_location(room.id, id)! }
	}
}
pub fn (mut call ActiveCall) set_room(room ?Room) ! {
	if next := room {
		if call.room_id() == ?u64(next.id) { return }
		call.client_handle.get().services.notify()
		call.retain_room_diagnostics()
		if next.offline { call.clear_current_room(); return }
		id := next.id
		channel := next.channel_id
		call.current_room = next.clone()
		mut location_id := ?u64(none)
		if location := call.location() { if owner := location.upgrade() { location_id = owner.get().id } }
		call.client_handle.get().services.emit(Event{kind: .room_joined, channel_id: channel})
		call.client_handle.get().services.set_location(id, location_id)!
	} else {
		if call.current_room == none { return }
		call.client_handle.get().services.notify()
		call.retain_room_diagnostics()
		call.clear_current_room()
	}
}
pub fn (call &ActiveCall) call_diagnostics() ?string {
	if room := call.room() { if diagnostics := room.diagnostics { return diagnostics.clone() } }
	if diagnostics := call.last_call_diagnostics { return diagnostics.clone() }
	return none
}
pub fn (mut call ActiveCall) retain_room_diagnostics() {
	if room := call.room() { if diagnostics := room.diagnostics { call.last_call_diagnostics = diagnostics.clone() } }
}
pub fn (call &ActiveCall) report_call_event(operation string) {
	if room := call.room() { call.client_handle.get().services.telemetry(operation, room.id, room.channel_id) }
}
pub fn (mut call ActiveCall) window_activation(active bool, any_active_window bool, project ?&arc.Arc[Project]) ! {
	call.client_handle.get().services.update_active_view_for_followers()
	if active { call.set_location(project)! }
	else if !any_active_window { call.set_location(none)! }
}
pub fn (mut call ActiveCall) active_workspace_changed(active bool, project ?&arc.Arc[Project]) ! {
	if active { call.set_location(project)! }
}
pub fn (mut call ActiveCall) room_observed(offline bool, event ?Event) ! {
	if offline { call.set_room(none)! }
	if value := event { call.client_handle.get().services.emit(value.clone()) }
	call.client_handle.get().services.notify()
}

fn (mut call ActiveCall) clear_current_room() { call.current_room = none }

fn (mut task JoinTask) drop() { task.cancel.store(true) }

fn (mut creation RoomCreation) drop() {
	// The last strong owner releases the cached room before closing the queue.
	if creation.completed.load() {
		cached := <-creation.result
		drop_owned(cached)
	}
	creation.result.close()
}
