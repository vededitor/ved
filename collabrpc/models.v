// SPDX-License-Identifier: GPL-3.0-or-later
// Translation of crates/collab/src/rpc.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module collabrpc

import sync.arc

pub const reconnect_timeout_ms = i64(30000)
pub const cleanup_timeout_ms = i64(15000)
pub const notification_count_per_page = 50
pub const max_concurrent_connections = 512
pub const max_concurrent_handlers = 256

pub struct User implements IClone {
pub:
	id             u64
	username       string
	avatar_url     string
	github_login   string
	name           ?string
	admin          bool
	connected_once bool
}

pub struct Principal implements IClone {
pub:
	user User
}

pub enum ChannelRole {
	admin  = 0
	member = 1
	guest  = 2
	banned = 3
	talker = 4
}

pub enum ChannelVisibility {
	public_channel
	members
}

pub enum Capability {
	read_only
	read_write
}

pub enum ContactKind {
	accepted
	outgoing
	incoming
}

pub enum OperationKind {
	absent
	selections
	edit
	other
}

pub fn (r ChannelRole) can_see_channel(v ChannelVisibility) bool {
	return r != .banned && (v == .public_channel || r in [.admin, .member])
}

pub fn (r ChannelRole) can_use_microphone() bool { return r in [.admin, .member, .talker] }

pub struct Contact {
pub:
	user_id u64
	busy    bool
	online  bool
	kind    ContactKind
}

pub struct Participant {
pub:
	user_id u64
	peer_id ?u64
}

pub struct Room implements IClone {
pub mut:
	id           u64
	livekit_room string
	participants []Participant
}

pub struct Channel implements IClone {
pub:
	id         u64
	root_id    u64
	name       string
	visibility ChannelVisibility
	parent_id  ?u64
	opaque     []u8
}

pub struct Membership {
pub:
	user_id    u64
	channel_id u64
	role       ChannelRole
}

pub struct ChannelParticipants implements IClone {
pub:
	channel_id           u64
	participant_user_ids []u64
}

pub struct Record implements IClone {
pub:
	id   u64
	data []u8
}

pub struct BufferVersion implements IClone {
pub:
	channel_id u64
	epoch      u64
	version    []Record
}

pub struct Notification implements IClone {
pub:
	id      u64
	user_id u64
	data    []u8
}

pub struct Collaborator implements IClone {
pub:
	peer_id         ?u64
	replica_id      u32
	user_id         u64
	is_host         bool
	committer_name  ?string
	committer_email ?string
}

pub struct SettingFile implements IClone {
pub:
	path             string
	content          string
	kind             i32
	outside_worktree bool
}

pub struct LanguageServer implements IClone {
pub:
	id           u64
	name         string
	capabilities ?string
	data         []u8
}

pub struct Worktree implements IClone {
pub mut:
	id                   u64
	abs_path             string
	root_name            string
	visible              bool
	root_repo_common_dir ?string
	entries              []Record
	removed_entries      []u64
	scan_id              u64
	completed_scan_id    u64
	updated_repositories []Record
	removed_repositories []u64
	diagnostic_summaries []Record
	settings_files       []SettingFile
}

pub struct Repository implements IClone {
pub:
	id   u64
	data []u8
}

pub struct Project implements IClone {
pub mut:
	id                   u64
	old_connection_id    u64
	host_connection_id   u64
	host_features_json   string
	features             []string
	collaborators        []Collaborator
	worktrees            []Worktree
	repositories         []Repository
	removed_repositories []u64
	language_servers     []LanguageServer
	role                 ChannelRole
	windows_paths        bool
	replica_id           u32
}

pub struct LeftProject implements IClone {
pub:
	id             u64
	connection_ids []u64
	should_unshare bool
}

pub struct ChannelsForUser implements IClone {
pub:
	channels                 []Channel
	channel_memberships      []Membership
	observed_buffer_versions []BufferVersion
	latest_buffer_versions   []BufferVersion
	channel_participants     []ChannelParticipants
	invited_channels         []Channel
}

pub struct MembershipUpdated implements IClone {
pub:
	channel_id       u64
	new_channels     ChannelsForUser
	removed_channels []u64
}

pub struct LeftBuffer implements IClone {
pub:
	channel_id    u64
	connections   []u64
	collaborators []Collaborator
}

pub struct RejoinedBuffer implements IClone {
pub:
	channel_id    u64
	collaborators []Collaborator
	opaque        []u8
}

pub struct LiveKitConnectionInfo implements IClone {
pub:
	server_url  string
	token       string
	can_publish bool
}

pub struct Operation implements IClone {
pub:
	kind   OperationKind
	opaque []u8
}

// Payload is the typed projection of protobuf messages consumed in this source.
// opaque retains all fields of forwarded messages not inspected by this module;
// the protobuf adapter merges the typed projection when encoding a new message.
pub struct Payload implements IClone {
pub mut:
	id                           u64
	room_id                      u64
	project_id                   u64
	channel_id                   u64
	worktree_id                  u64
	buffer_id                    u64
	notification_id              u64
	user_id                      u64
	called_user_id               u64
	requester_id                 u64
	responder_id                 u64
	initial_project_id           ?u64
	optional_project_id          ?u64
	parent_id                    ?u64
	peer_id                      ?u64
	old_peer_id                  ?u64
	leader_id                    ?u64
	omit_leader_id               ?u64
	before_id                    ?u64
	name                         string
	query                        string
	path                         string
	content                      ?string
	kind                         ?i32
	outside_worktree             ?bool
	to                           u64
	direction                    i32
	limit                        u64
	role                         ChannelRole
	visibility                   ChannelVisibility
	accept                       bool
	contact_response             i32
	is_ssh_project               bool
	windows_paths                bool
	features                     []string
	committer_name               ?string
	committer_email              ?string
	location                     ?Record
	worktrees                    []Worktree
	operations                   []Operation
	version                      []Record
	epoch                        u64
	collaborators                []Collaborator
	collaborator                 ?Collaborator
	users                        []User
	user_ids                     []u64
	members                      []Record
	room                         ?Room
	channel                      ?Channel
	channels                     []Channel
	delete_channels              []u64
	channel_invitations          []Channel
	remove_channel_invitations   []u64
	channel_memberships          []Membership
	observed_buffer_versions     []BufferVersion
	latest_buffer_versions       []BufferVersion
	channel_participants         []ChannelParticipants
	contacts                     []Contact
	remove_contacts              []u64
	incoming_requests            []u64
	remove_incoming_requests     []u64
	outgoing_requests            []u64
	remove_outgoing_requests     []u64
	notifications                []Notification
	notification                 ?Notification
	done                         bool
	buffers                      []RejoinedBuffer
	reshared_projects            []Project
	rejoined_projects            []Project
	replica_id                   u32
	language_servers             []LanguageServer
	capabilities                 ?string
	language_server_id           u64
	server_name                  ?string
	metadata_updated             bool
	disk_diagnostics_updated     bool
	query_name                   string
	query_requires_write         bool
	live_kit_connection_info     ?LiveKitConnectionInfo
	root_name                    string
	abs_path                     string
	root_repo_common_dir         ?string
	root_repo_is_linked_worktree bool
	updated_entries              []Record
	removed_entries              []u64
	scan_id                      u64
	is_last_update               bool
	updated_repositories         []Record
	removed_repositories         []u64
	summary                      ?Record
	more_summaries               []Record
	opaque                       []u8
}

pub struct Packet implements IClone {
pub:
	name string
	data Payload
}

pub struct Envelope implements IClone {
pub:
	packet         Packet
	receipt        u64
	received_at_us i64
	background     bool
}

pub enum DbOperation {
	delete_stale_channel_chat_participants
	stale_server_resource_ids
	clear_stale_channel_buffer_collaborators
	clear_stale_room_participants
	clear_old_worktree_entries
	delete_stale_servers
	set_user_connected_once
	get_contacts
	incoming_call_for_user
	is_user_busy
	connection_lost
	create_room
	channel_id_for_room
	join_room
	rejoin_room
	set_room_participant_role
	has_contact
	call
	call_failed
	cancel_call
	decline_call
	update_room_participant_location
	share_project
	unshare_project
	delete_project
	get_project
	join_project
	leave_project
	update_project
	update_worktree
	update_repository
	remove_repository
	update_diagnostic_summary
	update_worktree_settings
	start_language_server
	update_server_capabilities
	project_connection_ids
	host_for_read_only_project_request
	host_for_mutating_project_request
	check_user_is_project_host
	connections_for_buffer_update
	check_room_participants
	follow
	unfollow
	room_connection_ids
	send_contact_request
	dismiss_contact_notification
	respond_to_contact_request
	remove_contact
	get_channels_for_user
	create_channel
	delete_channel
	invite_channel_member
	remove_channel_member
	set_channel_visibility
	set_channel_member_role
	rename_channel
	move_channel
	reorder_channel
	get_channel
	stale_room_connection
	join_channel
	join_channel_buffer
	update_channel_buffer
	rejoin_channel_buffers
	leave_channel_buffer
	observe_buffer_version
	get_notifications
	mark_notification_as_read_by_id
	leave_room
	leave_channel_buffers
	respond_to_channel_invite
}

pub struct DbRequest implements IClone {
pub:
	operation           DbOperation
	user_id             u64
	other_user_id       u64
	connection_id       u64
	other_connection_id u64
	server_id           u64
	capability          Capability
	payload             Payload
	environment         string
}

pub struct DbReply {
pub mut:
	detached_livekit_room string
	transaction_token     ?u64
	transaction           []TransactionGuard
	flag                  bool
	present               bool
	id                    u64
	ids                   []u64
	channel_ids           []u64
	host_id               u64
	connection_ids        []u64
	room                  Room
	channel               ?Channel
	channels              []Channel
	contacts              []Contact
	notification_id       ?u64
	notifications         []Notification
	project               Project
	projects              []Project
	reshared_projects     []Project
	rejoined_projects     []Project
	left_projects         []LeftProject
	membership            ?Membership
	membership_update     ?MembershipUpdated
	channels_for_user     ChannelsForUser
	canceled_user_ids     []u64
	stale_user_ids        []u64
	collaborators         []Collaborator
	left_buffers          []LeftBuffer
	buffers               []RejoinedBuffer
	epoch                 u64
	version               []Record
	payload               Payload
}

pub struct PoolConnection implements IClone {
pub:
	id      u64
	user_id u64
	admin   bool
	version string
}

pub struct ChannelConnection {
pub:
	connection_id u64
	user_id       u64
	role          ChannelRole
}

pub enum PoolOperation {
	add
	remove
	reset
	subscribe
	unsubscribe
}

pub struct PoolMutation implements IClone {
pub:
	operation  PoolOperation
	connection PoolConnection
	user_id    u64
	channel_id u64
	role       ChannelRole
}

pub struct PoolSnapshot implements IClone {
pub:
	connections   []PoolConnection
	subscriptions []Membership
}

pub enum UserOperation {
	get_by_ids
	get_by_github_login
	fuzzy_search
	search_channel_members
}

pub struct UserRequest implements IClone {
pub:
	operation UserOperation
	ids       []u64
	query     string
	limit     u32
	channel   ?Channel
}

pub struct UserReply implements IClone {
pub:
	users   []User
	members []Record
}

pub enum PeerOperation {
	send
	forward_send
	respond
	respond_error
	end_stream
	forward_request
	forward_stream
	disconnect
	teardown
	add_connection
	start_request
	poll_requests
	cancel_request
}

pub struct PeerRequest implements IClone {
pub:
	operation      PeerOperation
	sender_id      u64
	receiver_id    u64
	receipt        u64
	packet         Packet
	error_code     string
	error_message  string
	request_tokens []u64
}

pub struct PeerReply implements IClone {
pub:
	connection_id u64
	packets       []Packet
	packet        Packet
	request_token u64
	stream_token  u64
	error_message string
	done          bool
}

pub enum LiveKitOperation {
	room_token
	guest_token
	update_participant
	remove_participant
	delete_room
}

pub struct LiveKitRequest implements IClone {
pub:
	operation        LiveKitOperation
	room             string
	user_id          u64
	can_publish      bool
	can_subscribe    bool
	can_publish_data bool
	hidden           bool
	recorder         bool
}

pub struct LiveKitReply implements IClone {
pub:
	server_url string
	token      string
}

pub struct LogEntry implements IClone {
pub:
	level   string
	message string
	fields  map[string]string
	metrics map[string]f64
}

pub enum LockKind {
	database
	connection_pool
}

// All callbacks are leaves from modules not yet ported. Their errors are real:
// an uninstalled database or peer never returns a successful dummy response.
// callback_token is an opaque native context retained by this owner; callbacks
// may borrow requests only for their call and return independently owned replies.
pub struct Services implements Drop {
pub:
	callback_token      u64
	release             fn (u64)                                = noop_release
	acquire             fn (u64, LockKind, u64) !u64            = missing_acquire
	unlock              fn (u64, LockKind, u64)                 = noop_unlock
	database            fn (u64, u64, &DbRequest) !DbReply      = missing_database
	pool_read           fn (u64, u64) !PoolSnapshot             = missing_pool_read
	pool_write          fn (u64, u64, &PoolMutation) !          = missing_pool_write
	peer                fn (u64, &PeerRequest) !PeerReply       = missing_peer
	users               fn (u64, &UserRequest) !UserReply       = missing_users
	livekit             fn (u64, &LiveKitRequest) !LiveKitReply = missing_livekit
	split_worktree      fn (u64, &Packet) ![]Packet             = missing_split_worktree
	split_repository    fn (u64, u64, &Repository) ![]Packet    = missing_split_repository
	now_us              fn (u64) i64               = default_now
	random_room         fn (u64, int) !string      = missing_random
	log                 fn (u64, &LogEntry)        = noop_log
	metrics             fn (u64, int, i64) !string = missing_metrics
	project_count       fn (u64) !i64              = missing_project_count
	protocol_version    u32
	livekit_enabled     bool
	environment         string
	stream_next         fn (u64, u64) !StreamEvent                    = missing_stream_next
	stream_close        fn (u64, u64)                                 = noop_cancel
	response_type       fn (u64, &string) !string                     = missing_response_type
	connection_commit   fn (u64, u64, PollSelection, u64) !           = missing_connection_commit
	connection_id_sent  fn (u64, u64, u64)                            = noop_connection_id
	connection_poll     fn (u64, u64, &PollInterest) !ConnectionEvent = missing_connection_poll
	release_transaction fn (u64, u64)      = noop_cancel
	release_connection  fn (u64, u64)      = noop_cancel
	schedule            fn (u64, Job) !u64 = missing_schedule
	cancel              fn (u64, u64)      = noop_cancel
}

pub struct Host implements Drop {
pub:
	services arc.Arc[Services]
}

pub struct Session implements Drop {
pub:
	state arc.Arc[SessionState]
}

pub struct SessionState {
pub:
	principal          Principal
	connection_id      u64
	host               Host
	geoip_country_code ?string
	system_id          ?string
}

pub struct DbHandle implements Drop {
pub:
	host  Host
	token u64
}

pub struct ConnectionPoolGuard implements Drop {
pub:
	host  Host
	token u64
}

pub struct Response implements Drop {
pub:
	host      Host
	receipt   u64
	responded arc.Atomic[bool]
}

pub struct StreamResponse implements Drop {
pub:
	host    Host
	receipt u64
	ended   arc.Atomic[bool]
}

pub struct ConnectionGuard implements Drop {
pub:
	count        []arc.Atomic[int]
	global_count bool
}

pub struct Server implements Drop {
pub:
	core arc.Arc[ServerCore]
}

pub struct ServerCore {
pub:
	id         u64
	host       Host
	handlers   []Registration
	teardown   arc.Atomic[bool]
	connecting arc.Atomic[int]
}

pub struct MessageContext implements Drop {
pub:
	session Session
	span_id u64
}

pub enum HandlerKind {
	request
	message
	stream
}

pub struct Registration implements IClone {
pub:
	message string
	handler string
	kind    HandlerKind
}

pub struct Job implements Drop {
pub:
	kind          JobKind
	not_before_us i64
	server        Server
	session       Session
	envelope      Envelope
	handler       string
	active        arc.Atomic[int]
}

pub enum JobKind {
	message
	cleanup
}

pub struct RequestGroup implements Drop {
pub:
	host   Host
	tokens []u64
}

pub struct OptionalId {
pub:
	value ?u64
}

pub struct ResponseStream implements Drop {
pub:
	host          Host
	token         u64
	response_type string
}

pub struct StreamEvent {
pub:
	done   bool
	packet Packet
}

pub struct PollInterest {
pub:
	receive         bool
	active_handlers int
}

pub struct ConnectionEvent {
pub:
	token              u64
	teardown_changed   bool
	io_completed       bool
	io_error           string
	completed_handlers []u64
	incoming           []Envelope
	stream_closed      bool
}

pub struct NativeConnection implements Drop {
pub:
	host  Host
	token u64
}

pub enum ConnectionPhase {
	live
	reconnect
	finished
}

pub struct ConnectionLoop implements Drop {
pub:
	server     Server
	session    Session
	connection NativeConnection
	active     arc.Atomic[int]
pub mut:
	phase           ConnectionPhase
	foreground      []u64
	reconnect_at_us i64
}

pub struct TransactionGuard implements Drop {
pub:
	host  Host
	token u64
}

pub enum PollSelection {
	teardown
	io
	foreground
	incoming
	closed
}

// Database defaults differ from protobuf enum defaults.
pub fn default_channel_role() ChannelRole { return .member }

pub fn default_channel_visibility() ChannelVisibility { return .members }

pub fn channel_role_from_proto(value i32) ChannelRole {
	return match value {
		1 { .member }
		2 { .guest }
		3 { .banned }
		4 { .talker }
		else { .admin }
	}
}

pub fn channel_role_to_proto(role ChannelRole) i32 { return i32(role) }

pub fn channel_visibility_from_proto(value i32) ChannelVisibility {
	return if value == 1 { ChannelVisibility.members } else { ChannelVisibility.public_channel }
}

pub fn channel_visibility_to_proto(value ChannelVisibility) i32 {
	return if value == .members { i32(1) } else { i32(0) }
}
