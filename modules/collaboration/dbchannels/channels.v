// SPDX-License-Identifier: GPL-3.0-or-later
module dbchannels

import encoding.utf8

/// Creates a new channel.
pub fn create_channel_in_transaction(name &string, parent_id ?i64, admin i64, tx &Transaction, mut host Host) !CreatedChannel {
	clean := sanitize_channel_name(name)!
	mut parent_path := ''
	if parent := parent_id {
		channel := get_channel_internal(parent, tx, mut host)!
		check_user_is_channel_admin(&channel, admin, tx, mut host)!
		parent_path = channel.path()
	}
	// Find the maximum channel_order among siblings to set the new channel at the end
	order := if parent_path.len == 0 { 0 } else { max_order(&parent_path, tx, mut host)! }
	host.log("Creating channel '${clean}' with parent_path='${parent_path}', max_order=${order}, new_order=${order + 1}")
	rows := host.query(tx, Query{
		sql:        'INSERT INTO channels (name, visibility, parent_path, channel_order) VALUES ($1, $2, $3, $4) RETURNING *'
		parameters: [
			SqlValue(clean.clone()),
			SqlValue('members'),
			SqlValue(parent_path.clone()),
			SqlValue(i64(order + 1)),
		]
	})!
	if rows.channels.len == 0 { return error('channel insert returned no row') }
	channel := rows.channels[0].clone()
	mut membership := ?Membership(none)
	if parent_id == none {
		members := host.query(tx, Query{
			sql:        'INSERT INTO channel_members (channel_id, user_id, accepted, role) VALUES ($1, $2, TRUE, $3) RETURNING *'
			parameters: [
				SqlValue(channel.id),
				SqlValue(admin),
				SqlValue('admin'),
			]
		})!
		if members.memberships.len == 0 { return error('membership insert returned no row') }
		membership = members.memberships[0]
	}
	return CreatedChannel{ channel: channel, membership: membership }
}

/// Adds a user to the specified channel.
pub fn join_channel_in_transaction(channel_id i64, user_id i64, connection u64, tx &Transaction, mut host Host) !JoinedChannel {
	channel := get_channel_internal(channel_id, tx, mut host)!
	mut role := channel_role_for_user(&channel, user_id, tx, mut host)!.value
	mut updated := ?MembershipUpdated(none)
	if role == none {
		invite := pending_invite_for_channel(&channel, user_id, tx, mut host)!.value
		if invitation := invite {
			// note, this may be a parent channel
			role = invitation.role
			host.query(tx, Query{ sql: 'UPDATE channel_members SET accepted = TRUE WHERE id = $1', parameters: [SqlValue(invitation.id)] })!
			updated = calculate_membership_updated(&channel, user_id, tx, mut host)!
		} else if channel.visibility == .public {
			role = Role.guest
			host.query(tx, Query{
				sql:        'INSERT INTO channel_members (channel_id, user_id, accepted, role) VALUES ($1, $2, TRUE, $3)'
				parameters: [
					SqlValue(channel.root_id()),
					SqlValue(user_id),
					SqlValue('guest'),
				]
			})!
			updated = calculate_membership_updated(&channel, user_id, tx, mut host)!
		}
	}
	selected := role or { return error('Forbidden') }
	if selected == .banned { return error('Forbidden') }
	livekit_room := 'channel-' + host.random_id(30)
	room_id := get_or_create_channel_room(channel_id, &livekit_room, tx, mut host)!
	room := host.join_channel_room_internal(tx, room_id, user_id, connection, selected)!
	return JoinedChannel{ room: room, membership_update: updated, role: selected }
}

/// Sets the visibility of the given channel.
pub fn set_channel_visibility_in_transaction(channel_id i64, visibility Visibility, admin i64, tx &Transaction, mut host Host) !Channel {
	channel := get_channel_internal(channel_id, tx, mut host)!
	check_user_is_channel_admin(&channel, admin, tx, mut host)!
	if visibility == .public {
		if parent_id := channel.parent_id() {
			parent := get_channel_internal(parent_id, tx, mut host)!
			if parent.visibility != .public { return error('BadPublicNesting: direction=parent') }
		}
	} else {
		children := get_channel_descendants_excluding_self([channel.clone()], tx, mut host)!
		for child in children {
			if child.visibility == .public { return error('BadPublicNesting: direction=children') }
		}
	}
	rows := host.query(tx, Query{
		sql:        'UPDATE channels SET visibility = $1 WHERE id = $2 RETURNING *'
		parameters: [
			SqlValue(visibility.str()),
			SqlValue(channel_id),
		]
	})!
	if rows.channels.len == 0 { return error('channel update returned no row') }
	return rows.channels[0].clone()
}

/// Deletes the channel with the specified ID.
pub fn delete_channel_in_transaction(channel_id i64, user_id i64, tx &Transaction, mut host Host) !RemovedChannels {
	channel := get_channel_internal(channel_id, tx, mut host)!
	check_user_is_channel_admin(&channel, user_id, tx, mut host)!
	children := get_channel_descendants_excluding_self([channel.clone()], tx, mut host)!
	mut ids := []i64{}
	for child in children { ids << child.id }
	ids << channel_id
	rows := host.query(tx, Query{ sql: 'SELECT COUNT(*) FROM room_participants INNER JOIN rooms ON rooms.id = room_participants.room_id WHERE rooms.channel_id IN (' + placeholders(&ids, 1) + ')', parameters: id_parameters(&ids) })!
	if rows.count > 0 { return error("can't delete channel while a call is in progress") }
	host.query(tx, Query{ sql: 'DELETE FROM channels WHERE id IN (' + placeholders(&ids, 1) + ')', parameters: id_parameters(&ids) })!
	return RemovedChannels{ root_id: channel.root_id(), channels: ids }
}

/// Invites a user to a channel as a member.
pub fn invite_channel_member_in_transaction(channel_id i64, invitee i64, inviter i64, role Role, tx &Transaction, mut host Host) !InviteMemberResult {
	channel := get_channel_internal(channel_id, tx, mut host)!
	check_user_is_channel_admin(&channel, inviter, tx, mut host)!
	if !channel.is_root() { return error('NotARootChannel') }
	host.query(tx, Query{
		sql:        'INSERT INTO channel_members (channel_id, user_id, accepted, role) VALUES ($1, $2, FALSE, $3)'
		parameters: [
			SqlValue(channel_id),
			SqlValue(invitee),
			SqlValue(role.str()),
		]
	})!
	notifications := host.create_invitation_notification(tx, invitee, channel_id, &channel.name, inviter, true)!
	return InviteMemberResult{ channel: channel, notifications: notifications }
}

pub fn sanitize_channel_name(name &string) !string {
	runes := name.runes()
	mut start := 0
	mut end := runes.len
	for start < end && utf8.is_space(runes[start]) { start++ }
	for end > start && utf8.is_space(runes[end - 1]) { end-- }
	trimmed := runes[start..end].string()
	clean := trimmed.trim_left('#')
	if clean.len == 0 { return error("channel name can't be blank") }
	return clean
}

/// Renames the specified channel.
pub fn rename_channel_in_transaction(channel_id i64, admin i64, name &string, tx &Transaction, mut host Host) !Channel {
	clean := sanitize_channel_name(name)!
	channel := get_channel_internal(channel_id, tx, mut host)!
	check_user_is_channel_admin(&channel, admin, tx, mut host)!
	rows := host.query(tx, Query{
		sql:        'UPDATE channels SET name = $1 WHERE id = $2 RETURNING *'
		parameters: [
			SqlValue(clean),
			SqlValue(channel_id),
		]
	})!
	if rows.channels.len == 0 { return error('channel update returned no row') }
	return rows.channels[0].clone()
}

/// accept or decline an invite to join a channel
pub fn respond_to_channel_invite_in_transaction(channel_id i64, user_id i64, accept bool, tx &Transaction, mut host Host) !RespondToChannelInvite {
	channel := get_channel_internal(channel_id, tx, mut host)!
	mut updated := ?MembershipUpdated(none)
	sql := if accept {
		'UPDATE channel_members SET accepted = TRUE WHERE channel_id = $1 AND user_id = $2 AND accepted = FALSE'
	} else {
		'DELETE FROM channel_members WHERE channel_id = $1 AND user_id = $2 AND accepted = FALSE'
	}
	rows := host.query(tx, Query{ sql: sql, parameters: [SqlValue(channel_id), SqlValue(user_id)] })!
	if rows.affected == 0 { return error('no such invitation') }
	if accept { updated = calculate_membership_updated(&channel, user_id, tx, mut host)! }
	notifications := host.mark_invitation_read(tx, user_id, channel_id, accept)!
	return RespondToChannelInvite{ membership_update: updated, notifications: notifications }
}

pub fn calculate_membership_updated(channel &Channel, user_id i64, tx &Transaction, mut host Host) !MembershipUpdated {
	new_channels := get_user_channels(user_id, channel, false, tx, mut host)!
	children := get_channel_descendants_excluding_self([channel.clone()], tx, mut host)!
	mut ids := []i64{}
	for child in children { ids << child.id }
	ids << channel.id
	mut removed := []i64{}
	for id in ids {
		mut found := false
		for item in new_channels.channels {
			if item.id == id {
				found = true
				break
			}
		}
		if !found { removed << id }
	}
	return MembershipUpdated{ channel_id: channel.id, new_channels: new_channels, removed_channels: removed }
}

/// Removes a channel member.
pub fn remove_channel_member_in_transaction(channel_id i64, member_id i64, admin i64, tx &Transaction, mut host Host) !RemoveChannelMemberResult {
	channel := get_channel_internal(channel_id, tx, mut host)!
	if member_id != admin { check_user_is_channel_admin(&channel, admin, tx, mut host)! }
	rows := host.query(tx, Query{
		sql:        'DELETE FROM channel_members WHERE channel_id = $1 AND user_id = $2'
		parameters: [
			SqlValue(channel_id),
			SqlValue(member_id),
		]
	})!
	if rows.affected == 0 { return error('no such member') }
	updated := calculate_membership_updated(&channel, member_id, tx, mut host)!
	notification := host.remove_invitation_notification(tx, member_id, channel_id)!
	return RemoveChannelMemberResult{ membership_update: updated, notification_id: notification.value }
}
