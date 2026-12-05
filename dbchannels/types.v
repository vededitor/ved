// SPDX-License-Identifier: GPL-3.0-or-later
module dbchannels

// Imported persistence and RPC models, kept typed until their home modules are linked.
pub enum Visibility {
	members
	public
}

pub enum Role {
	admin
	member
	talker
	guest
	banned
}

pub enum Direction {
	up
	down
}

pub fn (role Role) can_see_channel(visibility Visibility) bool {
	return role in [.admin, .member] || (visibility == .public && role in [.talker, .guest])
}

pub struct Channel implements IClone {
pub mut:
	id               i64
	name             string
	visibility       Visibility
	parent_path      string
	requires_zed_cla bool
	channel_order    int
}

pub fn (channel &Channel) path() string { return '${channel.parent_path}${channel.id}/' }

pub fn (channel &Channel) is_root() bool { return channel.parent_path.len == 0 }

pub fn (channel &Channel) root_id() i64 {
	if channel.is_root() { return channel.id }
	return channel.parent_path.split('/')[0].i64()
}

pub fn (channel &Channel) parent_id() ?i64 {
	parts := channel.parent_path.trim_right('/').split('/')
	if channel.is_root() || parts.len == 0 { return none }
	return parts.last().i64()
}

pub fn (channel &Channel) ancestors_including_self() []i64 {
	mut result := []i64{}
	for part in channel.parent_path.split('/') { if part.len > 0 { result << part.i64() } }
	result << channel.id
	return result
}

pub struct Membership {
pub:
	id         i64
	channel_id i64
	user_id    i64
	accepted   bool
	role       Role
}

pub struct Participant {
pub:
	channel_id i64
	user_id    i64
}

pub struct Room implements IClone {
pub:
	id           i64
	channel_id   i64
	livekit_room string
}

pub struct BufferVersionRow {
pub:
	id                i64
	channel_id        i64
	epoch             ?i64
	lamport_timestamp ?i64
	replica_id        ?i64
}

pub struct VectorClockEntry {
pub:
	timestamp  u32
	replica_id u32
}

pub struct BufferVersion implements IClone {
pub:
	channel_id u64
	epoch      u64
	version    []VectorClockEntry
}

pub struct MemberChannel implements IClone {
pub:
	membership Membership
	channel    Channel
}

pub struct ChannelsForUser implements IClone {
pub:
	channel_memberships      []Membership
	channels                 []Channel
	invited_channels         []Channel
	channel_participants     map[i64][]i64
	latest_buffer_versions   []BufferVersion
	observed_buffer_versions []BufferVersion
}

pub struct MembershipUpdated implements IClone {
pub:
	channel_id       i64
	new_channels     ChannelsForUser
	removed_channels []i64
}

pub struct Notification {
pub:
	id i64
}

pub struct InviteMemberResult implements IClone {
pub:
	channel       Channel
	notifications []Notification
}

pub struct RespondToChannelInvite implements IClone {
pub:
	membership_update ?MembershipUpdated
	notifications     []Notification
}

pub struct RemoveChannelMemberResult implements IClone {
pub:
	membership_update MembershipUpdated
	notification_id   ?i64
}

pub type SetMemberRoleResult = MembershipUpdated | Channel

pub struct JoinRoom {
pub:
	id i64
}

pub struct JoinedChannel implements IClone {
pub:
	room              JoinRoom
	membership_update ?MembershipUpdated
	role              Role
}

pub struct CreatedChannel implements IClone {
pub:
	channel    Channel
	membership ?Membership
}

pub struct RemovedChannels implements IClone {
pub:
	root_id  i64
	channels []i64
}

pub struct MovedChannels implements IClone {
pub:
	root_id  i64
	channels []Channel
}

pub struct OptionalMembership {
pub:
	value ?Membership
}

pub struct OptionalRole {
pub:
	value ?Role
}

pub struct OptionalId {
pub:
	value ?i64
}

pub struct SqlNull {}

pub type SqlValue = i64 | bool | string | SqlNull

pub struct Query implements Owned {
pub:
	sql        string
	parameters []SqlValue
}

pub struct Rows implements IClone {
pub:
	channels        []Channel
	memberships     []Membership
	member_channels []MemberChannel
	participants    []Participant
	buffers         []BufferVersionRow
	rooms           []Room
	ids             []i64
	maximum         ?int
	affected        u64
	count           u64
}

// A transaction is unique even though the native handle itself is a scalar.
// Hosts serialize each handle, commit atomically, and roll back on rollback().
pub struct Transaction implements Owned {
pub:
	id u64
}

pub struct Task implements Owned {
pub:
	id u64
}

pub struct Database {
pub:
	id u64
}

pub enum WorkKind {
	create
	join
	visibility
	delete
	invite
	rename
	respond
	remove
	get_channels
	set_role
	get_channel
	move
	reorder
}

pub struct Work implements Owned {
pub:
	database      Database
	kind          WorkKind
	channel_id    i64
	parent_id     ?i64
	user_id       i64
	other_user_id i64
	connection_id u64
	name          string
	visibility    Visibility
	role          Role
	accept        bool
	direction     Direction
}

pub type Outcome = CreatedChannel
	| JoinedChannel
	| Channel
	| RemovedChannels
	| InviteMemberResult
	| RespondToChannelInvite
	| RemoveChannelMemberResult
	| ChannelsForUser
	| MembershipUpdated
	| MovedChannels
	| []Channel

// Explicit placeholders for SeaORM/DatabaseTransaction, notification queries,
// room helpers, buffer queries, nanoid, and the async executor. Scheduling takes
// Work by value. A query owns parameters for its complete I/O operation.
pub interface Host {
mut:
	schedule(work Work) Task
	begin(database_id u64) !Transaction
	commit(tx &Transaction) !
	rollback(tx &Transaction)
	query(tx &Transaction, query Query) !Rows
	create_invitation_notification(tx &Transaction, invitee i64, channel_id i64, channel_name &string, inviter i64, unread bool) ![]Notification
	mark_invitation_read(tx &Transaction, user_id i64, channel_id i64, response bool) ![]Notification
	remove_invitation_notification(tx &Transaction, user_id i64, channel_id i64) !OptionalId
	observed_channel_buffer_changes(tx &Transaction, buffers &map[i64]i64, user_id i64) ![]BufferVersion
	join_channel_room_internal(tx &Transaction, room_id i64, user_id i64, connection_id u64, role Role) !JoinRoom
	random_id(length int) string
	log(message string)
}

fn placeholders(ids &[]i64, start int) string {
	mut parts := []string{}
	for index in 0 .. ids.len { parts << '$' + (start + index).str() }
	return if parts.len == 0 { 'NULL' } else { parts.join(', ') }
}

fn id_parameters(ids &[]i64) []SqlValue {
	mut values := []SqlValue{}
	for id in ids { values << SqlValue(id) }
	return values
}
