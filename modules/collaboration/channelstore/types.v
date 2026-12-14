// SPDX-License-Identifier: GPL-3.0-or-later
module channelstore

import sync.arc
import modules.collaboration.dbbuffers

pub const reconnect_timeout_ms = u64(30000)

pub enum Visibility {
	public
	members
}

pub enum Role {
	admin
	member
	guest
	banned
	talker
}

pub enum Capability {
	read_write
	read_only
}

pub enum MemberKind {
	member
	invitee
}

pub enum Direction {
	up
	down
}

pub enum Status {
	connected
	signed_out
	upgrade_required
	other
}

pub struct Channel implements IClone {
pub:
	id            u64
	name          string
	visibility    Visibility
	parent_path   []u64
	channel_order int
}

pub struct User implements IClone {
pub:
	legacy_id u64
	username  string
}

pub struct ChannelMembership {
pub:
	user arc.Arc[User] @[required]
	kind MemberKind
	role Role
}

pub struct MembershipSortKey['a] {
pub:
	role_order     u8
	kind_order     u8
	username_order &'a string
}

pub enum EventKind {
	channel_created
	channel_renamed
}

pub struct ChannelEvent {
pub:
	kind       EventKind
	channel_id u64
}

pub struct NotesVersion implements IClone {
pub mut:
	epoch   u64
	version dbbuffers.GlobalVersion
}

pub struct ChannelState implements IClone {
pub mut:
	latest   NotesVersion
	observed NotesVersion
	role     ?Role
}

// Runtime entity handles retain native identities; their Arc owners manage the
// matching references. Resource release callbacks are supplied by the host.
fn no_release(id u64) { _ = id }

pub struct NativeClient implements Drop {
pub:
	id      u64
	release fn (u64) = no_release
}

pub fn (mut value NativeClient) drop() { value.release(value.id) }

pub struct NativeUserStore implements Drop {
pub:
	id      u64
	release fn (u64) = no_release
}

pub fn (mut value NativeUserStore) drop() { value.release(value.id) }

pub struct NativeStore implements Drop {
pub:
	id      u64
	release fn (u64) = no_release
}

pub fn (mut value NativeStore) drop() { value.release(value.id) }

pub struct NativeBuffer implements Drop {
pub:
	id         u64
	channel_id u64
	release    fn (u64) = no_release
}

pub fn (mut value NativeBuffer) drop() { value.release(value.id) }

pub struct NativeTask implements Drop {
pub:
	id     u64
	cancel fn (u64) = no_release
}

pub fn (mut value NativeTask) drop() { value.cancel(value.id) }

pub struct Subscription implements Drop {
pub:
	id      u64
	release fn (u64) = no_release
}

pub fn (mut value Subscription) drop() { value.release(value.id) }

pub struct OpenBuffer {
pub:
	buffer arc.Weak[NativeBuffer] @[required]
}

pub struct LoadingBuffer {
pub:
	task arc.Arc[NativeTask] @[required]
}

pub type OpenEntityHandle = OpenBuffer | LoadingBuffer

pub struct ChannelIndex {
pub mut:
	by_id   map[u64]arc.Arc[Channel]
	ordered []u64
}

pub struct ChannelStore implements Owned {
pub mut:
	channel_index    ChannelIndex
	invitations      []arc.Arc[Channel]
	participants     map[u64][]arc.Arc[User]
	states           map[u64]ChannelState
	favorites        []u64
	outgoing_invites map[string]bool
	opened_buffers   map[u64]OpenEntityHandle
	did_subscribe    bool
	channels_loaded  bool
	update_queue     []UpdateChannels
	disconnect_task  []arc.Arc[NativeTask]
pub:
	client_handle arc.Arc[NativeClient]    @[required]
	user_store    arc.Arc[NativeUserStore] @[required]
	self_handle   arc.Weak[NativeStore]    @[required]
mut:
	subscriptions []Subscription
	workers       []arc.Arc[NativeTask]
}

pub struct ParticipantEntry implements IClone {
pub:
	channel_id           u64
	participant_user_ids []u64
}

pub struct UpdateChannels implements IClone {
pub:
	remove_channel_invitations     []u64
	channel_invitations            []Channel
	channels                       []Channel
	delete_channels                []u64
	latest_channel_buffer_versions []dbbuffers.ChannelVersion
	channel_participants           []ParticipantEntry
}

pub struct MembershipUpdate {
pub:
	channel_id u64
	role       int
}

pub struct UpdateUserChannels implements IClone {
pub:
	observed_channel_buffer_version []dbbuffers.ChannelVersion
	channel_memberships             []MembershipUpdate
}

pub struct MemberRow {
pub:
	user_id u64
	kind    MemberKind
	role    Role
}

pub enum RequestKind {
	create
	move
	reorder
	visibility
	invite
	remove_member
	set_role
	rename
	respond
	search
	remove
	rejoin
	subscribe
	update_buffer
}

pub struct Request implements Owned {
pub:
	kind       RequestKind
	channel_id u64
	parent_id  ?u64
	user_id    u64
	name       string
	visibility Visibility
	role       Role
	direction  Direction
	accept     bool
	limit      u64
	buffers    []dbbuffers.ChannelVersion
	operations []dbbuffers.Operation
}

pub struct Response implements Owned {
pub:
	channel ?Channel
	users   []User
	members []MemberRow
	buffers []dbbuffers.RejoinedBuffer
}

pub enum WorkKind {
	rpc
	load
	participants
	rejoin
	outgoing
	watch_status
	update_queue
	delayed_disconnect
	wait_channels
}

pub struct Work implements Owned {
pub:
	kind            WorkKind
	client          arc.Arc[NativeClient] @[required]
	store           arc.Weak[NativeStore] @[required]
	user_store      []arc.Arc[NativeUserStore]
	user_store_weak []arc.Weak[NativeUserStore]
	request         Request
	prerequisites   []arc.Arc[NativeTask]
	resource_name   string
	participants    []ParticipantEntry
	user_ids        []u64
	wait_ms         u64
}

pub struct Delivery implements Owned {
pub:
	kind          WorkKind
	request_kind  RequestKind
	channel_id    u64
	user_id       u64
	response      Response
	participants  []ParticipantEntry
	users         []arc.Arc[User]
	buffers       []arc.Arc[NativeBuffer]
	error_message string
}

pub struct ActionResult implements Owned {
pub:
	channel_id u64
	members    []ChannelMembership
	buffers    []arc.Arc[NativeBuffer]
}

pub struct BufferSnapshot implements IClone {
pub:
	epoch   u64
	version dbbuffers.GlobalVersion
}

pub enum WaitEventKind {
	loaded
	connected
	other
	timeout
	closed
}

pub struct WaitEvent {
pub:
	kind WaitEventKind
}

pub struct WaitChannels implements Owned {
pub:
	timeout_ms u64
}

// Typed GPUI, RPC, ChannelBuffer, user-store and scheduler placeholders. Jobs own
// all captured values; callbacks receive a weak store and must stop after its
// entity disappears. Completion is applied through Delivery.apply below.
pub interface Host {
mut:
	server_url() string
	set_global(store arc.Arc[NativeStore])
	global_store() ?arc.Arc[NativeStore]
	register_handler(store &arc.Weak[NativeStore], user_channels bool) Subscription
	schedule(work Work) arc.Arc[NativeTask]
	detach(task arc.Arc[NativeTask])
	ready_ok() arc.Arc[NativeTask]
	ready_error(message string) arc.Arc[NativeTask]
	ready_buffer(buffer arc.Arc[NativeBuffer]) arc.Arc[NativeTask]
	wrap_open(task arc.Arc[NativeTask], resource_name string) arc.Arc[NativeTask]
	watch_open(task arc.Arc[NativeTask], store arc.Weak[NativeStore], channel_id u64)
	status(client &arc.Arc[NativeClient]) Status
	send(client &arc.Arc[NativeClient], request Request) !
	rpc(client &arc.Arc[NativeClient], request &Request) !Response
	wait(task &arc.Arc[NativeTask]) !
	load_buffer(channel arc.Arc[Channel], client arc.Arc[NativeClient], users arc.Arc[NativeUserStore], store arc.Weak[NativeStore]) !arc.Arc[NativeBuffer]
	lookup_channel(store &arc.Weak[NativeStore], channel_id u64) !arc.Arc[Channel]
	get_users(users &arc.Arc[NativeUserStore], ids []u64) ![]arc.Arc[User]
	insert_users(users &arc.Arc[NativeUserStore], values []User) !
	cached_user(users &arc.Arc[NativeUserStore], id u64) ?arc.Arc[User]
	buffer_snapshot(buffer &arc.Arc[NativeBuffer]) BufferSnapshot
	set_rejoining(buffer &arc.Arc[NativeBuffer], value bool)
	disconnect(buffer &arc.Arc[NativeBuffer])
	connected(buffer &arc.Arc[NativeBuffer])
	channel_changed(buffer &arc.Arc[NativeBuffer])
	replace_collaborators(buffer &arc.Arc[NativeBuffer], collaborators []dbbuffers.Collaborator)
	serialize_operations(buffer &arc.Arc[NativeBuffer], version dbbuffers.GlobalVersion) arc.Arc[NativeTask]
	decode_apply_operations(buffer &arc.Arc[NativeBuffer], operations []dbbuffers.Operation) !
	await_operations(task &arc.Arc[NativeTask]) ![]dbbuffers.Operation
	split_operations(operations []dbbuffers.Operation) [][]dbbuffers.Operation
	notify()
	emit(event ChannelEvent)
	loaded(value bool) !
	log_error(message string)
}
