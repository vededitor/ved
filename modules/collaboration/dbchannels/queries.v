// SPDX-License-Identifier: GPL-3.0-or-later
module dbchannels

/// Returns all channels for the user with the given ID.
/// Returns all channels for the user with the given ID that are descendants
/// of the specified ancestor channel.
pub fn get_user_channels(user_id i64, ancestor ?&Channel, include_invites bool, tx &Transaction, mut host Host) !ChannelsForUser {
	mut sql := 'SELECT channel_members.*, channels.* FROM channel_members INNER JOIN channels ON channels.id = channel_members.channel_id WHERE channel_members.user_id = $1'
	mut params := [SqlValue(user_id)]
	if !include_invites { sql += ' AND channel_members.accepted = TRUE' }
	if channel := ancestor {
		sql += ' AND channel_members.channel_id = $2'
		params << SqlValue(channel.root_id())
	}
	rows := host.query(tx, Query{ sql: sql, parameters: params })!
	mut roots := []Channel{}
	mut invites := []Channel{}
	mut memberships := []Membership{}
	mut roles := map[i64]Role{}
	for row in rows.member_channels {
		if row.membership.accepted {
			memberships << row.membership
			roots << row.channel.clone()
			roles[row.membership.channel_id] = row.membership.role
		} else {
			invites << row.channel.clone()
		}
	}
	mut descendants := get_channel_descendants_excluding_self(roots.clone(), tx, mut host)!
	descendants << roots
	mut channels := []Channel{}
	mut ids := []i64{}
	for channel in descendants {
		if role := roles[channel.root_id()] {
			if role.can_see_channel(channel.visibility) {
				ids << channel.id
				channels << channel.clone()
			}
		}
	}
	participants := host.query(tx, Query{ sql: 'SELECT rooms.channel_id, room_participants.user_id FROM room_participants INNER JOIN rooms ON rooms.id = room_participants.room_id WHERE rooms.channel_id IN (' + placeholders(&ids, 1) + ')', parameters: id_parameters(&ids) })!
	mut by_channel := map[i64][]i64{}
	for row in participants.participants { by_channel[row.channel_id] << row.user_id }
	buffers := host.query(tx, Query{ sql: 'SELECT * FROM buffers WHERE channel_id IN (' + placeholders(&ids, 1) + ')', parameters: id_parameters(&ids) })!
	mut channel_by_buffer := map[i64]i64{}
	mut latest := []BufferVersion{}
	for row in buffers.buffers {
		channel_by_buffer[row.id] = row.channel_id
		mut version := []VectorClockEntry{}
		if timestamp := row.lamport_timestamp {
			if replica := row.replica_id {
				version << VectorClockEntry{ timestamp: u32(timestamp), replica_id: u32(replica) }
			}
		}
		latest << BufferVersion{ channel_id: u64(row.channel_id), epoch: u64(row.epoch or { 0 }), version: version }
	}
	observed := host.observed_channel_buffer_changes(tx, &channel_by_buffer, user_id)!
	return ChannelsForUser{ channel_memberships: memberships, channels: channels, invited_channels: invites, channel_participants: by_channel, latest_buffer_versions: latest, observed_buffer_versions: observed }
}

/// Sets the role for the specified channel member.
pub fn set_channel_member_role_in_transaction(channel_id i64, admin i64, user_id i64, role Role, tx &Transaction, mut host Host) !SetMemberRoleResult {
	channel := get_channel_internal(channel_id, tx, mut host)!
	check_user_is_channel_admin(&channel, admin, tx, mut host)!
	rows := host.query(tx, Query{ sql: 'SELECT * FROM channel_members WHERE channel_id = $1 AND user_id = $2 LIMIT 1', parameters: [
		SqlValue(channel_id),
		SqlValue(user_id),
	] })!
	if rows.memberships.len == 0 { return error('no such member') }
	membership := rows.memberships[0]
	updated := host.query(tx, Query{ sql: 'UPDATE channel_members SET role = $1 WHERE id = $2 RETURNING *', parameters: [
		SqlValue(role.str()),
		SqlValue(membership.id),
	] })!
	if updated.memberships.len == 0 { return error('membership update returned no row') }
	if updated.memberships[0].accepted {
		return calculate_membership_updated(&channel, user_id, tx, mut host)!
	}
	return channel
}

/// Returns whether the given user is an admin in the specified channel.
pub fn check_user_is_channel_admin(channel &Channel, user_id i64, tx &Transaction, mut host Host) !Role {
	role := channel_role_for_user(channel, user_id, tx, mut host)!.value
	if selected := role {
		if selected == .admin { return selected }
	}
	return error('user is not a channel admin or channel does not exist')
}

/// Returns whether the given user is a member of the specified channel.
pub fn check_user_is_channel_member(channel &Channel, user_id i64, tx &Transaction, mut host Host) !Role {
	role := channel_role_for_user(channel, user_id, tx, mut host)!.value
	if selected := role {
		if selected in [.admin, .member] { return selected }
	}
	return error('user is not a channel member or channel does not exist')
}

/// Returns whether the given user is a participant in the specified channel.
pub fn check_user_is_channel_participant(channel &Channel, user_id i64, tx &Transaction, mut host Host) !Role {
	role := channel_role_for_user(channel, user_id, tx, mut host)!.value
	if selected := role {
		if selected != .banned { return selected }
	}
	return error('user is not a channel participant or channel does not exist')
}

/// Returns a user's pending invite for the given channel, if one exists.
pub fn pending_invite_for_channel(channel &Channel, user_id i64, tx &Transaction, mut host Host) !OptionalMembership {
	rows := host.query(tx, Query{ sql: 'SELECT * FROM channel_members WHERE channel_id = $1 AND user_id = $2 AND accepted = FALSE LIMIT 1', parameters: [
		SqlValue(channel.root_id()),
		SqlValue(user_id),
	] })!
	if rows.memberships.len == 0 { return OptionalMembership{} }
	return OptionalMembership{ value: rows.memberships[0] }
}

/// Returns the role for a user in the given channel.
pub fn channel_role_for_user(channel &Channel, user_id i64, tx &Transaction, mut host Host) !OptionalRole {
	rows := host.query(tx, Query{ sql: 'SELECT * FROM channel_members WHERE channel_id = $1 AND user_id = $2 AND accepted = TRUE LIMIT 1', parameters: [
		SqlValue(channel.root_id()),
		SqlValue(user_id),
	] })!
	if rows.memberships.len == 0 { return OptionalRole{} }
	role := rows.memberships[0].role
	if !role.can_see_channel(channel.visibility) { return OptionalRole{} }
	return OptionalRole{ value: role }
}

// Get the descendants of the given set if channels, ordered by their
// path.
pub fn get_channel_descendants_excluding_self(channels []Channel, tx &Transaction, mut host Host) ![]Channel {
	if channels.len == 0 { return []Channel{} }
	mut filters := []string{}
	mut params := []SqlValue{}
	for index, channel in channels {
		filters << 'parent_path LIKE $' + (index + 1).str()
		params << SqlValue(channel.path() + '%')
	}
	rows := host.query(tx, Query{ sql: 'SELECT * FROM channels WHERE ' + filters.join(' OR ') + " ORDER BY parent_path || id || '/' ASC", parameters: params })!
	return rows.channels.clone()
}

/// Returns the channel with the given ID.
pub fn get_channel_internal(channel_id i64, tx &Transaction, mut host Host) !Channel {
	rows := host.query(tx, Query{ sql: 'SELECT * FROM channels WHERE id = $1 LIMIT 1', parameters: [SqlValue(channel_id)] })!
	if rows.channels.len == 0 { return error('NoSuchChannel') }
	return rows.channels[0].clone()
}

pub fn get_or_create_channel_room(channel_id i64, livekit_room &string, tx &Transaction, mut host Host) !i64 {
	rows := host.query(tx, Query{ sql: 'SELECT * FROM rooms WHERE channel_id = $1 LIMIT 1', parameters: [SqlValue(channel_id)] })!
	if rows.rooms.len > 0 { return rows.rooms[0].id }
	inserted := host.query(tx, Query{ sql: 'INSERT INTO rooms (channel_id, live_kit_room) VALUES ($1, $2) RETURNING id', parameters: [
		SqlValue(channel_id),
		SqlValue(livekit_room.clone()),
	] })!
	if inserted.ids.len == 0 { return error('room insert returned no id') }
	return inserted.ids[0]
}

/// Move a channel from one parent to another
pub fn move_channel_in_transaction(channel_id i64, parent_id i64, admin i64, tx &Transaction, mut host Host) !MovedChannels {
	channel := get_channel_internal(channel_id, tx, mut host)!
	check_user_is_channel_admin(&channel, admin, tx, mut host)!
	parent := get_channel_internal(parent_id, tx, mut host)!
	if parent.root_id() != channel.root_id() { return error('WrongMoveTarget') }
	if channel.id in parent.ancestors_including_self() { return error('CircularNesting') }
	if channel.visibility == .public && parent.visibility != .public {
		return error('BadPublicNesting')
	}
	root_id := channel.root_id()
	parent_path := parent.path()
	old_path := channel.path()
	new_path := '${parent_path}${channel.id}/'
	order := max_order(&parent_path, tx, mut host)! + 1
	host.query(tx, Query{ sql: 'UPDATE channels SET parent_path = $1, channel_order = $2 WHERE id = $3 RETURNING *', parameters: [
		SqlValue(parent_path.clone()),
		SqlValue(i64(order)),
		SqlValue(channel_id),
	] })!
	updated := host.query(tx, Query{ sql: "UPDATE channels SET parent_path = REPLACE(parent_path, $1, $2) WHERE parent_path LIKE $3 || '%' RETURNING id", parameters: [
		SqlValue(old_path.clone()),
		SqlValue(new_path),
		SqlValue(old_path.clone()),
	] })!
	mut ids := [channel_id]
	ids << updated.ids
	rows := host.query(tx, Query{ sql: 'SELECT * FROM channels WHERE id IN (' + placeholders(&ids, 1) + ')', parameters: id_parameters(&ids) })!
	return MovedChannels{ root_id: root_id, channels: rows.channels.clone() }
}

pub fn reorder_channel_in_transaction(channel_id i64, direction Direction, user_id i64, tx &Transaction, mut host Host) ![]Channel {
	mut channel := get_channel_internal(channel_id, tx, mut host)!
	if channel.is_root() {
		host.log('Skipping reorder of root channel ${channel.id}')
		return []Channel{}
	}
	host.log("Reordering channel ${channel.id} (parent_path: '${channel.parent_path}', order: ${channel.channel_order})")
	// Check if user is admin of the channel
	check_user_is_channel_admin(&channel, user_id, tx, mut host)!
	// Find the sibling channel to swap with
	// Find channel with highest order less than current
	// Find channel with lowest order greater than current
	comparison := if direction == .up { '<' } else { '>' }
	ordering := if direction == .up { 'DESC' } else { 'ASC' }
	host.log("Looking for sibling with parent_path='${channel.parent_path}' and order ${comparison} ${channel.channel_order}")
	rows := host.query(tx, Query{ sql: 'SELECT * FROM channels WHERE parent_path = $1 AND channel_order ' + comparison + ' $2 ORDER BY channel_order ' + ordering + ' LIMIT 1', parameters: [
		SqlValue(channel.parent_path.clone()),
		SqlValue(i64(channel.channel_order)),
	] })!
	if rows.channels.len == 0 {
		host.log('No sibling found to swap with')
		// No sibling to swap with
		return []Channel{}
	}
	mut sibling := rows.channels[0].clone()
	host.log("Found sibling ${sibling.id} (parent_path: '${sibling.parent_path}', order: ${sibling.channel_order})")
	current_order := channel.channel_order
	sibling_order := sibling.channel_order
	host.query(tx, Query{ sql: 'UPDATE channels SET channel_order = $1 WHERE id = $2', parameters: [
		SqlValue(i64(current_order)),
		SqlValue(sibling.id),
	] })!
	sibling.channel_order = current_order
	host.query(tx, Query{ sql: 'UPDATE channels SET channel_order = $1 WHERE id = $2', parameters: [
		SqlValue(i64(sibling_order)),
		SqlValue(channel.id),
	] })!
	channel.channel_order = sibling_order
	host.log('Reorder complete. Swapped channels ${channel.id} and ${sibling.id}')
	return [channel, sibling]
}

pub fn max_order(parent_path &string, tx &Transaction, mut host Host) !int {
	rows := host.query(tx, Query{ sql: 'SELECT MAX(channel_order) AS max_order FROM channels WHERE parent_path = $1', parameters: [SqlValue(parent_path.clone())] })!
	return rows.maximum or { 0 }
}
