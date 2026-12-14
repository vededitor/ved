// SPDX-License-Identifier: GPL-3.0-or-later
// Translation of crates/collab/src/db/ids.rs.
module collabdb

import uuid

// The id_type! newtypes share a signed database representation.
pub type BufferId = i32
pub type ChannelBufferCollaboratorId = i32
pub type ChannelChatParticipantId = i32
pub type ChannelId = i32
pub type ChannelMemberId = i32
pub type ContactId = i32
pub type ExtensionId = i32
pub type FlagId = i32
pub type FollowerId = i32
pub type HostedProjectId = i32
pub type MessageId = i32
pub type NotificationId = i32
pub type NotificationKindId = i32
pub type ProjectCollaboratorId = i32
pub type ProjectId = i32
pub type ReplicaId = i32
pub type RoomId = i32
pub type RoomParticipantId = i32
pub type ServerId = i32
pub type SignupId = i32
pub type UserId = i32

pub const max_db_id = i32(2147483647)

// Protobuf casts truncate, whereas ORM conversions reject overflow.
pub fn id_from_proto[T](value u64) T {
	$if !prod {
		assert value != 0
	}
	return T(i32(value))
}

pub fn id_to_proto[T](id T) u64 {
	return u64(i64(i32(id)))
}

pub fn id_display[T](id T) string {
	return i32(id).str()
}

pub fn id_try_from_u64[T](value u64) !T {
	if value > u64(max_db_id) {
		name := T.name.all_after_last('.')
		return error('error converting ${name} to u64')
	}
	return T(i32(value))
}

pub fn id_null() ?i32 {
	return none
}

pub struct SharedThreadId {
pub:
	value uuid.UUID
}

pub fn shared_thread_id_from_proto(id string) ?SharedThreadId {
	return SharedThreadId{uuid.parse(id) or { return none }}
}

pub fn (id SharedThreadId) to_proto() string {
	return id.value.str()
}

pub fn shared_thread_id_try_from_u64(_ u64) !SharedThreadId {
	return error('SharedThreadId uses UUID and cannot be converted from u64')
}

pub fn shared_thread_id_null() ?uuid.UUID {
	return none
}

pub fn (id SharedThreadId) str() string {
	return id.to_proto()
}

/// ChannelRole gives you permissions for both channels and calls.
pub enum ChannelRole {
	/// Member can read/write, but not change permissions.
	member
	/// Admin can read/write and change permissions.
	admin
	/// Talker can read, but not write.
	/// They can use microphones and the channel chat
	talker
	/// Guest can read, but not write.
	/// They can not use microphones but can use the chat.
	guest
	/// Banned may not read.
	banned
}

/// Returns true if this role is more powerful than the other role.
pub fn (role ChannelRole) should_override(other ChannelRole) bool {
	return match role {
		.admin { other != .admin }
		.member { other in [.banned, .talker, .guest] }
		.talker, .banned { other == .guest }
		.guest { false }
	}
}

/// Returns the maximal role between the two
pub fn (role ChannelRole) max(other ChannelRole) ChannelRole {
	return if role.should_override(other) { role } else { other }
}

pub fn (role ChannelRole) can_see_channel(visibility ChannelVisibility) bool {
	return match role {
		.admin, .member { true }
		.guest, .talker { visibility == .public_channel }
		.banned { false }
	}
}

/// True if the role can share screen/microphone/projects into rooms.
pub fn (role ChannelRole) can_use_microphone() bool {
	return role in [.admin, .member, .talker]
}

/// True if the role can edit shared projects.
pub fn (role ChannelRole) can_edit_projects() bool {
	return role in [.admin, .member]
}

/// True if the role can read shared projects.
pub fn (role ChannelRole) can_read_projects() bool {
	return role != .banned
}

pub fn (role ChannelRole) requires_cla() bool {
	return role in [.admin, .member]
}

// Match collabrpc/models.v without linking the RPC server's global state.
pub enum ProtoChannelRole {
	admin = 0
	member = 1
	guest = 2
	banned = 3
	talker = 4
}

pub fn channel_role_from_proto(value ProtoChannelRole) ChannelRole {
	return match value {
		.admin { .admin }
		.member { .member }
		.talker { .talker }
		.guest { .guest }
		.banned { .banned }
	}
}

pub fn (role ChannelRole) to_proto() ProtoChannelRole {
	return match role {
		.admin { .admin }
		.member { .member }
		.talker { .talker }
		.guest { .guest }
		.banned { .banned }
	}
}

pub fn (role ChannelRole) to_i32() i32 {
	return i32(role.to_proto())
}

/// ChannelVisibility controls whether channels are public or private.
pub enum ChannelVisibility {
	/// Members channels are only visible to members of this channel or its parents.
	members
	/// Public channels are visible to anyone with the link. People join with the Guest role by default.
	public_channel
}

pub fn (visibility ChannelVisibility) db_value() string {
	return if visibility == .members { 'members' } else { 'public' }
}

pub enum ProtoChannelVisibility {
	public_channel = 0
	members = 1
}

pub fn channel_visibility_from_proto(value ProtoChannelVisibility) ChannelVisibility {
	return match value {
		.public_channel { .public_channel }
		.members { .members }
	}
}

pub fn (visibility ChannelVisibility) to_proto() ProtoChannelVisibility {
	return match visibility {
		.public_channel { .public_channel }
		.members { .members }
	}
}

pub fn (visibility ChannelVisibility) to_i32() i32 {
	return i32(visibility.to_proto())
}

/// Indicate whether a [Buffer] has permissions to edit.
pub enum Capability {
	/// The buffer is a mutable replica.
	read_write
	/// The buffer is a read-only replica.
	read_only
}
