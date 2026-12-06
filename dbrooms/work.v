// SPDX-License-Identifier: GPL-3.0-or-later
module dbrooms

pub enum WorkKind {
	clear_stale
	incoming
	create
	call
	call_failed
	decline
	cancel
	join
	stale_connection
	channel_id
	rejoin
	leave
	location
	role
	connection_lost
	connection_ids
}

pub struct Work implements Drop {
pub mut:
	database           Database
	kind               WorkKind
	room_id            i64
	user_id            i64
	other_user_id      i64
	connection         ConnectionId
	server_id          i32
	text               string
	initial_project_id ?i64
	expected_room_id   ?i64
	rejoin             RejoinRoom
	location           ?Location
	role               Role
}

pub fn (db &Database) clear_stale_room_participants(room_id i64, new_server_id i32) Work {
	return Work{ database: db.clone(), kind: .clear_stale, room_id: room_id, server_id: new_server_id }
}

pub fn (db &Database) incoming_call_for_user(user_id i64) Work {
	return Work{ database: db.clone(), kind: .incoming, user_id: user_id }
}

pub fn (db &Database) create_room(user_id i64, connection ConnectionId, livekit_room &string) Work {
	return Work{ database: db.clone(), kind: .create, user_id: user_id, connection: connection, text: livekit_room.clone() }
}

pub fn (db &Database) call(room_id i64, calling_user_id i64, calling_connection ConnectionId, called_user_id i64, initial_project_id ?i64) Work {
	return Work{ database: db.clone(), kind: .call, room_id: room_id, user_id: calling_user_id, other_user_id: called_user_id, connection: calling_connection, initial_project_id: initial_project_id }
}

pub fn (db &Database) call_failed(room_id i64, called_user_id i64) Work {
	return Work{ database: db.clone(), kind: .call_failed, room_id: room_id, user_id: called_user_id }
}

pub fn (db &Database) decline_call(expected_room_id ?i64, user_id i64) Work {
	return Work{ database: db.clone(), kind: .decline, user_id: user_id, expected_room_id: expected_room_id }
}

pub fn (db &Database) cancel_call(room_id i64, calling_connection ConnectionId, called_user_id i64) Work {
	return Work{ database: db.clone(), kind: .cancel, room_id: room_id, connection: calling_connection, user_id: called_user_id }
}

pub fn (db &Database) join_room(room_id i64, user_id i64, connection ConnectionId) Work {
	return Work{ database: db.clone(), kind: .join, room_id: room_id, user_id: user_id, connection: connection }
}

pub fn (db &Database) stale_room_connection(user_id i64) Work {
	return Work{ database: db.clone(), kind: .stale_connection, user_id: user_id }
}

pub fn (db &Database) channel_id_for_room(room_id i64) Work {
	return Work{ database: db.clone(), kind: .channel_id, room_id: room_id }
}

pub fn (db &Database) rejoin_room(request RejoinRoom, user_id i64, connection ConnectionId) Work {
	return Work{ database: db.clone(), kind: .rejoin, room_id: request.id, user_id: user_id, connection: connection, rejoin: request }
}

pub fn (db &Database) leave_room(connection ConnectionId) Work {
	return Work{ database: db.clone(), kind: .leave, connection: connection }
}

pub fn (db &Database) update_room_participant_location(room_id i64, connection ConnectionId, location ?Location) Work {
	return Work{ database: db.clone(), kind: .location, room_id: room_id, connection: connection, location: location }
}

pub fn (db &Database) set_room_participant_role(admin_id i64, room_id i64, user_id i64, role Role) Work {
	return Work{ database: db.clone(), kind: .role, room_id: room_id, user_id: user_id, other_user_id: admin_id, role: role }
}

pub fn (db &Database) connection_lost(connection ConnectionId) Work {
	return Work{ database: db.clone(), kind: .connection_lost, connection: connection }
}

pub fn (db &Database) room_connection_ids(room_id i64, connection_id ConnectionId) Work {
	return Work{ database: db.clone(), kind: .connection_ids, room_id: room_id, connection: connection_id }
}

// An executor moves this continuation into its queue. Dropping an unpolled Work
// releases its database lease and owned request; run consumes it once.
pub fn (input Work) run(mut host Host) !TransactionGuard {
	mut work := input
	defer { work.drop() }
	scoped := work.kind in [.clear_stale, .call, .call_failed, .cancel, .join, .rejoin, .location,
		.role, .connection_ids]
	mut tx := host.begin(&work.database, if scoped { ?i64(work.room_id) } else { none }, work.kind in [
		.leave,
		.decline,
	])!
	defer { tx.drop() }
	value := run_work(&work, &tx, mut host)!
	host.commit(&tx)!
	tx.committed = true
	mut locks := []LockHandle{}
	has_optional_room := match value {
		OptionalRoom { value.value != none }
		LeftRoom { true }
		else { false }
	}
	if scoped || has_optional_room {
		for i in 0 .. tx.locks.len { locks << tx.locks[i].clone() }
	}
	return TransactionGuard{ value: value, locks: locks }
}

fn run_work(work &Work, tx &Transaction, mut host Host) !Outcome {
	return match work.kind {
		.clear_stale { Outcome(clear_stale(work.room_id, work.server_id, tx, mut host)!) }
		.incoming {
			rows := query(tx, mut host, 'SELECT * FROM room_participants WHERE user_id = $1 AND answering_connection_id IS NULL LIMIT 1', [number(work.user_id)])!
			mut incoming := ?IncomingCall(none)
			if rows.participants.len > 0 {
				room := get_room(rows.participants[0].room_id, tx, mut host)!
				incoming = build_incoming_call(&room, work.user_id)
			}
			Outcome(OptionalCall{incoming})
		}
		.create { Outcome(create(work.user_id, work.connection, &work.text, tx, mut host)!) }
		.call { Outcome(make_call(work, tx, mut host)!) }
		.call_failed {
			query(tx, mut host, 'DELETE FROM room_participants WHERE room_id = $1 AND user_id = $2', [
				number(work.room_id),
				number(work.user_id),
			])!
			Outcome(get_room(work.room_id, tx, mut host)!)
		}
		.decline { Outcome(decline(work.expected_room_id, work.user_id, tx, mut host)!) }
		.cancel { Outcome(cancel(work, tx, mut host)!) }
		.join { Outcome(join(work, tx, mut host)!) }
		.stale_connection {
			rows := query(tx, mut host, 'SELECT * FROM room_participants WHERE user_id = $1 LIMIT 1', [number(work.user_id)])!
			Outcome(OptionalConnection{if rows.participants.len > 0 {
				rows.participants[0].answering_connection()
			} else {
				none
			}})
		}
		.channel_id {
			rows := query(tx, mut host, 'SELECT * FROM rooms WHERE id = $1 LIMIT 1', [number(work.room_id)])!
			Outcome(OptionalChannelId{if rows.rooms.len > 0 {
				rows.rooms[0].channel_id
			} else {
				none
			}})
		}
		.rejoin { Outcome(rejoin(&work.rejoin, work.user_id, work.connection, tx, mut host)!) }
		.leave { leave(work.connection, tx, mut host)! }
		.location { Outcome(update_location(work, tx, mut host)!) }
		.role { Outcome(set_role(work, tx, mut host)!) }
		.connection_lost {
			room_connection_lost(work.connection, tx, mut host)!
			host.channel_buffer_connection_lost(work.connection, tx)!
			Outcome(Empty{})
		}
		.connection_ids { Outcome(connection_ids(work.room_id, work.connection, tx, mut host)!) }
	}
}

@[markused]
pub fn (mut work Work) drop() {
	work.database.drop()
	work.text = ''
	work.rejoin = RejoinRoom{}
}
