// SPDX-License-Identifier: GPL-3.0-or-later
module dbrooms

fn number(value i64) SqlValue { return SqlValue(value) }

fn string_value(value &string) SqlValue { return SqlValue(value.clone()) }

fn optional_number(value ?i64) SqlValue {
	if n := value { return number(n) }
	return SqlValue(SqlNull{})
}

fn query(tx &Transaction, mut host Host, statement string, values []SqlValue) !Rows {
	return host.query(tx, Query{ sql: statement, parameters: values })
}

fn predicate_ids(ids &[]i64, start int) string {
	if ids.len == 0 { return 'NULL' }
	mut fields := []string{}
	for i in 0 .. ids.len { fields << '$${start + i}' }
	return fields.join(', ')
}

fn numbers(ids &[]i64) []SqlValue {
	mut values := []SqlValue{}
	for id in ids { values << number(id) }
	return values
}

fn room_row(room_id i64, tx &Transaction, mut host Host) !RoomRow {
	rows := query(tx, mut host, 'SELECT * FROM rooms WHERE id = $1 LIMIT 1', [number(room_id)])!
	if rows.rooms.len == 0 { return error('could not find room') }
	return rows.rooms[0].clone()
}

fn clear_stale(room_id i64, server_id i32, tx &Transaction, mut host Host) !RefreshedRoom {
	statement := 'room_id = $1 AND answering_connection_id IS NOT NULL AND answering_connection_server_id <> $2'
	rows := query(tx, mut host, 'SELECT * FROM room_participants WHERE ' + statement, [
		number(room_id),
		number(server_id),
	])!
	mut stale := []i64{}
	for row in rows.participants { stale << row.user_id }
	query(tx, mut host, 'DELETE FROM room_participants WHERE ' + statement, [
		number(room_id),
		number(server_id),
	])!
	pending := query(tx, mut host, 'SELECT * FROM room_participants WHERE calling_user_id IN (' + predicate_ids(&stale, 1) + ') AND answering_connection_id IS NULL', numbers(&stale))!
	mut ids := []i64{}
	mut canceled := []i64{}
	for row in pending.participants {
		ids << row.id
		canceled << row.user_id
	}
	query(tx, mut host, 'DELETE FROM room_participants WHERE id IN (' + predicate_ids(&ids, 1) + ')', numbers(&ids))!
	joined := get_channel_room(room_id, tx, mut host)!
	if joined.channel == none && joined.room.participants.len == 0 {
		query(tx, mut host, 'DELETE FROM projects WHERE room_id = $1', [number(room_id)])!
		query(tx, mut host, 'DELETE FROM rooms WHERE id = $1', [number(room_id)])!
	}
	return RefreshedRoom{joined.room, joined.channel, stale, canceled}
}

fn create(user i64, connection ConnectionId, livekit &string, tx &Transaction, mut host Host) !Room {
	rows := query(tx, mut host, 'INSERT INTO rooms (live_kit_room) VALUES ($1) RETURNING *', [string_value(livekit)])!
	if rows.rooms.len == 0 { return error('failed to create room') }
	id := rows.rooms[0].id
	query(tx, mut host, 'INSERT INTO room_participants (room_id,user_id,answering_connection_id,answering_connection_server_id,answering_connection_lost,calling_user_id,calling_connection_id,calling_connection_server_id,participant_index,role) VALUES ($1,$2,$3,$4,FALSE,$2,$3,$4,0,$5)', [
		number(id),
		number(user),
		number(i32(connection.id)),
		number(i32(connection.owner_id)),
		SqlValue('admin'),
	])!
	return get_room(id, tx, mut host)
}

fn make_call(work &Work, tx &Transaction, mut host Host) !CallResult {
	rows := query(tx, mut host, 'SELECT * FROM room_participants WHERE user_id = $1 AND room_id = $2 LIMIT 1', [
		number(work.user_id),
		number(work.room_id),
	])!
	if rows.participants.len == 0 { return error('user is not in the room') }
	role := rows.participants[0].role or { Role.member }
	invited := match role {
		.admin, .member { Role.member }
		.guest, .talker { Role.guest }
		.banned { return error('banned users cannot invite') }
	}
	query(tx, mut host, 'INSERT INTO room_participants (room_id,user_id,answering_connection_lost,calling_user_id,calling_connection_id,calling_connection_server_id,initial_project_id,role) VALUES ($1,$2,FALSE,$3,$4,$5,$6,$7)', [
		number(work.room_id),
		number(work.other_user_id),
		number(work.user_id),
		number(i32(work.connection.id)),
		number(i32(work.connection.owner_id)),
		optional_number(work.initial_project_id),
		SqlValue(invited.str()),
	])!
	room := get_room(work.room_id, tx, mut host)!
	incoming := build_incoming_call(&room, work.other_user_id) or { return error('failed to build incoming call') }
	return CallResult{room, incoming}
}

fn decline(expected ?i64, user i64, tx &Transaction, mut host Host) !OptionalRoom {
	mut statement := 'SELECT * FROM room_participants WHERE user_id = $1 AND answering_connection_id IS NULL'
	mut args := [number(user)]
	if id := expected {
		statement += ' AND room_id = $2'
		args << number(id)
	}
	statement += ' LIMIT 1'
	rows := query(tx, mut host, statement, args)!
	if rows.participants.len == 0 {
		if expected != none { return error('could not find call to decline') }
		return OptionalRoom{}
	}
	row := rows.participants[0]
	query(tx, mut host, 'DELETE FROM room_participants WHERE id = $1', [number(row.id)])!
	return OptionalRoom{get_room(row.room_id, tx, mut host)!}
}

fn cancel(work &Work, tx &Transaction, mut host Host) !Room {
	rows := query(tx, mut host, 'SELECT * FROM room_participants WHERE user_id = $1 AND room_id = $2 AND calling_connection_id = $3 AND calling_connection_server_id = $4 AND answering_connection_id IS NULL LIMIT 1', [
		number(work.user_id),
		number(work.room_id),
		number(i32(work.connection.id)),
		number(i32(work.connection.owner_id)),
	])!
	if rows.participants.len == 0 { return error('no call to cancel') }
	query(tx, mut host, 'DELETE FROM room_participants WHERE id = $1', [number(rows.participants[0].id)])!
	return get_room(work.room_id, tx, mut host)
}

pub fn get_next_participant_index_internal(room_id i64, tx &Transaction, mut host Host) !int {
	rows := query(tx, mut host, 'SELECT participant_index FROM room_participants WHERE room_id = $1 AND participant_index IS NOT NULL', [number(room_id)])!
	mut indices := []int{}
	for row in rows.participants { if index := row.participant_index { indices << index } }
	mut index := 0
	for (index in indices) { index++ }
	return index
}

fn accept_invitation(room_id i64, user i64, connection ConnectionId, index int, tx &Transaction, mut host Host) !u64 {
	rows := query(tx, mut host, 'UPDATE room_participants SET participant_index = $1, answering_connection_id = $2, answering_connection_server_id = $3, answering_connection_lost = FALSE WHERE room_id = $4 AND user_id = $5 AND answering_connection_id IS NULL', [
		number(index),
		number(i32(connection.id)),
		number(i32(connection.owner_id)),
		number(room_id),
		number(user),
	])!
	return rows.affected
}

fn join(work &Work, tx &Transaction, mut host Host) !JoinRoom {
	rows := query(tx, mut host, 'SELECT channel_id FROM rooms WHERE id = $1 LIMIT 1', [number(work.room_id)])!
	if rows.rooms.len == 0 { return error('no such room') }
	if rows.rooms[0].channel_id != none { return error('tried to join channel call directly') }
	index := get_next_participant_index_internal(work.room_id, tx, mut host)!
	if accept_invitation(work.room_id, work.user_id, work.connection, index, tx, mut host)! == 0 {
		return error('room does not exist or was already joined')
	}
	return JoinRoom{ room: get_room(work.room_id, tx, mut host)! }
}

pub fn join_channel_room_internal(room_id i64, user i64, connection ConnectionId, role Role, tx &Transaction, mut host Host) !JoinRoom {
	index := get_next_participant_index_internal(room_id, tx, mut host)!
	if accept_invitation(room_id, user, connection, index, tx, mut host)! == 0 {
		query(tx, mut host, 'INSERT INTO room_participants (room_id,user_id,answering_connection_id,answering_connection_server_id,answering_connection_lost,calling_user_id,calling_connection_id,calling_connection_server_id,participant_index,role) VALUES ($1,$2,$3,$4,FALSE,$2,$3,$4,$5,$6)', [
			number(room_id),
			number(user),
			number(i32(connection.id)),
			number(i32(connection.owner_id)),
			number(index),
			SqlValue(role.str()),
		])!
	}
	joined := get_channel_room(room_id, tx, mut host)!
	if joined.channel == none { return error('no channel for room') }
	return joined
}

fn update_location(work &Work, tx &Transaction, mut host Host) !Room {
	location := work.location or { return error('invalid location') }
	rows := query(tx, mut host, 'UPDATE room_participants SET location_kind = $1, location_project_id = $2 WHERE room_id = $3 AND answering_connection_id = $4 AND answering_connection_server_id = $5', [
		number(int(location.kind)),
		optional_number(if location.kind == .shared_project { location.project_id } else { none }),
		number(work.room_id),
		number(i32(work.connection.id)),
		number(i32(work.connection.owner_id)),
	])!
	if rows.affected != 1 { return error('could not update room participant location') }
	return get_room(work.room_id, tx, mut host)
}

fn set_role(work &Work, tx &Transaction, mut host Host) !Room {
	admins := query(tx, mut host, 'SELECT * FROM room_participants WHERE room_id = $1 AND user_id = $2 AND role = $3 LIMIT 1', [
		number(work.room_id),
		number(work.other_user_id),
		SqlValue('admin'),
	])!
	if admins.participants.len == 0 { return error('only admins can set participant role') }
	if host.requires_cla(work.role) {
		check_user_has_signed_cla(work.user_id, work.room_id, tx, mut host)!
	}
	rows := query(tx, mut host, 'UPDATE room_participants SET role = $1 WHERE room_id = $2 AND user_id = $3', [
		SqlValue(work.role.str()),
		number(work.room_id),
		number(work.user_id),
	])!
	if rows.affected != 1 { return error('could not update room participant role') }
	return get_room(work.room_id, tx, mut host)
}

pub fn check_user_has_signed_cla(user i64, room_id i64, tx &Transaction, mut host Host) ! {
	room := room_row(room_id, tx, mut host)!
	if channel_id := room.channel_id {
		channels := query(tx, mut host, 'SELECT * FROM channels WHERE id = $1 LIMIT 1', [number(channel_id)])!
		if channels.channels.len > 0 {
			channel := channels.channels[0]
			mut required := channel.requires_cla
			if !required {
				rows := query(tx, mut host, 'SELECT COUNT(*) FROM channels WHERE id IN (' + predicate_ids(&channel.ancestors, 1) + ') AND requires_zed_cla = TRUE', numbers(&channel.ancestors))!
				required = rows.count > 0
			}
			if required {
				contributors := query(tx, mut host, 'SELECT COUNT(*) FROM contributors WHERE user_id = $1', [number(user)])!
				if contributors.count == 0 { return error('user has not signed the Zed CLA') }
			}
		}
	}
}

pub fn room_connection_lost(connection ConnectionId, tx &Transaction, mut host Host) ! {
	rows := query(tx, mut host, 'SELECT * FROM room_participants WHERE answering_connection_id = $1 AND answering_connection_server_id = $2 LIMIT 1', [
		number(i32(connection.id)),
		number(i32(connection.owner_id)),
	])!
	if rows.participants.len > 0 {
		query(tx, mut host, 'UPDATE room_participants SET answering_connection_lost = TRUE WHERE id = $1', [number(rows.participants[0].id)])!
	}
}

fn connection_ids(room_id i64, connection ConnectionId, tx &Transaction, mut host Host) ![]ConnectionId {
	rows := query(tx, mut host, 'SELECT * FROM room_participants WHERE room_id = $1', [number(room_id)])!
	mut result := []ConnectionId{}
	mut present := false
	for row in rows.participants {
		if peer := row.answering_connection() {
			if peer == connection {
				present = true
			} else if peer !in result {
				result << peer
			}
		}
	}
	if !present { return error('not a room participant') }
	return result
}
