// vtest vflags: -ownership
module collabdb

struct TestHost {
	events       chan string
	failure      string
	project_room ?i64
}

fn (mut host TestHost) install_default_drivers() { host.events <- 'install' }

fn (mut host TestHost) connect(_ &ConnectOptions) !ResourceHandle {
	host.events <- 'connect'
	events := host.events
	return resource_handle(1, fn [events] (_ u64) { events <- 'release_pool' })
}

fn (mut host TestHost) begin_read_committed(_ &ResourceHandle) !TransactionHandle {
	host.events <- 'begin_read_committed'
	if host.failure == 'begin' { return error('begin failed') }
	events := host.events
	return transaction_handle(2, fn [events] (_ u64) { events <- 'release_transaction' })
}

fn (mut host TestHost) commit(_ &TransactionHandle) ! {
	host.events <- 'commit'
	if host.failure == 'commit' { return error('commit failed') }
}

fn (mut host TestHost) rollback(_ &TransactionHandle) ! {
	host.events <- 'rollback'
	if host.failure == 'rollback' { return error('rollback failed') }
}

fn (mut host TestHost) new_lock(scope LockScope, id i64) !ResourceHandle {
	host.events <- 'new_${scope}_${id}'
	events := host.events
	return resource_handle(u64(id), fn [events] (_ u64) { events <- 'release_mutex' })
}

fn (mut host TestHost) acquire(mutex_handle &ResourceHandle) !LockLease {
	host.events <- 'acquire_${mutex_handle.id()}'
	events := host.events
	return lock_lease(mutex_handle.clone(), fn [events] (_ u64) { events <- 'unlock' })
}

fn (mut host TestHost) room_id_for_project(_ &ResourceHandle, _ i64) !OptionalRoomId {
	host.events <- 'room_lookup'
	return OptionalRoomId{host.project_room}
}

fn (mut host TestHost) before_run() ! {
	host.events <- 'run'
	if host.failure == 'run' { return error('simulated query failure') }
}

fn drain(events chan string) []string {
	mut result := []string{}
	for {
		select {
			event := <-events {
				result << event
			}
			else {
				return result
			}
		}
	}
	return result
}

fn success(transaction &TransactionHandle) !string {
	assert transaction.deref().id == 2
	return 'owned'.to_owned()
}

fn failure(_ &TransactionHandle) !string { return error('body failed') }

fn guarded(events chan string) {
	mut host := TestHost{ events: events }
	mut db := new_database(ConnectOptions{ url: 'postgresql://adapter' }, mut host) or { panic(err) }
	guard := db.room_transaction[string](9, success, mut host) or { panic(err) }
	assert guard.deref().len == 5 && guard.deref().starts_with('owned')
	trace := drain(events)
	assert trace == ['install', 'connect', 'run', 'new_room_9', 'acquire_9', 'begin_read_committed',
		'commit', 'release_transaction']
}

fn test_transaction_guard_keeps_mutex_until_scope_exit() {
	events := chan string{cap: 100}
	guarded(events)
	trace := drain(events)
	assert trace.filter(it == 'unlock').len == 1
	assert trace.filter(it == 'release_mutex').len == 1
	assert trace.filter(it == 'release_pool').len == 1
}

fn test_error_precedence_and_no_commit_after_body_failure() {
	for mode in ['', 'rollback', 'commit', 'run'] {
		events := chan string{cap: 100}
		mut host := TestHost{ events: events, failure: mode.clone() }
		db := new_database(ConnectOptions{}, mut host) or { panic(err) }
		if mode in ['commit', 'run'] {
			db.transaction[string](success, mut host) or {
				assert err.msg() == if mode == 'run' {
					'simulated query failure'
				} else {
					'commit failed'
				}
			}
		} else {
			db.transaction[string](failure, mut host) or {
				assert err.msg() == if mode == 'rollback' {
					'rollback failed'
				} else {
					'body failed'
				}
			}
		}
		trace := drain(events)
		if mode in ['', 'rollback'] {
			assert 'rollback' in trace && 'commit' !in trace
		}
		if mode == 'run' {
			assert 'begin_read_committed' !in trace
		}
	}
}

fn test_retained_transaction_is_rejected_before_commit() {
	events := chan string{cap: 100}
	escaped := chan TransactionHandle{cap: 1}
	mut host := TestHost{ events: events }
	db := new_database(ConnectOptions{}, mut host) or { panic(err) }
	db.transaction[int](fn [escaped] (transaction &TransactionHandle) !int {
		escaped <- transaction.clone()
		return 1
	}, mut host) or {
		assert err.msg() == "couldn't complete transaction because it's still in use"
	}
	trace := drain(events)
	assert 'commit' !in trace && 'rollback' !in trace && 'release_transaction' !in trace
	mut held := <-escaped
	held.drop()
	assert drain(events) == ['release_transaction']
}

fn optional_body(_ &TransactionHandle) !OptionalRoomValue[string] {
	return OptionalRoomValue[string]{ value: RoomValue[string]{7, 'result'.to_owned()} }
}

fn absent_body(_ &TransactionHandle) !OptionalRoomValue[string] {
	return OptionalRoomValue[string]{}
}

fn test_optional_room_lock_timing_and_absence() {
	events := chan string{cap: 100}
	mut host := TestHost{ events: events }
	mut db := new_database(ConnectOptions{}, mut host) or { panic(err) }
	mut result := db.optional_room_transaction[string](optional_body, mut host) or { panic(err) }
	if guard := result.take() {
		assert guard.deref().len == 6 && guard.deref().starts_with('result')
	} else {
		assert false
	}
	trace := drain(events)
	assert trace.index('begin_read_committed') < trace.index('acquire_7')
	assert trace.index('acquire_7') < trace.index('commit')
	absent := db.optional_room_transaction[string](absent_body, mut host) or { panic(err) }
	assert !absent.is_some()
	assert 'new_room_7' !in drain(events)
}

fn test_project_room_lock_and_guard_into_inner() {
	for has_room in [true, false] {
		events := chan string{cap: 100}
		mut host := TestHost{ events: events, project_room: if has_room { ?i64(12) } else { none } }
		mut db := new_database(ConnectOptions{}, mut host) or { panic(err) }
		guard := db.project_transaction[string](6, success, mut host) or { panic(err) }
		value := into_inner(guard)
		assert value == 'owned'
		trace := drain(events)
		assert (if has_room { 'new_room_12' } else { 'new_project_6' }) in trace
		assert 'unlock' in trace
	}
}

fn test_status_roundtrip_and_invalid_fields() {
	codes := StatusCodes{1, 4, 0}
	for kind in [StatusKind.untracked, .ignored, .unmerged, .tracked] {
		populated := kind in [.unmerged, .tracked]
		entry := db_status_to_proto(StatusModel{ repo_path: 'x'.to_owned(), status_kind: kind, first_status: if populated {
			?i32(2)
		} else {
			none
		}, second_status: if populated { ?i32(3) } else { none }, lines_added: 4 }, codes) or { panic(err) }
		assert entry.diff_stat_added == ?u32(4)
		assert entry.simple_status == if kind == .unmerged {
			4
		} else if kind == .tracked {
			3
		} else {
			1
		}
		path, actual, first, second := proto_status_to_db(entry)
		assert path == 'x' && actual == kind
		assert first == if populated { ?i32(2) } else { none }
		assert second == if populated { ?i32(3) } else { none }
	}
	db_status_to_proto(StatusModel{ status_kind: .tracked, first_status: 1 }, codes) or { assert err.msg().starts_with('Unexpected combination') }
	final_entry := db_status_to_proto(StatusModel{ status_kind: .tracked, first_status: 2, second_status: 0 }, codes) or { panic(err) }
	assert final_entry.simple_status == 2
}

fn test_channel_project_and_settings_projection() {
	channel := channel_from_model(ChannelModel{ id: 8, name: 'leaf'.to_owned(), ancestors: [
		i64(1),
		3,
	] })
	assert channel.root_id() == 1
	proto := channel.to_proto()
	assert proto.name == 'leaf' && proto.parent_path == [u64(1), 3]
	assert channel.name == 'leaf'
	project := RejoinedProject{ id: 9, worktrees: [RejoinedWorktree{ id: 4, abs_path: '/src', root_name: 'src', root_repo_common_dir: '/repo' }], language_servers: [LanguageServer{ server: ExternalProtoLanguageServer(WireRecord{[u8(7)]}), capabilities: '{}' }] }
	out := project.to_proto()
	assert out.worktrees[0].root_repo_common_dir == none
	assert !out.worktrees[0].root_repo_is_linked_worktree
	assert out.language_servers[0].encoded == [u8(7)]
	assert out.language_server_capabilities == ['{}']
	for kind in [ProtoLocalSettingsKind.settings, .tasks, .editorconfig, .debug] {
		assert local_settings_kind_from_proto(kind).to_proto() == kind
	}
}
