// SPDX-License-Identifier: GPL-3.0-or-later
module dbbuffers

import modules.collaboration.dbchannels

pub fn update_channel_buffer_in_transaction(channel_id i64, user_id i64, operations &[]Operation, tx &dbchannels.Transaction, mut host Host) !UpdatedBuffer {
	channel := host.channel(channel_id, tx)!
	mut requires_write := false
	for op in operations { if op.kind !in [.absent, .update_selections] { requires_write = true } }
	if requires_write {
		host.check_member(&channel, user_id, tx)!
	} else {
		host.check_participant(&channel, user_id, tx)!
	}
	buffer := get_channel_buffer(channel_id, tx, mut host)!
	format := get_buffer_operation_serialization_version(buffer.id, buffer.epoch, tx, mut host)!
	mut stored := []OperationRow{}
	for operation in operations {
		if row := operation_to_storage(operation, buffer, format, mut host) { stored << row }
	}
	mut maximum := []ClockEntry{}
	if stored.len > 0 {
		mut max_index := 0
		for index, row in stored {
			if row.lamport_timestamp > stored[max_index].lamport_timestamp || (row.lamport_timestamp == stored[max_index].lamport_timestamp && row.replica_id >= stored[max_index].replica_id) {
				max_index = index
			}
		}
		max_replica := stored[max_index].replica_id
		max_timestamp := stored[max_index].lamport_timestamp
		maximum << ClockEntry{ replica_id: u32(max_replica), timestamp: u32(max_timestamp) }
		// get current channel participants and save the max operation above
		save_max_operation(user_id, buffer.id, buffer.epoch, max_replica, max_timestamp, tx, mut host)!
		mut tuples := []string{}
		mut params := []SqlValue{}
		for index, row in stored {
			start := index * 5 + 1
			tuples << '(' + '$${start}, $${start + 1}, $${start + 2}, $${start + 3}, $${start + 4}' + ')'
			params << [SqlValue(row.buffer_id), SqlValue(i64(row.epoch)),
				SqlValue(i64(row.lamport_timestamp)), SqlValue(i64(row.replica_id)),
				SqlValue(row.value.clone())]
		}
		host.query(tx, Query{ sql: 'INSERT INTO buffer_operations (buffer_id, epoch, lamport_timestamp, replica_id, value) VALUES ' + tuples.join(', ') + ' ON CONFLICT (buffer_id, epoch, lamport_timestamp, replica_id) DO NOTHING', parameters: params })!
	}
	rows := host.query(tx, Query{ sql: 'SELECT * FROM channel_buffer_collaborators WHERE channel_id = $1', parameters: [SqlValue(channel_id)] })!
	mut connections := []ConnectionId{}
	for row in rows.collaborators {
		connection := row.connection()
		if connection !in connections { connections << connection }
	}
	return UpdatedBuffer{ connections: connections, epoch: buffer.epoch, version: maximum }
}

pub fn save_max_operation(user_id i64, buffer_id i64, epoch int, replica_id int, timestamp int, tx &dbchannels.Transaction, mut host Host) ! {
	host.query(tx, Query{
		sql:        'UPDATE buffers SET latest_operation_epoch = $1, latest_operation_replica_id = $2, latest_operation_lamport_timestamp = $3 WHERE id = $4'
		parameters: [
			SqlValue(i64(epoch)),
			SqlValue(i64(replica_id)),
			SqlValue(i64(timestamp)),
			SqlValue(buffer_id),
		]
	})!
	host.query(tx, Query{
		sql:        'INSERT INTO observed_buffer_edits (user_id, buffer_id, epoch, replica_id, lamport_timestamp) VALUES ($1, $2, $3, $4, $5) ON CONFLICT (user_id, buffer_id) DO UPDATE SET epoch = excluded.epoch, replica_id = excluded.replica_id, lamport_timestamp = excluded.lamport_timestamp WHERE observed_buffer_edits.epoch < excluded.epoch OR (observed_buffer_edits.epoch = excluded.epoch AND (observed_buffer_edits.lamport_timestamp < excluded.lamport_timestamp OR (observed_buffer_edits.lamport_timestamp = excluded.lamport_timestamp AND observed_buffer_edits.replica_id < excluded.replica_id)))'
		parameters: [
			SqlValue(user_id),
			SqlValue(buffer_id),
			SqlValue(i64(epoch)),
			SqlValue(i64(replica_id)),
			SqlValue(i64(timestamp)),
		]
	})!
}

pub fn get_buffer_operation_serialization_version(buffer_id i64, epoch int, tx &dbchannels.Transaction, mut host Host) !int {
	rows := host.query(tx, Query{
		sql:        'SELECT operation_serialization_version FROM buffer_snapshots WHERE buffer_id = $1 AND epoch = $2 LIMIT 1'
		parameters: [
			SqlValue(buffer_id),
			SqlValue(i64(epoch)),
		]
	})!
	if rows.ids.len == 0 { return error('missing buffer snapshot') }
	return int(rows.ids[0])
}

pub fn get_channel_buffer(channel_id i64, tx &dbchannels.Transaction, mut host Host) !Buffer {
	rows := host.query(tx, Query{ sql: 'SELECT * FROM buffers WHERE channel_id = $1 LIMIT 1', parameters: [SqlValue(channel_id)] })!
	if rows.buffers.len == 0 { return error('no such buffer') }
	return rows.buffers[0]
}

pub fn get_buffer_state(buffer Buffer, tx &dbchannels.Transaction, mut host Host) !BufferState {
	mut base := ''
	mut format := serialization_version
	if buffer.epoch > 0 {
		rows := host.query(tx, Query{
			sql:        'SELECT * FROM buffer_snapshots WHERE buffer_id = $1 AND epoch = $2 LIMIT 1'
			parameters: [
				SqlValue(buffer.id),
				SqlValue(i64(buffer.epoch)),
			]
		})!
		if rows.snapshots.len == 0 { return error('no such snapshot') }
		base = rows.snapshots[0].text.clone()
		format = rows.snapshots[0].operation_serialization_version
	}
	rows := host.query(tx, Query{
		sql:        'SELECT * FROM buffer_operations WHERE buffer_id = $1 AND epoch = $2 ORDER BY lamport_timestamp ASC, replica_id ASC'
		parameters: [
			SqlValue(buffer.id),
			SqlValue(i64(buffer.epoch)),
		]
	})!
	mut operations := []Operation{}
	mut last := ?OperationRow(none)
	for row in rows.operations {
		last = OperationRow{ buffer_id: row.buffer_id, epoch: row.epoch, lamport_timestamp: row.lamport_timestamp, replica_id: row.replica_id }
		operations << operation_from_storage(row.clone(), format, mut host)!
	}
	return BufferState{ base_text: base, operations: operations, max_operation: last }
}

pub fn snapshot_channel_buffer(channel_id i64, tx &dbchannels.Transaction, mut host Host) ! {
	buffer := get_channel_buffer(channel_id, tx, mut host)!
	state := get_buffer_state(buffer, tx, mut host)!
	if state.operations.len == 0 { return }
	mut operations := []TextOperation{}
	for op in state.operations {
		if operation := operation_from_wire(op.clone()) { operations << operation }
	}
	base := host.apply_text_operations(state.base_text.clone(), operations)!
	epoch := buffer.epoch + 1
	host.query(tx, Query{
		sql:        'INSERT INTO buffer_snapshots (buffer_id, epoch, text, operation_serialization_version) VALUES ($1, $2, $3, $4)'
		parameters: [
			SqlValue(buffer.id),
			SqlValue(i64(epoch)),
			SqlValue(base),
			SqlValue(i64(serialization_version)),
		]
	})!
	host.query(tx, Query{
		sql:        'UPDATE buffers SET epoch = $1 WHERE id = $2'
		parameters: [
			SqlValue(i64(epoch)),
			SqlValue(buffer.id),
		]
	})!
}

pub fn observe_buffer_version_in_transaction(buffer_id i64, user_id i64, epoch int, version &[]ClockEntry, tx &dbchannels.Transaction, mut host Host) ! {
	// For now, combine concurrent operations.
	if version.len == 0 { return }
	mut maximum := version[0]
	for entry in version { if entry.timestamp >= maximum.timestamp { maximum = entry } }
	save_max_operation(user_id, buffer_id, epoch, int(maximum.replica_id), int(maximum.timestamp), tx, mut host)!
}

pub fn observed_channel_buffer_changes(channels_by_buffer &map[i64]i64, user_id i64, tx &dbchannels.Transaction, mut host Host) ![]ChannelVersion {
	ids := channels_by_buffer.keys()
	mut params := [SqlValue(user_id)]
	params << id_parameters(&ids)
	rows := host.query(tx, Query{ sql: 'SELECT * FROM observed_buffer_edits WHERE user_id = $1 AND buffer_id IN (' + placeholders(&ids, 2) + ')', parameters: params })!
	mut result := []ChannelVersion{}
	for op in rows.observed {
		if channel_id := channels_by_buffer[op.buffer_id] {
			result << ChannelVersion{ channel_id: u64(channel_id), epoch: u64(op.epoch), version: [ClockEntry{ replica_id: u32(op.replica_id), timestamp: u32(op.lamport_timestamp) }] }
		}
	}
	return result
}
