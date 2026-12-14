// SPDX-License-Identifier: GPL-3.0-or-later
module collabdb

fn check_integer_id[T]() {
	id := id_from_proto[T](0x100000001)
	assert id_to_proto(id) == 1
	assert id_display(id) == '1'
	assert id_try_from_u64[T](0)! == T(0)
	assert id_try_from_u64[T](2147483647)! == T(max_db_id)
	if _ := id_try_from_u64[T](2147483648) {
		assert false
	} else {
		assert err.msg() == 'error converting ' + T.name.all_after_last('.') + ' to u64'
	}
}

fn test_db_ids() {
	check_integer_id[BufferId]()
	check_integer_id[ChannelBufferCollaboratorId]()
	check_integer_id[ChannelChatParticipantId]()
	check_integer_id[ChannelId]()
	check_integer_id[ChannelMemberId]()
	check_integer_id[ContactId]()
	check_integer_id[ExtensionId]()
	check_integer_id[FlagId]()
	check_integer_id[FollowerId]()
	check_integer_id[HostedProjectId]()
	check_integer_id[MessageId]()
	check_integer_id[NotificationId]()
	check_integer_id[NotificationKindId]()
	check_integer_id[ProjectCollaboratorId]()
	check_integer_id[ProjectId]()
	check_integer_id[ReplicaId]()
	check_integer_id[RoomId]()
	check_integer_id[RoomParticipantId]()
	check_integer_id[ServerId]()
	check_integer_id[SignupId]()
	check_integer_id[UserId]()
	assert id_to_proto(id_from_proto[UserId](0xffffffff)) == u64(0xffffffffffffffff)
	assert id_null() == none
}

fn test_thread_ids() {
	canonical := 'f81d4fae-7dec-11d0-a765-00a0c91e6bf6'
	for text in [canonical, canonical.to_upper(), canonical.replace('-', ''), '{' + canonical + '}', 'urn:uuid:' + canonical] {
		id := shared_thread_id_from_proto(text.clone())?
		assert id.to_proto() == canonical
		assert id.str() == canonical
	}
	assert shared_thread_id_from_proto('invalid') == none
	assert shared_thread_id_null() == none
	if _ := shared_thread_id_try_from_u64(0) {
		assert false
	} else {
		assert err.msg() == 'SharedThreadId uses UUID and cannot be converted from u64'
	}
}

fn test_channel_permissions_and_wire_values() {
	roles := [ChannelRole.admin, .member, .guest, .banned, .talker]
	overrides := ['01111', '00111', '00000', '00100', '00100']
	for i, role in roles {
		for j, other in roles {
			wins := overrides[i][j] == `1`
			assert role.should_override(other) == wins
			assert role.max(other) == if wins { role } else { other }
		}
		assert role.to_i32() == i
		assert channel_role_from_proto(role.to_proto()) == role
		assert role.can_use_microphone() == (i in [0, 1, 4])
		assert role.can_edit_projects() == (i < 2)
		assert role.requires_cla() == (i < 2)
		assert role.can_read_projects() == (i != 3)
		assert role.can_see_channel(.public_channel) == (i != 3)
		assert role.can_see_channel(.members) == (i < 2)
		member := ChannelMember{role: role}
		assert member.to_proto().role == role.to_proto()
	}
	assert ChannelMember{}.role == .member
	assert Channel{}.visibility == .members
	for i, visibility in [ChannelVisibility.public_channel, .members] {
		assert visibility.to_i32() == i
		assert visibility.db_value() == ['public', 'members'][i]
		assert channel_visibility_from_proto(visibility.to_proto()) == visibility
		channel := Channel{visibility: visibility}
		assert channel.to_proto().visibility == visibility.to_proto()
	}
}
