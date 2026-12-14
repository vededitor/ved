// SPDX-License-Identifier: GPL-3.0-or-later
module dbrooms

pub fn build_incoming_call(room &Room, called_user i64) ?IncomingCall {
	mut pending_index := -1
	for i, pending in room.pending_participants {
		if pending.user_id == called_user {
			pending_index = i
			break
		}
	}
	if pending_index < 0 { return none }
	pending := room.pending_participants[pending_index]
	mut user_ids := []i64{}
	mut initial := ?ParticipantProject(none)
	for participant in room.participants {
		user_ids << participant.user_id
		if project_id := pending.initial_project_id {
			for project in participant.projects {
				if project.id == project_id && initial == none { initial = project.clone() }
			}
		}
	}
	return IncomingCall{room.id, pending.calling_user_id, user_ids, initial}
}

pub fn get_room(room_id i64, tx &Transaction, mut host Host) !Room {
	joined := get_channel_room(room_id, tx, mut host)!
	return joined.room
}

pub fn get_channel_room(room_id i64, tx &Transaction, mut host Host) !JoinRoom {
	room := room_row(room_id, tx, mut host)!
	rows := query(tx, mut host, 'SELECT * FROM room_participants WHERE room_id = $1', [number(room_id)])!
	mut participants := []Participant{}
	mut pending := []PendingParticipant{}
	for row in rows.participants {
		if connection := row.answering_connection() {
			if index := row.participant_index {
				mut location := Location{ kind: .external }
				if kind := row.location_kind {
					if kind == 0 {
						if id := row.location_project_id {
							location = Location{.shared_project, id}
						}
					} else if kind == 1 {
						location = Location{ kind: .unshared_project }
					}
				}
				participant := Participant{ user_id: row.user_id, peer_id: connection, participant_index: index, role: row.role or { Role.member }, location: location }
				mut duplicate := -1
				for i, p in participants {
					if p.peer_id == connection {
						duplicate = i
						break
					}
				}
				if duplicate >= 0 {
					participants[duplicate] = participant
				} else {
					participants << participant
				}
				continue
			}
		}
		pending << PendingParticipant{row.user_id, row.calling_user_id, row.initial_project_id}
	}
	projects := query(tx, mut host, 'SELECT * FROM projects WHERE room_id = $1', [number(room_id)])!
	for project in projects.projects {
		connection := project.host_connection()!
		trees := query(tx, mut host, 'SELECT * FROM worktrees WHERE project_id = $1', [number(project.id)])!
		for i in 0 .. participants.len {
			if participants[i].peer_id == connection {
				mut roots := []string{}
				for tree in trees.worktrees { if tree.visible { roots << tree.root_name.clone() } }
				participants[i].projects << ParticipantProject{project.id, roots}
				break
			}
		}
	}
	followers := query(tx, mut host, 'SELECT * FROM followers WHERE room_id = $1', [number(room_id)])!
	mut channel := ?Channel(none)
	if id := room.channel_id {
		channels := query(tx, mut host, 'SELECT * FROM channels WHERE id = $1 LIMIT 1', [number(id)])!
		if channels.channels.len == 0 { return error('no such channel') }
		channel = channels.channels[0].clone()
	}
	return JoinRoom{Room{room.id, room.livekit_room.clone(), participants, pending, followers.followers.clone()}, channel}
}

fn leave(connection ConnectionId, tx &Transaction, mut host Host) !Outcome {
	rows := query(tx, mut host, 'SELECT * FROM room_participants WHERE answering_connection_id = $1 AND answering_connection_server_id = $2 LIMIT 1', [
		number(i32(connection.id)),
		number(i32(connection.owner_id)),
	])!
	if rows.participants.len == 0 { return Outcome(Empty{}) }
	leaving := rows.participants[0]
	room_id := leaving.room_id
	query(tx, mut host, 'DELETE FROM room_participants WHERE id = $1', [number(leaving.id)])!
	called := query(tx, mut host, 'SELECT * FROM room_participants WHERE calling_user_id = $1 AND answering_connection_id IS NULL', [number(leaving.user_id)])!
	mut called_ids := []i64{}
	mut canceled := []i64{}
	for row in called.participants {
		called_ids << row.id
		canceled << row.user_id
	}
	query(tx, mut host, 'DELETE FROM room_participants WHERE id IN (' + predicate_ids(&called_ids, 1) + ')', numbers(&called_ids))!
	own := query(tx, mut host, 'SELECT * FROM project_collaborators WHERE connection_id = $1 AND connection_server_id = $2', [
		number(i32(connection.id)),
		number(i32(connection.owner_id)),
	])!
	mut project_ids := []i64{}
	for collaborator in own.collaborators { project_ids << collaborator.project_id }
	all := query(tx, mut host, 'SELECT * FROM project_collaborators WHERE project_id IN (' + predicate_ids(&project_ids, 1) + ')', numbers(&project_ids))!
	mut projects := []LeftProject{}
	for collaborator in all.collaborators {
		mut index := -1
		for i, p in projects {
			if p.id == collaborator.project_id {
				index = i
				break
			}
		}
		if index < 0 {
			index = projects.len
			projects << LeftProject{ id: collaborator.project_id }
		}
		peer := collaborator.connection()
		if peer != connection { projects[index].connection_ids << peer }
		if collaborator.is_host && peer == connection { projects[index].should_unshare = true }
	}
	query(tx, mut host, 'DELETE FROM project_collaborators WHERE connection_id = $1 AND connection_server_id = $2', [
		number(i32(connection.id)),
		number(i32(connection.owner_id)),
	])!
	query(tx, mut host, 'DELETE FROM followers WHERE follower_connection_id = $1', [number(i32(connection.id))])!
	query(tx, mut host, 'DELETE FROM projects WHERE room_id = $1 AND host_connection_id = $2 AND host_connection_server_id = $3', [
		number(room_id),
		number(i32(connection.id)),
		number(i32(connection.owner_id)),
	])!
	joined := get_channel_room(room_id, tx, mut host)!
	mut deleted := false
	if joined.room.participants.len == 0 {
		removed := query(tx, mut host, 'DELETE FROM rooms WHERE id = $1', [number(room_id)])!
		deleted = removed.affected > 0
		host.remove_room_cache(room_id)
	}
	return Outcome(LeftRoom{joined.room, joined.channel, projects, canceled, deleted})
}
