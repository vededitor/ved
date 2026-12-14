module lspcodelens

import sync.arc

struct MockHost {
	remote          bool
	resolve_enabled bool = true
mut:
	requests      int
	last_filtered bool
	responses     []ServerReply
}

fn (mut h MockHost) language_servers(_ u64) []u64 { return [u64(7)] }

fn (mut h MockHost) upstream() bool { return h.remote }

fn (mut h MockHost) capable(_ u64, _ u64, resolving bool) bool {
	return !resolving || h.resolve_enabled
}

fn (mut h MockHost) server_exists(_ u64) bool { return true }

fn (mut h MockHost) timeout_ms() u64 { return 1000 }

fn (mut h MockHost) delay(milliseconds int) {
	assert milliseconds == 30
}

fn (mut h MockHost) fetch_local(_ &Buffer, _ &[]u64, filtered bool) ![]ServerReply {
	h.requests++
	h.last_filtered = filtered
	return h.responses.clone()
}

fn (mut h MockHost) fetch_remote(_ &Buffer, _ &[]u64, filtered bool, timeout u64) !Maybe[[]ServerReply] {
	assert timeout == 1000
	h.requests++
	h.last_filtered = filtered
	return Maybe[[]ServerReply]{ value: h.responses.clone() }
}

fn (mut h MockHost) resolve_local(_ u64, action &CodeAction, _ u64) !CodeAction {
	return CodeAction{ server_id: action.server_id, range: action.range, title: 'resolved ' + action.title, data: action.data.clone() }
}

fn (mut h MockHost) resolve_remote(_ u64, action &CodeAction) !CodeAction {
	return CodeAction{ server_id: action.server_id, range: action.range, title: 'remote ' + action.title, data: action.data.clone() }
}

fn (mut h MockHost) emit_refresh(_ ?u64) {}

fn (mut h MockHost) send_refresh(_ ?u64) ! {}

fn initial(mut store Store, buffer &arc.Arc[Buffer], servers []u64, replies []ServerReply) []TaggedAction {
	task := store.fetch_code_lenses(buffer, &servers)
	owner := task.shared_ticket() or { panic('expected fetch') }
	result := store.finish_fetch(owner.get(), replies.clone(), none) or { panic(err) }
	return result.value or { panic('expected actions') }
}

fn scoped_fetch_owners(buffer &arc.Arc[Buffer]) {
	mut store := Store{}
	servers := [u64(7)]
	first := store.fetch_code_lenses(buffer, &servers)
	second := store.fetch_code_lenses(buffer, &servers)
	assert first.ticket != none && second.ticket != none
}

fn test_repeated_fetch_shares_ticket_and_keeps_the_borrowed_buffer_owner() {
	isolated := arc.new(Buffer{ id: 99, version: new_version(1) })
	scoped_fetch_owners(&isolated)
	assert isolated.strong_count() == 1

	mut store := Store{}
	buffer := arc.new(Buffer{ id: 1, version: new_version(1) })
	first := store.fetch_code_lenses(&buffer, &[u64(7)])
	second := store.fetch_code_lenses(&buffer, &[u64(7)])
	a := first.shared_ticket() or { panic('ticket') }
	b := second.shared_ticket() or { panic('ticket') }
	assert arc.ptr_eq(&a, &b)
	// Store, both request values and both explicitly cloned ticket handles.
	assert a.strong_count() == 5
	assert a.get().buffer.get().id == 1
	assert buffer.strong_count() == 2
	result := store.finish_fetch(a.get(), [ServerReply{ server_id: 7, actions: [CodeAction{ server_id: 7, title: 'one' }] }], none) or { panic(err) }
	assert (result.value or { panic('cache') }).len == 1
	assert a.strong_count() == 4
	cached := store.fetch_code_lenses(&buffer, &[u64(7)])
	assert cached.ticket == none
	assert (cached.cached or { panic('cached actions') })[0].action.title == 'one'
}

fn test_missing_servers_merge_and_refresh_preserves_monotonic_action_ids() {
	mut store := Store{}
	mut host := MockHost{}
	buffer := arc.new(Buffer{ id: 1, version: new_version(1) })
	first := initial(mut store, &buffer, [u64(7)], [ServerReply{ server_id: 7, actions: [CodeAction{ server_id: 7, title: 'one' }] }])
	assert first[0].id == 0
	request := store.fetch_code_lenses(&buffer, &[u64(7), 8])
	owner := request.shared_ticket() or { panic('missing request') }
	assert owner.get().filtered
	assert owner.get().servers == [u64(8)]
	store.finish_fetch(owner.get(), [ServerReply{ server_id: 8, actions: [CodeAction{ server_id: 8, title: 'two' }] }], none) or { panic(err) }
	assert (store.cached_actions(1) or { panic('cache') }).len == 2
	store.refresh_code_lens(u64(7), mut host)
	remaining := store.cached_actions(1) or { panic('cache') }
	assert remaining.len == 1 && remaining[0].id == 1
	reloaded := initial(mut store, &buffer, [u64(7), 8], [ServerReply{ server_id: 7, actions: [CodeAction{ server_id: 7, title: 'new' }] }])
	assert reloaded.any(it.id == 2)
}

fn test_stale_fetch_cannot_replace_newer_inflight_request() {
	mut store := Store{}
	old_buffer := arc.new(Buffer{ id: 1, version: new_version(1) })
	new_buffer := arc.new(Buffer{ id: 1, version: new_version(2) })
	old := store.fetch_code_lenses(&old_buffer, &[u64(7)])
	new := store.fetch_code_lenses(&new_buffer, &[u64(7)])
	old_ticket := old.shared_ticket() or { panic('ticket') }
	new_ticket := new.shared_ticket() or { panic('ticket') }
	old_result := store.finish_fetch(old_ticket.get(), [ServerReply{ server_id: 7, actions: [CodeAction{ title: 'stale' }] }], none) or { panic(err) }
	assert (old_result.value or { panic('cache') }).len == 0
	store.finish_fetch(new_ticket.get(), [ServerReply{ server_id: 7, actions: [CodeAction{ title: 'fresh' }] }], none) or { panic(err) }
	assert (store.cached_actions(1) or { panic('cache') })[0].action.title == 'fresh'
}

fn test_vector_clock_concurrent_version_does_not_accept_stale_result() {
	mut store := Store{}
	query := Version{
		clock: {
			u64(1): u64(2)
			u64(2): u64(1)
		}
	}
	buffer := arc.new(Buffer{ id: 1, version: query })
	task := store.fetch_code_lenses(&buffer, &[u64(7)])
	owner := task.shared_ticket() or { panic('ticket') }
	store.set_buffer_version(1, Version{
		clock: {
			u64(1): u64(1)
			u64(2): u64(2)
		}
	})
	store.finish_fetch(owner.get(), [ServerReply{ server_id: 7, actions: [CodeAction{ title: 'concurrent' }] }], none) or { panic(err) }
	assert (store.cached_actions(1) or { panic('cache') }).len == 0
}

fn test_same_range_and_private_data_keep_distinct_resolution_ids() {
	mut store := Store{}
	mut host := MockHost{}
	buffer := arc.new(Buffer{ id: 1, version: new_version(1) })
	actions := initial(mut store, &buffer, [u64(7)], [ServerReply{
		server_id: 7
		actions:   [
			CodeAction{ server_id: 7, title: 'references', data: 'same', range: Range{ start: 0, end: 4 } },
			CodeAction{ server_id: 7, title: 'implementations', data: 'same', range: Range{ start: 0, end: 4 } },
		]
	}])
	first := store.resolve_code_lens(1, 7, actions[0].id, mut host)
	duplicate := store.resolve_code_lens(1, 7, actions[0].id, mut host)
	other := store.resolve_code_lens(1, 7, actions[1].id, mut host)
	a := first.shared_ticket() or { panic('ticket') }
	b := duplicate.shared_ticket() or { panic('ticket') }
	c := other.shared_ticket() or { panic('ticket') }
	assert arc.ptr_eq(&a, &b)
	assert !arc.ptr_eq(&a, &c)
	assert a.strong_count() == 5
	assert c.strong_count() == 3
	store.complete_resolve(a.get(), CodeAction{ title: 'resolved references', data: 'new' }) or { panic('result') }
	assert a.strong_count() == 4
	assert c.strong_count() == 3
	cache := store.cached_actions(1) or { panic('cache') }
	assert cache[0].action.resolved && cache[0].action.title == 'resolved references'
	assert !cache[1].action.resolved && cache[1].action.title == 'implementations'
	assert store.resolve_code_lens(1, 7, 99, mut host).ticket == none
}

fn test_remote_partial_success_and_all_failure_and_project_order() {
	mut host := MockHost{
		remote:    true
		responses: [
			ServerReply{ server_id: 7, actions: [CodeAction{ server_id: 7, title: 'one', range: Range{ start: 0, end: 9 } }] },
			ServerReply{ server_id: 8, error_message: 'bad response' },
		]
	}
	mut store := Store{}
	buffer := arc.new(Buffer{ id: 1, version: new_version(1) })
	result := store.project_code_lens_actions(&buffer, Range{ start: 2, end: 3 }, mut host) or { panic(err) }
	values := result.value or { panic('actions') }
	assert values.len == 1 && values[0].title == 'remote one'
	assert host.requests == 1
	store.project_code_lens_actions(&buffer, Range{ start: 2, end: 3 }, mut host) or { panic(err) }
	assert host.requests == 1
	host.responses = [ServerReply{ server_id: 7, error_message: 'bad' }]
	store.refresh_code_lens(none, mut host)
	store.code_lens_actions(&buffer, mut host) or {
		assert err.msg().contains('Failed to fetch code lens')
		return
	}
	assert false
}

fn test_buffer_edit_resets_cache_resolves_and_ids_but_retains_full_lsp_payload() {
	mut store := Store{}
	mut host := MockHost{}
	first_buffer := arc.new(Buffer{ id: 1, version: new_version(1) })
	initial(mut store, &first_buffer, [u64(7)], [ServerReply{
		server_id: 7
		actions:   [
			CodeAction{ server_id: 7, title: 'old', range: Range{ start: 0, end: 3 }, lsp_action: LspActionPayload{ json: '{"command":{"command":"old.command","arguments":[1]}}' } },
		]
	}])
	pending := store.resolve_code_lens(1, 7, 0, mut host)
	assert pending.ticket != none
	pending_owner := pending.shared_ticket() or { panic('pending resolve') }
	assert pending_owner.strong_count() == 3
	next_buffer := arc.new(Buffer{ id: 1, version: new_version(2) })
	next := store.fetch_code_lenses(&next_buffer, &[u64(7)])
	assert pending_owner.strong_count() == 2
	ticket := next.shared_ticket() or { panic('fetch') }
	assert !ticket.get().filtered
	assert (store.cached_actions(1) or { panic('cache') }).len == 0
	assert store.resolve_code_lens(1, 7, 0, mut host).ticket == none
	store.finish_fetch(ticket.get(), [ServerReply{ server_id: 7, actions: [CodeAction{ server_id: 7, title: 'new', range: Range{ start: 4, end: 8 }, lsp_action: LspActionPayload{ json: '{"command":{"command":"new.command","arguments":[2]}}' } }] }], none) or { panic(err) }
	cache := store.cached_actions(1) or { panic('cache') }
	assert cache[0].id == 0
	assert cache[0].action.lsp_action.json.contains('new.command')
	resolve := store.resolve_code_lens(1, 7, 0, mut host)
	owner := resolve.shared_ticket() or { panic('resolve') }
	payload := '{"range":{"start":{"line":9}},"command":{"command":"run.test","arguments":["test-a",{"flag":true}]},"extra":"kept"}'
	result := store.complete_resolve(owner.get(), CodeAction{ title: 'Run test', lsp_action: LspActionPayload{ json: payload.clone() } }) or { panic('resolved') }
	assert result.action.range == Range{ start: 4, end: 8 }
	assert result.action.lsp_action.json == payload
	store.set_buffer_version(1, new_version(3))
	assert store.cached_actions(1) == none
}
