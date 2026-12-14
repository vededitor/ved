// SPDX-License-Identifier: GPL-3.0-or-later
module workspace

pub enum CollaboratorKind {
	peer
	agent
}

pub struct CollaboratorId {
pub mut:
	kind    CollaboratorKind
	peer_id u64
}

pub fn CollaboratorId.from_peer(peer u64) CollaboratorId { return CollaboratorId{ peer_id: peer } }

pub fn CollaboratorId.from_peer_ref(peer &u64) CollaboratorId {
	return CollaboratorId{ peer_id: *peer }
}

pub fn (id CollaboratorId) key() string {
	return if id.kind == .agent { 'agent' } else { 'peer:${id.peer_id}' }
}

pub fn collaborator_from_key(key string) CollaboratorId {
	return if key == 'agent' {
		CollaboratorId{ kind: .agent }
	} else {
		CollaboratorId{ peer_id: key.all_after(':').u64() }
	}
}

pub struct ViewId {
pub mut:
	creator CollaboratorId
	id      u64
}

pub struct ProtoViewId {
pub mut:
	creator ?u64
	id      u64
}

pub fn ViewId.from_proto(message ProtoViewId) !ViewId {
	creator := message.creator or { return error('creator is missing') }
	return ViewId{ creator: CollaboratorId.from_peer(creator), id: message.id }
}

pub fn (id ViewId) to_proto() ?ProtoViewId {
	if id.creator.kind != .peer { return none }
	return ProtoViewId{ creator: id.creator.peer_id, id: id.id }
}

pub fn (id ViewId) key() string { return '${id.creator.key()}:${id.id}' }

pub enum AutoWatchKind {
	off
	active
	paused
}

pub struct AutoWatch {
pub mut:
	kind         AutoWatchKind
	watched_peer ?u64
}

pub fn (state AutoWatch) enabled() bool { return state.kind in [.active, .paused] }

pub struct FollowerView implements IClone {
pub mut:
	view     Item
	view_id  u64
	location ?u64
}

pub struct FollowerState implements IClone {
pub mut:
	center_pane_id          u64
	dock_pane_id            ?u64
	active_view_id          ?ViewId
	items_by_leader_view_id map[string]FollowerView
}

pub fn (state &FollowerState) pane() u64 { return state.dock_pane_id or { state.center_pane_id } }

pub struct AgentLocation implements IClone {
pub mut:
	available    bool
	pane_id      u64
	item_id      u64
	buffer_id    u64
	buffer_alive bool = true
	buffer_item  ?Item
	position     string
	view_id      ?ViewId
}

pub enum ParticipantLocationKind {
	shared_project
	unshared_project
	external
}

// Workspace-local view of a remote participant's location.
pub struct ParticipantLocation {
pub mut:
	kind       ParticipantLocationKind
	project_id u64
}

pub struct ProtoParticipantLocation {
pub mut:
	variant    ?ParticipantLocationKind
	project_id u64
}

pub fn ParticipantLocation.from_proto(location ?ProtoParticipantLocation) !ParticipantLocation {
	value := location or { return error('participant location was not provided') }
	kind := value.variant or { return error('participant location was not provided') }
	return ParticipantLocation{ kind: kind, project_id: if kind == .shared_project {
		value.project_id
	} else {
		u64(0)
	} }
}

// Workspace-local subset of the external call module's participant state.
pub struct RemoteCollaborator implements IClone {
pub mut:
	user_id           u64
	user_name         string
	peer_id           u64
	location          ParticipantLocation
	participant_index int
}

pub struct RemoteProjectRef {
pub mut:
	project_id u64
	user_id    u64
}

pub struct ActiveCall implements IClone {
pub mut:
	id                  u64
	room_id             ?u64
	channel_id          ?u64
	in_room             bool
	remote_participants []RemoteCollaborator
	sharing_project     bool
	sharing_screen      bool
	local_guest         bool
	share_on_join       bool
	video_peer_ids      []u64
	most_active_project ?RemoteProjectRef
	user_peer_ids       map[u64]u64
	client_id           u64
	shared_screen_items map[u64]Item
}

// AnyActiveCall's bodyless Rust trait is an external contract. Snapshot getters
// read only host-provided state; asynchronous operations produce host requests.
pub fn (call &ActiveCall) entity() u64 { return call.id }

pub fn (call &ActiveCall) is_in_room() bool { return call.in_room }

pub fn (call &ActiveCall) get_room_id() ?u64 { return call.room_id }

pub fn (call &ActiveCall) get_channel_id() ?u64 { return call.channel_id }

pub fn (call &ActiveCall) hang_up(mut cx WorkspaceContext) u64 {
	id := cx.allocate_id()
	cx.emit('call.hang_up', call.id, {
		'task_id': id.str()
	})
	return id
}

pub fn (call &ActiveCall) unshare_project(project_id u64, mut cx WorkspaceContext) {
	cx.emit('call.unshare_project', call.id, {
		'project_id': project_id.str()
	})
}

pub fn (call &ActiveCall) remote_participant_for_peer_id(peer u64) ?RemoteCollaborator {
	for participant in call.remote_participants {
		if participant.peer_id == peer { return participant.clone() }
	}
	return none
}

pub fn (call &ActiveCall) is_sharing_project() bool { return call.sharing_project }

pub fn (call &ActiveCall) is_sharing_screen() bool { return call.sharing_screen }

pub fn (call &ActiveCall) has_remote_participants() bool { return call.remote_participants.len > 0 }

pub fn (call &ActiveCall) local_participant_is_guest() bool { return call.local_guest }

pub fn (call &ActiveCall) client() u64 { return call.client_id }

pub fn (call &ActiveCall) get_share_on_join() bool { return call.share_on_join }

pub fn (call &ActiveCall) join_channel(channel_id u64, mut cx WorkspaceContext) u64 {
	id := cx.allocate_id()
	cx.emit('call.join_channel', call.id, {
		'task_id':    id.str()
		'channel_id': channel_id.str()
	})
	return id
}

pub fn (call &ActiveCall) room_update_completed(mut cx WorkspaceContext) u64 {
	id := cx.allocate_id()
	cx.emit('call.wait_room_update', call.id, {
		'task_id': id.str()
	})
	return id
}

pub fn (call &ActiveCall) get_most_active_project() ?RemoteProjectRef {
	return call.most_active_project
}

pub fn (call &ActiveCall) share_project(project_id u64, mut cx WorkspaceContext) u64 {
	id := cx.allocate_id()
	cx.emit('call.share_project', call.id, {
		'task_id':    id.str()
		'project_id': project_id.str()
	})
	return id
}

pub fn (call &ActiveCall) join_project(project_id u64, mut cx WorkspaceContext) u64 {
	id := cx.allocate_id()
	cx.emit('call.join_project', call.id, {
		'task_id':    id.str()
		'project_id': project_id.str()
	})
	return id
}

pub fn (call &ActiveCall) peer_id_for_user_in_room(user_id u64) ?u64 {
	return call.user_peer_ids[user_id] or { none }
}

pub fn (call &ActiveCall) subscribe(workspace_id u64, mut cx WorkspaceContext) u64 {
	id := cx.allocate_id()
	cx.emit('call.subscribe', call.id, {
		'subscription_id': id.str()
		'workspace_id':    workspace_id.str()
	})
	return id
}

pub fn (call &ActiveCall) create_shared_screen(peer u64, pane_id u64, mut window Window, mut cx WorkspaceContext) ?Item {
	if item := call.shared_screen_items[peer] { return item.clone() }
	if peer in call.video_peer_ids {
		cx.emit('call.create_shared_screen', call.id, {
			'peer_id':   peer.str()
			'pane_id':   pane_id.str()
			'window_id': window.id.str()
		})
	}
	return none
}

pub fn (call &ActiveCall) peer_ids_with_video_tracks() []u64 { return call.video_peer_ids.clone() }

pub struct GlobalAnyActiveCall {}

pub fn GlobalAnyActiveCall.try_global(cx &WorkspaceContext) ?ActiveCall {
	if call := cx.active_call { return call.clone() }
	return none
}

pub fn GlobalAnyActiveCall.global(cx &WorkspaceContext) !ActiveCall {
	return GlobalAnyActiveCall.try_global(cx) or { return error('active call is unavailable') }
}

pub enum ActiveCallEventKind {
	participant_location_changed
	remote_video_tracks_changed
	local_screen_share_started
	local_screen_share_stopped
	room_left
}

pub struct ActiveCallEvent {
pub mut:
	kind           ActiveCallEventKind
	participant_id u64
}

pub struct LeaderView implements IClone {
pub mut:
	id        ?ProtoViewId
	leader_id ?u64
	variant   ?string
	panel_id  ?u64
}

pub struct FollowResponse implements IClone {
pub mut:
	views       []LeaderView
	active_view ?LeaderView
}

pub enum LeaderUpdateKind {
	invalid
	create_view
	update_active_view
	update_view
}

pub struct LeaderUpdate implements IClone {
pub mut:
	leader_id  u64
	kind       LeaderUpdateKind
	view       ?LeaderView
	view_id    ?ProtoViewId
	variant    ?string
	project_id ?u64
}

pub struct PendingFollowView implements IClone {
pub mut:
	leader_id u64
	view      LeaderView
	pane_id   u64
}

// An external item's asynchronous update must finish before the next queued
// leader update runs. The host completes this request through complete_follow_update.
pub struct PendingFollowUpdate implements IClone {
pub mut:
	leader_id u64
	view_id   ViewId
	variant   string
}
