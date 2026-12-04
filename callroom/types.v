// SPDX-License-Identifier: GPL-3.0-or-later
module callroom

import sync.arc

pub const reconnect_timeout_ms = u64(30_000)

pub struct Resource implements Owned, Drop {
pub:
	id      u64
	release fn (u64) = no_release
mut:
	released bool
}

@[markused]
fn (mut resource Resource) drop() {
	if !resource.released {
		resource.released = true
		resource.release(resource.id)
	}
}

pub struct User implements Owned {
pub:
	legacy_id u64
	name      ?string
	native    Resource
}

pub enum Role {
	admin
	member
	talker
	guest
	banned
}

pub enum RoomStatus {
	online
	rejoining
	offline
}

pub fn (status RoomStatus) is_offline() bool { return status == .offline }

pub fn (status RoomStatus) is_online() bool { return status == .online }

pub enum LocationKind {
	external
	unshared_project
	shared_project
}

pub struct Location implements Copy {
pub:
	kind       LocationKind
	project_id u64
}

pub struct RemoteProject implements IClone {
pub:
	id                  u64
	worktree_root_names []string
	wire                []u8
}

pub struct ParticipantProto implements IClone {
pub:
	user_id           u64
	peer_id           ?u64
	participant_index u32
	role              Role
	projects          []RemoteProject
	location          ?Location
}

pub struct Follower implements Copy {
pub:
	project_id  u64
	leader_id   ?u64
	follower_id ?u64
}

pub struct RoomProto implements IClone {
pub:
	id               u64
	participants     []ParticipantProto
	pending_user_ids []u64
	followers        []Follower
}

pub struct ConnectionInfo implements IClone {
pub:
	server_url string
	token      string
}

pub struct WorktreeMetadata implements IClone {
pub:
	id   u64
	wire []u8
}

pub struct WorktreeState implements Copy {
pub:
	id                u64
	completed_scan_id u64
}

pub struct RepositoryState implements Copy {
pub:
	id      u64
	scan_id u64
}

pub struct ProjectSnapshot implements IClone {
pub:
	remote_id         ?u64
	worktrees         []WorktreeState
	repositories      []RepositoryState
	metadata          []WorktreeMetadata
	via_remote_server bool
	windows_paths     bool
	disconnected      bool
}

pub struct ProjectUpdate implements IClone {
pub:
	project_id u64
	worktrees  []WorktreeMetadata
}

pub struct RejoinProject implements IClone {
pub:
	id           u64
	worktrees    []WorktreeState
	repositories []RepositoryState
}

pub struct ProjectResponse implements IClone {
pub:
	id   u64
	wire []u8
}

pub enum RequestKind {
	create_room
	join_channel
	join_room
	rejoin_room
	leave_room
	call_user
	share_project
	unshare_project
	set_participant_role
	update_location
}

pub struct Request implements IClone {
pub:
	kind                      RequestKind
	room_id                   u64
	channel_id                u64
	user_id                   u64
	initial_project_id        ?u64
	project_id                u64
	role                      Role
	location                  ?Location
	reshared                  []ProjectUpdate
	rejoined                  []RejoinProject
	resends_worktree_settings bool
	worktrees                 []WorktreeMetadata
	is_ssh_project            bool
	windows_paths             ?bool
	features                  []string
}

pub struct Response implements IClone {
pub:
	rooms       []RoomProto
	channel_id  ?u64
	connections []ConnectionInfo
	project_id  u64
	message_id  u32
	reshared    []ProjectResponse
	rejoined    []ProjectResponse
}

pub enum TrackKind {
	audio
	video
}

pub struct Publication implements Owned {
pub:
	native   Resource
	sid      string
	is_audio bool
	is_muted bool
}

pub struct RemoteTrack implements IClone {
pub:
	kind   TrackKind
	sid    string
	native arc.Arc[callroom.Resource]
}

fn (track &RemoteTrack) clone() RemoteTrack {
	return RemoteTrack{ kind: track.kind, sid: track.sid.clone(), native: track.native.clone() }
}

pub struct PublicationState implements IClone {
pub:
	publication arc.Arc[callroom.Publication]
	tracks      []RemoteTrack
}

fn (state &PublicationState) clone() PublicationState {
	mut tracks := []RemoteTrack{}
	for i := 0; i < state.tracks.len; i++ { tracks << state.tracks[i].clone() }
	return PublicationState{ publication: state.publication.clone(), tracks: tracks }
}

pub struct LiveParticipant implements IClone {
pub:
	native       arc.Arc[callroom.Resource]
	identity     string
	publications []PublicationState
}

fn (participant &LiveParticipant) clone() LiveParticipant {
	mut publications := []PublicationState{}
	for i := 0; i < participant.publications.len; i++ {
		publications << participant.publications[i].clone()
	}
	return LiveParticipant{ native: participant.native.clone(), identity: participant.identity.clone(), publications: publications }
}

pub enum LiveEventKind {
	track_subscribed
	track_unsubscribed
	active_speakers_changed
	track_muted
	track_unmuted
	local_track_unpublished
	local_track_published
	disconnected
	other
}

pub struct LiveEvent implements Owned {
pub:
	kind         LiveEventKind
	identity     string
	tracks       []RemoteTrack
	publications []arc.Arc[callroom.Publication]
	speakers     []string
	reason       string
}

pub struct EventPoll implements Owned {
pub:
	ready  bool
	closed bool
pub mut:
	events []LiveEvent
}

pub enum EventKind {
	room_joined
	participant_location_changed
	remote_video_tracks_changed
	remote_video_track_unsubscribed
	remote_audio_tracks_changed
	remote_project_shared
	remote_project_unshared
	remote_project_joined
	remote_project_invitation_discarded
	room_left
	local_screen_share_started
	local_screen_share_stopped
}

pub struct Event implements Owned {
pub:
	kind                EventKind
	channel_id          ?u64
	participant_id      u64
	sid                 string
	users               []arc.Arc[callroom.User]
	project_id          u64
	worktree_root_names []string
}

pub enum Sound {
	joined
	guest_joined
	leave
	mute
	unmute
	start_screenshare
	stop_screenshare
}

pub enum ConnectionQuality {
	lost
	poor
	good
	excellent
}

pub enum ClientStatus {
	connected
	signed_out
	disconnected
}

pub struct StatusPoll implements Copy {
pub:
	ready  bool
	closed bool
}

pub enum NativeKind {
	rpc
	connect
	get_users
	project_in_room
	room_sid
	room_stats
	publish_microphone
	publish_screen
	publish_wayland
	unpublish_local
	unpublish_track
}

pub struct NativeRequest implements Owned {
pub:
	kind       NativeKind
	resources  []arc.Arc[callroom.Resource]
	request    Request
	connection ConnectionInfo
	user_ids   []u64
	project_id u64
	user_name  string
	is_staff   bool
	sid        string
}

pub struct PublicationResult implements Owned {
pub:
	publication arc.Arc[callroom.Publication]
pub mut:
	streams   []Resource
	input_lag []arc.Arc[callroom.Resource]
	failures  []Resource
}

pub struct NativePoll implements Owned {
pub:
	ready     bool
	response  Response
	users     []arc.Arc[callroom.User]
	resources []arc.Arc[callroom.Resource]
	text      string
pub mut:
	events       []Resource
	publications []PublicationResult
}

pub enum SubscriptionKind {
	room_updated
	released
	app_quit
}

pub struct SubscriptionSpec implements Owned {
pub:
	kind   SubscriptionKind
	target arc.Weak[callroom.RoomCell]
	client []arc.Arc[callroom.Resource]
}

pub struct LocalParticipant implements Owned {
pub mut:
	role            Role
	projects        []RemoteProject
	active_projects []arc.Weak[callroom.Resource]
}

pub struct AudioTrack implements Owned {
pub:
	sid    string
	track  arc.Arc[callroom.Resource]
	stream Resource
}

pub struct RemoteParticipant implements Owned {
pub:
	user_id u64
	user    arc.Arc[callroom.User]
pub mut:
	participant_index u32
	peer_id           u64
	projects          []RemoteProject
	location          Location
	role              Role
	muted             bool = true
	speaking          bool
	video_tracks      []RemoteTrack
	audio_tracks      []AudioTrack
}

struct Followers implements IClone {
	leader_id  u64
	project_id u64
mut:
	followers []u64
}

pub struct ActiveProject implements Copy {
pub:
	project_id u64
	host_id    u64
}

struct ProjectCount implements Copy {
	id u64
mut:
	host  ?u64
	count u32
}

pub enum LocalTrackKind {
	pending
	published
}

struct LocalTrack implements Owned {
	kind       LocalTrackKind
	publish_id u64
mut:
	publications []arc.Arc[callroom.Publication]
	streams      []Resource
}

struct LiveKitRoom implements Owned {
	room arc.Arc[callroom.Resource]
mut:
	screen_tracks     []LocalTrack
	microphone_tracks []LocalTrack
	input_lag         []arc.Arc[callroom.Resource]
	muted_by_user     bool
	deafened          bool
	speaking          bool
	next_publish_id   u64
	updates           []Task
}

struct ProjectOwner implements Owned {
	id    u64
	owner arc.Arc[callroom.Resource]
}
