// vtest vflags: -ownership
module dbbuffers

import modules.collaboration.dbchannels

struct ScriptHost {
mut:
	responses          []Rows
	queries            []Query
	works              []Work
	encoded            []StoredOperation
	decoded            StoredOperation
	logs               []string
	index              int
	begun              int
	committed          int
	rolled_back        int
	member_checks      int
	participant_checks int
	deny               bool
	apply_count        int
	fail_query         int = -1
}

fn (mut h ScriptHost) schedule(work Work) dbchannels.Task {
	h.works << work
	return dbchannels.Task{ id: u64(h.works.len) }
}

fn (mut h ScriptHost) begin(database_id u64) !dbchannels.Transaction {
	h.begun++
	return dbchannels.Transaction{ id: database_id }
}

fn (mut h ScriptHost) commit(tx &dbchannels.Transaction) ! { h.committed++ }

fn (mut h ScriptHost) rollback(tx &dbchannels.Transaction) { h.rolled_back++ }

fn (mut h ScriptHost) query(tx &dbchannels.Transaction, query Query) !Rows {
	index := h.index
	h.index++
	h.queries << query
	if index == h.fail_query { return error('query failure') }
	if index >= h.responses.len { return error('unexpected query ${index}') }
	return h.responses[index].clone()
}

fn (mut h ScriptHost) channel(channel_id i64, tx &dbchannels.Transaction) !dbchannels.Channel {
	return dbchannels.Channel{ id: channel_id }
}

fn (mut h ScriptHost) check_participant(channel &dbchannels.Channel, user_id i64, tx &dbchannels.Transaction) ! {
	h.participant_checks++
	if h.deny { return error('Forbidden') }
}

fn (mut h ScriptHost) check_member(channel &dbchannels.Channel, user_id i64, tx &dbchannels.Transaction) ! {
	h.member_checks++
	if h.deny { return error('Forbidden') }
}

fn (mut h ScriptHost) encode_operation(operation &StoredOperation) []u8 {
	h.encoded << operation.clone()
	return [u8(h.encoded.len)]
}

fn (mut h ScriptHost) decode_operation(bytes &[]u8) !StoredOperation {
	if bytes.len == 0 { return error('invalid protobuf') }
	return h.decoded.clone()
}

fn (mut h ScriptHost) apply_text_operations(base string, operations []TextOperation) !string {
	h.apply_count = operations.len
	return base + ':applied'
}

fn (mut h ScriptHost) log(message string) { h.logs << message }

fn test_edit_and_undo_storage_mapping() {
	mut h := ScriptHost{}
	buffer := Buffer{ id: 7, epoch: 3 }
	op := Operation{ kind: .edit, replica_id: 9, lamport_timestamp: 12, version: [ClockEntry{ replica_id: 2, timestamp: 5 }], ranges: [Range{ start: 1, end: 4 }], new_text: ['abc'] }
	stored := operation_to_storage(&op, buffer, 1, mut h) or { panic('missing edit') }
	assert stored.buffer_id == 7 && stored.epoch == 3 && stored.replica_id == 9
	assert h.encoded[0].edit_texts == ['abc'] && !h.encoded[0].is_undo
	undo := Operation{ kind: .undo, replica_id: 9, counts: [UndoCount{ replica_id: 2, lamport_timestamp: 5, count: 3 }] }
	_ := operation_to_storage(&undo, buffer, 1, mut h) or { panic('missing undo') }
	assert h.encoded[1].is_undo && h.encoded[1].edit_texts.len == 0
	assert h.encoded[1].undo_counts[0].count == 3
	selection := Operation{ kind: .update_selections }
	assert operation_to_storage(&selection, buffer, 1, mut h) == none
}

fn test_storage_decode_preserves_timestamp_and_fields() {
	mut h := ScriptHost{ decoded: StoredOperation{ is_undo: true, version: [StoredClockEntry{ replica_id: 4, timestamp: 8 }], undo_counts: [UndoCount{ count: 2 }] } }
	result := operation_from_storage(OperationRow{ replica_id: 8, lamport_timestamp: 7, value: [u8(1)] }, 1, mut h)!
	assert result.kind == .undo && result.replica_id == 8 && result.lamport_timestamp == 7
	assert result.version[0].timestamp == 8 && result.counts[0].count == 2
	if _ := operation_from_storage(OperationRow{}, 1, mut h) {
		assert false
	} else {
		assert err.msg() == 'invalid protobuf'
	}
}

fn test_vector_clocks_merge_duplicate_components_and_truncate_replica() {
	wire := [ClockEntry{ replica_id: 65545, timestamp: 5 }, ClockEntry{ replica_id: 9, timestamp: 3 },
		ClockEntry{ replica_id: 2, timestamp: 7 }, ClockEntry{ replica_id: 3, timestamp: 0 }]
	version := version_from_wire(&wire)
	assert version.observed(9, 5) && !version.observed(9, 6)
	wire_again := version_to_wire(&version)
	assert wire_again.len == 10
	assert wire_again[2] == ClockEntry{ replica_id: 2, timestamp: 7 }
	assert wire_again[9] == ClockEntry{ replica_id: 9, timestamp: 5 }
	assert wire_again[0] == ClockEntry{ replica_id: 0, timestamp: 0 }
	storage := version_to_storage(&wire)
	assert version_from_storage(&storage) == wire
}

fn test_text_operation_owned_arcs_and_undo_overwrite() {
	edit := operation_from_wire(Operation{ kind: .edit, replica_id: 65544, new_text: ['hello'] }) or { panic('missing edit') }
	assert edit.replica_id == 8 && *edit.new_text[0].get() == 'hello'
	undo := operation_from_wire(Operation{
		kind:   .undo
		counts: [
			UndoCount{ replica_id: 8, lamport_timestamp: 3, count: 1 },
			UndoCount{ replica_id: 8, lamport_timestamp: 3, count: 2 },
		]
	}) or { panic('missing undo') }
	assert undo.counts[(u64(8) << 32) | 3] == 2
	assert operation_from_wire(Operation{ kind: .other }) == none
}

fn test_join_allocates_first_unused_replica_and_saves_last_observed() {
	mut h := ScriptHost{
		responses: [Rows{ buffers: [Buffer{ id: 4 }] },
			Rows{ collaborators: [CollaboratorRow{ replica_id: 8 }, CollaboratorRow{ replica_id: 10 }] },
			Rows{ collaborators: [CollaboratorRow{ replica_id: 9 }] },
			Rows{ operations: [OperationRow{ buffer_id: 4, replica_id: 8, lamport_timestamp: 6, value: [u8(1)] }] },
			Rows{}]
	}
	result := join_channel_buffer_in_transaction(2, 7, ConnectionId{ id: 3, owner_id: 4 }, &dbchannels.Transaction{}, mut h)!
	assert result.replica_id == 9 && result.collaborators.len == 3
	assert h.queries[2].parameters[4] == SqlValue(i64(9))
	assert h.queries[4].sql.ends_with('epoch = excluded.epoch, lamport_timestamp = excluded.lamport_timestamp')
}

fn test_join_creates_epoch_zero_snapshot() {
	mut h := ScriptHost{
		responses: [Rows{}, Rows{ buffers: [Buffer{ id: 3 }] }, Rows{}, Rows{},
			Rows{ collaborators: [CollaboratorRow{ replica_id: 8 }] }, Rows{}]
	}
	result := join_channel_buffer_in_transaction(2, 7, ConnectionId{}, &dbchannels.Transaction{}, mut h)!
	assert result.base_text == '' && result.epoch == 0
	assert h.queries[2].parameters == [SqlValue(i64(3)), SqlValue(''), SqlValue(i64(1))]
}

fn test_rejoin_epoch_mismatch_and_membership_failure_skip() {
	versions := [ChannelVersion{ channel_id: 2, epoch: 1 }]
	mut h := ScriptHost{ responses: [Rows{ buffers: [Buffer{ epoch: 2 }] }, Rows{}] }
	assert rejoin_channel_buffers_in_transaction(&versions, 7, ConnectionId{}, &dbchannels.Transaction{}, mut h)!.len == 0
	assert h.logs[0].contains('epoch has changed')
	mut denied := ScriptHost{ deny: true }
	assert rejoin_channel_buffers_in_transaction(&versions, 7, ConnectionId{}, &dbchannels.Transaction{}, mut denied)!.len == 0
	assert denied.queries.len == 0
}

fn test_rejoin_filters_observed_operations_and_updates_connection() {
	versions := [ChannelVersion{ channel_id: 2, epoch: 1, version: [ClockEntry{ replica_id: 8, timestamp: 3 }] }]
	mut h := ScriptHost{
		responses: [Rows{ buffers: [Buffer{ id: 3, epoch: 1 }] },
			Rows{ collaborators: [CollaboratorRow{ id: 4, user_id: 7, connection_id: 11, connection_server_id: 12 }] },
			Rows{ collaborators: [CollaboratorRow{ id: 4, user_id: 7, connection_id: 20, connection_server_id: 21 }] },
			Rows{ ids: [i64(1)] }, Rows{
				operations: [OperationRow{ replica_id: 8, lamport_timestamp: 3, value: [u8(1)] },
					OperationRow{ replica_id: 8, lamport_timestamp: 4, value: [u8(1)] }]
			}]
	}
	result := rejoin_channel_buffers_in_transaction(&versions, 7, ConnectionId{ id: 20, owner_id: 21 }, &dbchannels.Transaction{}, mut h)!
	assert result.len == 1 && result[0].operations.len == 1
	assert result[0].old_connection_id == ConnectionId{ id: 11, owner_id: 12 }
	assert result[0].version.len == 9
	assert result[0].version[8] == ClockEntry{ replica_id: 8, timestamp: 4 }
	assert result[0].collaborators[0].peer_id.id == 20
}

fn test_clear_stale_preserves_only_live_current_server() {
	mut h := ScriptHost{
		responses: [
			Rows{
				collaborators: [CollaboratorRow{ id: 1, connection_server_id: 4 },
					CollaboratorRow{ id: 2, connection_server_id: 4, connection_lost: true },
					CollaboratorRow{ id: 3, connection_server_id: 5 }]
			},
			Rows{},
		]
	}
	result := clear_stale_channel_buffer_collaborators_in_transaction(2, 4, &dbchannels.Transaction{}, mut h)!
	assert result.collaborators.len == 1
	assert h.queries[1].parameters == [SqlValue(i64(2)), SqlValue(i64(3))]
}

fn test_leave_rejects_noncollaborator_and_does_not_snapshot_active_buffer() {
	mut h := ScriptHost{ responses: [Rows{}] }
	if _ := leave_channel_buffer_internal(2, ConnectionId{}, &dbchannels.Transaction{}, mut h) {
		assert false
	} else {
		assert err.msg().contains('not a collaborator')
	}
	mut active := ScriptHost{
		responses: [Rows{ affected: 1 }, Rows{ collaborators: [CollaboratorRow{ user_id: 3 }] }]
	}
	result := leave_channel_buffer_internal(2, ConnectionId{}, &dbchannels.Transaction{}, mut active)!
	assert result.collaborators.len == 1 && active.queries.len == 2
}

fn test_read_only_updates_only_require_participant() {
	mut h := ScriptHost{ responses: [Rows{ buffers: [Buffer{}] }, Rows{ ids: [i64(1)] }, Rows{}] }
	ops := [Operation{ kind: .update_selections }]
	result := update_channel_buffer_in_transaction(2, 7, &ops, &dbchannels.Transaction{}, mut h)!
	assert result.version.len == 0 && h.participant_checks == 1 && h.member_checks == 0
	assert h.encoded.len == 0
}

fn test_write_updates_maximum_and_unique_connections() {
	mut h := ScriptHost{
		responses: [Rows{ buffers: [Buffer{ id: 4, epoch: 2 }] }, Rows{ ids: [i64(1)] }, Rows{},
			Rows{}, Rows{}, Rows{
				collaborators: [CollaboratorRow{ connection_id: 1 },
					CollaboratorRow{ connection_id: 1 }, CollaboratorRow{ connection_id: 2 }]
			}]
	}
	ops := [Operation{ kind: .edit, replica_id: 8, lamport_timestamp: 4 },
		Operation{ kind: .undo, replica_id: 9, lamport_timestamp: 4 }]
	result := update_channel_buffer_in_transaction(2, 7, &ops, &dbchannels.Transaction{}, mut h)!
	assert h.member_checks == 1 && result.connections.len == 2
	assert result.version == [ClockEntry{ replica_id: 9, timestamp: 4 }]
	assert h.queries[3].sql.contains('observed_buffer_edits.replica_id < excluded.replica_id')
	assert h.queries[4].sql.contains('($1, $2, $3, $4, $5), ($6, $7, $8, $9, $10)')
	assert h.queries[4].parameters.len == 10
}

fn test_snapshot_skips_empty_and_preserves_latest_metadata() {
	mut empty := ScriptHost{ responses: [Rows{ buffers: [Buffer{}] }, Rows{}] }
	snapshot_channel_buffer(1, &dbchannels.Transaction{}, mut empty)!
	assert empty.queries.len == 2
	mut h := ScriptHost{
		responses: [Rows{ buffers: [Buffer{ id: 3 }] },
			Rows{ operations: [OperationRow{ value: [u8(1)] }] }, Rows{}, Rows{}]
	}
	snapshot_channel_buffer(1, &dbchannels.Transaction{}, mut h)!
	assert h.apply_count == 1 && h.queries[2].parameters[1] == SqlValue(i64(1))
	assert h.queries[3].sql == 'UPDATE buffers SET epoch = $1 WHERE id = $2'
}

fn test_observation_empty_and_equal_timestamp_choose_last() {
	mut empty := ScriptHost{}
	observe_buffer_version_in_transaction(1, 2, 3, &[]ClockEntry{}, &dbchannels.Transaction{}, mut empty)!
	assert empty.queries.len == 0
	mut h := ScriptHost{ responses: [Rows{}, Rows{}] }
	version := [ClockEntry{ replica_id: 9, timestamp: 4 }, ClockEntry{ replica_id: 8, timestamp: 4 }]
	observe_buffer_version_in_transaction(1, 2, 3, &version, &dbchannels.Transaction{}, mut h)!
	assert h.queries[0].parameters[1] == SqlValue(i64(8))
}

fn test_transaction_rollback_and_owned_schedule() {
	mut h := ScriptHost{}
	_ := Database{ id: 4 }.update_server_capabilities(2, 7, 'json'.to_owned(), mut h)
	assert h.works[0].capabilities == 'json' && h.begun == 0
	mut failing := ScriptHost{ fail_query: 0 }
	if _ := Work{ kind: .capabilities, capabilities: 'json' }.run(mut failing) {
		assert false
	}
	assert failing.rolled_back == 1 && failing.committed == 0
}
