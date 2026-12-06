// vtest vflags: -ownership
module dbrooms

__global (
	completed_transactions   int
	rolled_back_transactions int
	released_databases       int
	released_locks           int
)

fn release_db(_ u64) { released_databases++ }

fn release_lock(_ u64) { released_locks++ }

fn finish_tx(_ u64, committed bool) {
	if committed { completed_transactions++ } else { rolled_back_transactions++ }
}

struct FakeHost {
mut:
	responses     []Rows
	queries       []Query
	fail_at       int = -1
	commit_count  int
	removed_cache []i64
	lost_buffers  []ConnectionId
}

fn (_ &FakeHost) requires_cla(role Role) bool { return role in [.admin, .member, .talker] }

fn (_ &FakeHost) decode_strings(value &string) ![]string {
	if *value == 'bad' { return error('bad json') }
	return []string{}
}

fn (_ &FakeHost) decode_ids(value &string) ![]u64 {
	if *value == 'bad' { return error('bad ids') }
	return [u64(1)]
}

fn (_ &FakeHost) decode_payloads(kind PayloadKind, value &string) ![]ProtoPayload {
	if *value == 'bad' { return error('bad json') }
	return [ProtoPayload{kind, value.clone()}]
}

fn (_ &FakeHost) db_status_to_proto(status &StatusRow) !StatusEntry {
	return StatusEntry{ repo_path: status.repo_path.clone(), status_kind: status.status_kind }
}

fn (mut host FakeHost) begin(_ &Database, _ ?i64, _ bool) !Transaction {
	return Transaction{ id: 1, finish: finish_tx, locks: [new_lock(1, release_lock)] }
}

fn (mut host FakeHost) commit(_ &Transaction) ! { host.commit_count++ }

fn (mut host FakeHost) query(_ &Transaction, query Query) !Rows {
	index := host.queries.len
	host.queries << query
	if index == host.fail_at { return error('database failure') }
	if index >= host.responses.len { return error('unexpected query ${index}') }
	return host.responses[index].clone()
}

fn (mut host FakeHost) update_project_worktrees(_ i64, _ &[]WorktreeMetadata, _ &Transaction) ! {}

fn (mut host FakeHost) channel_buffer_connection_lost(connection ConnectionId, _ &Transaction) ! {
	host.lost_buffers << connection
}

fn (mut host FakeHost) remove_room_cache(id i64) { host.removed_cache << id }

fn fixture_tx() Transaction { return Transaction{ id: 1, finish: finish_tx } }

fn empty_room_rows(id i64) []Rows {
	return [Rows{ rooms: [RoomRow{ id: id, livekit_room: 'live' }] }, Rows{}, Rows{}, Rows{}]
}

fn test_next_index_fills_first_hole() {
	tx := fixture_tx()
	mut host := FakeHost{
		responses: [Rows{
			participants: [
				ParticipantRow{ participant_index: 0 },
				ParticipantRow{ participant_index: 2 },
				ParticipantRow{ participant_index: 3 },
			]
		}]
	}
	assert get_next_participant_index_internal(7, &tx, mut host) or { panic(err) } == 1
	assert host.queries[0].sql.contains('IS NOT NULL')
}

fn test_incoming_call_clones_initial_project() {
	room := Room{
		id:                   3
		participants:         [
			Participant{ user_id: 4, projects: [ParticipantProject{8, ['one']}] },
			Participant{ user_id: 5 },
		]
		pending_participants: [PendingParticipant{6, 4, 8}]
	}
	call := build_incoming_call(&room, 6) or { panic('call') }
	assert call.room_id == 3
	assert call.participant_user_ids == [i64(4), 5]
	initial := call.initial_project or { panic('initial') }
	assert initial.worktree_root_names == ['one']
	assert room.participants[0].projects[0].id == 8
	assert build_incoming_call(&room, 99) == none
}

fn test_join_rejects_channel_and_rolls_back() {
	db := new_database(1, release_db)
	before := rolled_back_transactions
	mut host := FakeHost{ responses: [Rows{ rooms: [RoomRow{ id: 7, channel_id: 1 }] }] }
	db.join_room(7, 9, ConnectionId{1, 1}).run(mut host) or {
		assert err.msg() == 'tried to join channel call directly'
		assert host.commit_count == 0
		assert rolled_back_transactions == before + 1
		return
	}
	assert false
}

fn test_call_banned_cannot_insert() {
	db := new_database(1, release_db)
	mut host := FakeHost{ responses: [Rows{ participants: [ParticipantRow{ role: Role.banned }] }] }
	db.call(7, 1, ConnectionId{1, 2}, 2, none).run(mut host) or {
		assert err.msg() == 'banned users cannot invite'
		assert host.queries.len == 1
		return
	}
	assert false
}

fn test_guest_invites_guest_and_parameters_are_typed() {
	db := new_database(1, release_db)
	mut responses := [Rows{ participants: [ParticipantRow{ role: Role.talker }] }, Rows{},
		Rows{ rooms: [RoomRow{ id: 7 }] },
		Rows{ participants: [ParticipantRow{ user_id: 2, calling_user_id: 1 }] }, Rows{}, Rows{}]
	mut host := FakeHost{ responses: responses }
	guard := db.call(7, 1, ConnectionId{3, 4}, 2, none).run(mut host) or { panic(err) }
	assert guard.value is CallResult
	assert host.queries[1].parameters.last() == SqlValue('guest')
	assert host.commit_count == 1
}

fn test_decline_optional_and_expected_missing() {
	db := new_database(1, release_db)
	mut optional := FakeHost{ responses: [Rows{}] }
	before_locks := released_locks
	guard := db.decline_call(none, 1).run(mut optional) or { panic(err) }
	assert guard.value is OptionalRoom
	assert optional.commit_count == 1
	assert released_locks == before_locks + 1
	mut required := FakeHost{ responses: [Rows{}] }
	db.decline_call(7, 1).run(mut required) or {
		assert err.msg() == 'could not find call to decline'
		assert required.commit_count == 0
		return
	}
	assert false
}

fn test_stale_cleanup_cancels_calls_globally_and_deletes_empty_room() {
	db := new_database(1, release_db)
	mut responses := [Rows{ participants: [ParticipantRow{ user_id: 2 }] }, Rows{},
		Rows{ participants: [ParticipantRow{ id: 99, user_id: 3 }] }, Rows{}]
	responses << empty_room_rows(7)
	responses << [Rows{}, Rows{}]
	mut host := FakeHost{ responses: responses }
	guard := db.clear_stale_room_participants(7, 8).run(mut host) or { panic(err) }
	assert guard.value is RefreshedRoom
	if guard.value is RefreshedRoom {
		assert guard.value.stale_participant_user_ids == [i64(2)]
		assert guard.value.canceled_calls_to_user_ids == [i64(3)]
	}
	assert host.queries[2].sql.contains('calling_user_id IN')
	assert !host.queries[2].sql.contains('room_id')
	assert host.queries.last().sql == 'DELETE FROM rooms WHERE id = $1'
}

fn test_role_requires_admin_and_ancestor_cla() {
	tx := fixture_tx()
	mut host := FakeHost{
		responses: [Rows{ rooms: [RoomRow{ id: 7, channel_id: 2 }] },
			Rows{ channels: [Channel{ id: 2, ancestors: [i64(1)] }] }, Rows{ count: 1 },
			Rows{ count: 0 }]
	}
	check_user_has_signed_cla(9, 7, &tx, mut host) or {
		assert err.msg() == 'user has not signed the Zed CLA'
		assert host.queries[2].sql.contains('requires_zed_cla = TRUE')
		return
	}
	assert false
}

fn test_connection_ids_exclude_self_and_deduplicate() {
	db := new_database(1, release_db)
	mut host := FakeHost{
		responses: [Rows{
			participants: [
				ParticipantRow{ answering_connection_id: 1, answering_connection_server_id: 2 },
				ParticipantRow{ answering_connection_id: 3, answering_connection_server_id: 2 },
				ParticipantRow{ answering_connection_id: 3, answering_connection_server_id: 2 },
				ParticipantRow{},
			]
		}]
	}
	guard := db.room_connection_ids(7, ConnectionId{1, 2}).run(mut host) or { panic(err) }
	assert guard.value is []ConnectionId
	if guard.value is []ConnectionId {
		assert guard.value == [ConnectionId{3, 2}]
	}
}

fn test_room_projection_keeps_visible_roots_and_pending_rows() {
	tx := fixture_tx()
	mut host := FakeHost{
		responses: [Rows{ rooms: [RoomRow{ id: 7, livekit_room: 'live' }] }, Rows{
			participants: [ParticipantRow{ user_id: 1, answering_connection_id: 3, answering_connection_server_id: 4, participant_index: 0, location_kind: 0, location_project_id: 8 },
				ParticipantRow{ user_id: 2, calling_user_id: 1 }]
		},
			Rows{ projects: [ProjectRow{ id: 8, host_connection_id: 3, host_connection_server_id: 4 }] },
			Rows{
				worktrees: [WorktreeRow{ root_name: 'visible', visible: true },
					WorktreeRow{ root_name: 'hidden', visible: false }]
			}, Rows{ followers: [Follower{ project_id: 8 }] }]
	}
	room := get_room(7, &tx, mut host) or { panic(err) }
	assert room.participants.len == 1
	assert room.participants[0].projects[0].worktree_root_names == ['visible']
	assert room.pending_participants[0].user_id == 2
	assert room.participants[0].location.kind == .shared_project
	assert room.followers.len == 1
}

fn test_rejoin_missing_project_is_optional() {
	tx := fixture_tx()
	mut host := FakeHost{ responses: [Rows{}] }
	result := rejoin_project_internal(&RejoinProject{ id: 9 }, 1, ConnectionId{1, 2}, &tx, mut host) or { panic(err) }
	assert result.value == none
}

fn test_rejoin_entries_scan_filters_and_connection_replacement() {
	tx := fixture_tx()
	mut host := FakeHost{
		responses: [Rows{ projects: [ProjectRow{ id: 9 }] },
			Rows{ worktrees: [WorktreeRow{ id: 2, root_name: 'root', abs_path: '/root', scan_id: 6 }] },
			Rows{},
			Rows{ entries: [EntryRow{ id: 5, path: 'a' }, EntryRow{ id: 6, is_deleted: true }] },
			Rows{},
			Rows{ settings: [SettingsFile{ worktree_id: 2, path: '.zed/settings.json', content: '{}' }] },
			Rows{
				collaborators: [Collaborator{ project_id: 9, user_id: 1, connection_id: 3, connection_server_id: 4 },
					Collaborator{ project_id: 9, user_id: 2, connection_id: 5, connection_server_id: 4 }]
			}, Rows{}]
	}
	result := rejoin_project_internal(&RejoinProject{ id: 9, worktrees: [Scan{2, 3}] }, 1, ConnectionId{8, 9}, &tx, mut host) or { panic(err) }
	if project := result.value {
		assert project.old_connection_id == ConnectionId{3, 4}
		assert project.collaborators.len == 1
		assert project.worktrees[0].removed_entries == [u64(6)]
		assert project.worktrees[0].updated_entries[0].size == none
		assert project.worktrees[0].settings_files.len == 1
		assert host.queries[3].sql.contains('scan_id > $3')
		assert host.queries.last().sql.contains('connection_server_id = $5')
	} else {
		assert false
	}
}

fn test_guard_retains_scope_lock_until_result_dropped() {
	before := released_locks
	db := new_database(1, release_db)
	mut host := FakeHost{ responses: [Rows{ participants: [ParticipantRow{ answering_connection_id: 1, answering_connection_server_id: 2 }] }] }
	if true {
		guard := db.room_connection_ids(7, ConnectionId{1, 2}).run(mut host) or { panic(err) }
		assert guard.value is []ConnectionId
		assert released_locks == before
	}
	assert released_locks == before + 1
}

fn test_unpolled_work_retains_and_releases_database() {
	before := released_databases
	if true {
		work := make_deferred_work()
		assert work.user_id == 11
		assert released_databases == before
	}
	assert released_databases == before + 1
}

fn make_deferred_work() Work {
	db := new_database(9, release_db)
	return db.incoming_call_for_user(11)
}

fn test_consumed_work_releases_database_on_success_and_error() {
	before := released_databases
	mut success := FakeHost{ responses: [Rows{}] }
	guard := make_deferred_work().run(mut success) or { panic(err) }
	assert guard.value is OptionalCall
	assert released_databases == before + 1
	mut failure := FakeHost{ fail_at: 0 }
	make_deferred_work().run(mut failure) or {
		assert err.msg() == 'database failure'
		assert released_databases == before + 2
		return
	}
	assert false
}
