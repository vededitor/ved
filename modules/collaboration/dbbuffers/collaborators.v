// SPDX-License-Identifier: GPL-3.0-or-later
module dbbuffers

import modules.collaboration.dbchannels

/// Open a channel buffer. Returns the current contents, and adds you to the list of people
/// to notify on changes.
pub fn join_channel_buffer_in_transaction(channel_id i64, user_id i64, connection ConnectionId, tx &dbchannels.Transaction, mut host Host) !JoinedBuffer {
	channel := host.channel(channel_id, tx)!
	host.check_participant(&channel, user_id, tx)!
	rows := host.query(tx, Query{ sql: 'SELECT * FROM buffers WHERE channel_id = $1 LIMIT 1', parameters: [SqlValue(channel_id)] })!
	mut buffer := Buffer{}
	if rows.buffers.len > 0 {
		buffer = rows.buffers[0]
	} else {
		inserted := host.query(tx, Query{ sql: 'INSERT INTO buffers (channel_id) VALUES ($1) RETURNING *', parameters: [SqlValue(channel_id)] })!
		if inserted.buffers.len == 0 { return error('buffer insert returned no row') }
		buffer = inserted.buffers[0]
		host.query(tx, Query{
			sql:        'INSERT INTO buffer_snapshots (buffer_id, epoch, text, operation_serialization_version) VALUES ($1, 0, $2, $3)'
			parameters: [
				SqlValue(buffer.id),
				SqlValue(''),
				SqlValue(i64(serialization_version)),
			]
		})!
	}
	// Join the collaborators
	existing := host.query(tx, Query{ sql: 'SELECT * FROM channel_buffer_collaborators WHERE channel_id = $1', parameters: [SqlValue(channel_id)] })!
	mut collaborators := existing.collaborators.clone()
	mut used := map[int]bool{}
	for row in collaborators { used[row.replica_id] = true }
	mut replica_id := first_collaborator_replica
	for used[replica_id] { replica_id++ }
	inserted := host.query(tx, Query{
		sql:        'INSERT INTO channel_buffer_collaborators (channel_id, connection_id, connection_server_id, user_id, replica_id) VALUES ($1, $2, $3, $4, $5) RETURNING *'
		parameters: [
			SqlValue(channel_id),
			SqlValue(i64(int(connection.id))),
			SqlValue(i64(int(connection.owner_id))),
			SqlValue(user_id),
			SqlValue(i64(replica_id)),
		]
	})!
	if inserted.collaborators.len == 0 { return error('collaborator insert returned no row') }
	collaborators << inserted.collaborators[0]
	state := get_buffer_state(buffer, tx, mut host)!
	// Save the last observed operation
	if op := state.max_operation {
		host.query(tx, Query{
			sql:        'INSERT INTO observed_buffer_edits (user_id, buffer_id, epoch, lamport_timestamp, replica_id) VALUES ($1, $2, $3, $4, $5) ON CONFLICT (user_id, buffer_id) DO UPDATE SET epoch = excluded.epoch, lamport_timestamp = excluded.lamport_timestamp'
			parameters: [
				SqlValue(user_id),
				SqlValue(buffer.id),
				SqlValue(i64(op.epoch)),
				SqlValue(i64(op.lamport_timestamp)),
				SqlValue(i64(op.replica_id)),
			]
		})!
	}
	mut wire := []Collaborator{}
	for row in collaborators { wire << row.to_wire() }
	return JoinedBuffer{ buffer_id: u64(buffer.id), replica_id: u32(replica_id), base_text: state.base_text.clone(), operations: state.operations.clone(), epoch: u64(buffer.epoch), collaborators: wire }
}

/// Rejoin a channel buffer (after a connection interruption)
pub fn rejoin_channel_buffers_in_transaction(buffers &[]ChannelVersion, user_id i64, connection ConnectionId, tx &dbchannels.Transaction, mut host Host) ![]RejoinedBuffer {
	mut results := []RejoinedBuffer{}
	for client in buffers {
		channel := host.channel(i64(client.channel_id), tx)!
		host.check_participant(&channel, user_id, tx) or {
			host.log('user is not a member of channel')
			continue
		}
		buffer := get_channel_buffer(channel.id, tx, mut host)!
		rows := host.query(tx, Query{ sql: 'SELECT * FROM channel_buffer_collaborators WHERE channel_id = $1', parameters: [SqlValue(channel.id)] })!
		mut collaborators := rows.collaborators.clone()
		// If the buffer epoch hasn't changed since the client lost
		// connection, then the client's buffer can be synchronized with
		// the server's buffer.
		if u64(buffer.epoch) != client.epoch {
			host.log("can't rejoin buffer, epoch has changed")
			continue
		}
		// Find the collaborator record for this user's previous lost
		// connection. Update it with the new connection id.
		mut own_index := -1
		for index, row in collaborators {
			if row.user_id == user_id {
				own_index = index
				break
			}
		}
		if own_index < 0 {
			host.log("can't rejoin buffer, no previous collaborator found")
			continue
		}
		old_connection := collaborators[own_index].connection()
		updated := host.query(tx, Query{
			sql:        'UPDATE channel_buffer_collaborators SET connection_id = $1, connection_server_id = $2, connection_lost = FALSE WHERE id = $3 RETURNING *'
			parameters: [
				SqlValue(i64(int(connection.id))),
				SqlValue(i64(int(connection.owner_id))),
				SqlValue(collaborators[own_index].id),
			]
		})!
		if updated.collaborators.len == 0 { return error('collaborator update returned no row') }
		collaborators[own_index] = updated.collaborators[0]
		client_version := version_from_wire(&client.version)
		format := get_buffer_operation_serialization_version(buffer.id, buffer.epoch, tx, mut host)!
		operations := host.query(tx, Query{
			sql:        'SELECT * FROM buffer_operations WHERE buffer_id = $1 AND epoch = $2'
			parameters: [
				SqlValue(buffer.id),
				SqlValue(i64(buffer.epoch)),
			]
		})!
		// Find the server's version vector and any operations
		// that the client has not seen.
		mut server_version := GlobalVersion{}
		mut unseen := []Operation{}
		for row in operations.operations {
			server_version.observe(u16(row.replica_id), u32(row.lamport_timestamp))
			if !client_version.observed(u16(row.replica_id), u32(row.lamport_timestamp)) {
				unseen << operation_from_storage(row.clone(), format, mut host)!
			}
		}
		mut wire := []Collaborator{}
		for row in collaborators { wire << row.to_wire() }
		results << RejoinedBuffer{ old_connection_id: old_connection, channel_id: client.channel_id, version: version_to_wire(&server_version), operations: unseen, collaborators: wire }
	}
	return results
}

/// Clear out any buffer collaborators who are no longer collaborating.
pub fn clear_stale_channel_buffer_collaborators_in_transaction(channel_id i64, server_id i64, tx &dbchannels.Transaction, mut host Host) !RefreshedBuffer {
	rows := host.query(tx, Query{ sql: 'SELECT * FROM channel_buffer_collaborators WHERE channel_id = $1', parameters: [SqlValue(channel_id)] })!
	mut connections := []ConnectionId{}
	mut collaborators := []Collaborator{}
	mut removed := []i64{}
	for row in rows.collaborators {
		if !row.connection_lost && i64(row.connection_server_id) == server_id {
			connections << row.connection()
			collaborators << row.to_wire()
		} else {
			removed << row.id
		}
	}
	host.query(tx, Query{ sql: 'DELETE FROM channel_buffer_collaborators WHERE id IN (' + placeholders(&removed, 1) + ')', parameters: id_parameters(&removed) })!
	return RefreshedBuffer{ connection_ids: connections, collaborators: collaborators }
}

/// Close the channel buffer, and stop receiving updates for it.
pub fn channel_buffer_connection_lost(connection ConnectionId, tx &dbchannels.Transaction, mut host Host) ! {
	host.query(tx, Query{
		sql:        'UPDATE channel_buffer_collaborators SET connection_lost = TRUE WHERE connection_id = $1 AND connection_server_id = $2'
		parameters: [
			SqlValue(i64(int(connection.id))),
			SqlValue(i64(int(connection.owner_id))),
		]
	})!
}

/// Close all open channel buffers
pub fn leave_channel_buffers_in_transaction(connection ConnectionId, tx &dbchannels.Transaction, mut host Host) ![]LeftChannelBuffer {
	// The source query deliberately filters connection_id alone; removal checks both identifiers.
	rows := host.query(tx, Query{ sql: 'SELECT channel_id FROM channel_buffer_collaborators WHERE connection_id = $1', parameters: [SqlValue(i64(int(connection.id)))] })!
	mut result := []LeftChannelBuffer{}
	for channel_id in rows.ids {
		result << leave_channel_buffer_internal(channel_id, connection, tx, mut host)!
	}
	return result
}

/// Close the channel buffer, and stop receiving updates for it.
pub fn leave_channel_buffer_internal(channel_id i64, connection ConnectionId, tx &dbchannels.Transaction, mut host Host) !LeftChannelBuffer {
	deleted := host.query(tx, Query{
		sql:        'DELETE FROM channel_buffer_collaborators WHERE channel_id = $1 AND connection_id = $2 AND connection_server_id = $3'
		parameters: [
			SqlValue(channel_id),
			SqlValue(i64(int(connection.id))),
			SqlValue(i64(int(connection.owner_id))),
		]
	})!
	if deleted.affected == 0 { return error('not a collaborator on this project') }
	rows := host.query(tx, Query{ sql: 'SELECT * FROM channel_buffer_collaborators WHERE channel_id = $1', parameters: [SqlValue(channel_id)] })!
	mut connections := []ConnectionId{}
	mut collaborators := []Collaborator{}
	for row in rows.collaborators {
		connections << row.connection()
		collaborators << row.to_wire()
	}
	if collaborators.len == 0 { snapshot_channel_buffer(channel_id, tx, mut host)! }
	return LeftChannelBuffer{ channel_id: channel_id, collaborators: collaborators, connections: connections }
}

pub fn get_channel_buffer_collaborators_internal(channel_id i64, tx &dbchannels.Transaction, mut host Host) ![]i64 {
	rows := host.query(tx, Query{ sql: 'SELECT user_id FROM channel_buffer_collaborators WHERE channel_id = $1', parameters: [SqlValue(channel_id)] })!
	return rows.ids.clone()
}
