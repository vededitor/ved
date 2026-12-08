module lspdocumentlinks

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

fn (mut h MockHost) resolve_local(_ u64, _ &DocumentLink, _ u64) !DocumentLink {
	return DocumentLink{ target: 'https://resolved.example', tooltip: 'resolved', data: 'resolved-data' }
}

fn (mut h MockHost) resolve_remote(_ u64, _ &DocumentLink) !DocumentLink {
	return DocumentLink{ target: 'https://resolved.example', tooltip: 'resolved', data: 'resolved-data' }
}

fn (mut h MockHost) emit_refresh(_ ?u64) {}

fn (mut h MockHost) send_refresh(_ ?u64) ! {}

fn (mut h MockHost) to_wire_link(_ u64, link &DocumentLink) !DocumentLink { return link.clone() }

fn (mut h MockHost) decode_link(bytes &[]u8) !DocumentLink {
	if bytes.len == 0 { return error('empty JSON') }
	return DocumentLink{}
}

fn (mut h MockHost) encode_link(_ &DocumentLink) ![]u8 { return 'serialized-link'.bytes() }

fn initial(mut store Store, buffer &arc.Arc[Buffer], replies []ServerReply) []TaggedLink {
	task := store.fetch_document_links(buffer, &[u64(7)])
	owner := task.shared_ticket() or { panic('ticket') }
	response := store.finish_fetch(owner.get(), replies.clone(), none) or { panic(err) }
	return response.value or { panic('links') }
}

fn scoped_fetch_owners(buffer &arc.Arc[Buffer]) {
	mut store := Store{}
	servers := [u64(7)]
	first := store.fetch_document_links(buffer, &servers)
	second := store.fetch_document_links(buffer, &servers)
	assert first.ticket != none && second.ticket != none
}

fn test_repeated_fetch_deduplicates_and_cache_keeps_original_buffer_alive() {
	isolated := arc.new(Buffer{ id: 99, version: new_version(1) })
	scoped_fetch_owners(&isolated)
	assert isolated.strong_count() == 1

	mut store := Store{}
	buffer := arc.new(Buffer{ id: 1, version: new_version(1) })
	first := store.fetch_document_links(&buffer, &[u64(7)])
	second := store.fetch_document_links(&buffer, &[u64(7)])
	a := first.shared_ticket() or { panic('ticket') }
	b := second.shared_ticket() or { panic('ticket') }
	assert arc.ptr_eq(&a, &b)
	// Store, both request values and both explicitly cloned ticket handles.
	assert a.strong_count() == 5
	assert buffer.strong_count() == 2
	store.finish_fetch(a.get(), [ServerReply{ server_id: 7, links: [DocumentLink{ server_id: 7, target: 'https://example.com' }] }], none) or { panic(err) }
	assert a.strong_count() == 4
	cached := store.fetch_document_links(&buffer, &[u64(7)])
	assert cached.ticket == none
	values := cached.cached or { panic('cache') }
	assert values.len == 1
	assert (values[0].link.target or { '' }) == 'https://example.com'
}

fn test_failed_resolution_marks_link_resolved_and_deduplicates_same_range() {
	mut store := Store{}
	mut host := MockHost{ resolve_enabled: false }
	buffer := arc.new(Buffer{ id: 1, version: new_version(1) })
	links := initial(mut store, &buffer, [ServerReply{
		server_id: 7
		links:     [
			DocumentLink{ tooltip: 'first', range: Range{ start: 1, end: 2 } },
			DocumentLink{ tooltip: 'second', range: Range{ start: 1, end: 2 } },
		]
	}])
	first := store.resolved_document_link(1, 7, links[0].id, mut host) or { panic('resolve') }
	repeat := store.resolved_document_link(1, 7, links[0].id, mut host) or { panic('resolve') }
	a := first.shared_ticket() or { panic('ticket') }
	b := repeat.shared_ticket() or { panic('ticket') }
	assert arc.ptr_eq(&a, &b)
	assert a.strong_count() == 5
	response := resolve_document_link_request(a.get(), mut host)
	assert response == none
	resolved := store.complete_resolve(a.get(), response) or { panic('cache') }
	assert a.strong_count() == 4
	assert resolved.link.resolved
	assert (resolved.link.tooltip or { '' }) == 'first'
	cached := store.resolved_document_link(1, 7, links[0].id, mut host) or { panic('resolve') }
	assert cached.ticket == none && cached.ready != none
	other := store.resolved_document_link(1, 7, links[1].id, mut host) or { panic('resolve') }
	assert other.ticket != none
}

fn test_resolved_cache_preserves_range_and_optional_tooltip_but_replaces_target_and_data() {
	mut store := Store{}
	buffer := arc.new(Buffer{ id: 1, version: new_version(1) })
	links := initial(mut store, &buffer, [ServerReply{ server_id: 7, links: [DocumentLink{ target: 'old', tooltip: 'keep', data: 'old-data', range: Range{ start: 2, end: 5 } }] }])
	resolved := store.cache_resolved_link(1, 7, links[0].id, &DocumentLink{ range: Range{ start: 99, end: 100 } }) or { panic('cache') }
	assert resolved.resolved
	assert resolved.range == Range{ start: 2, end: 5 }
	assert resolved.target == none && resolved.data == none
	assert (resolved.tooltip or { '' }) == 'keep'
}

fn test_version_guard_and_refetch_clear_pending_resolution() {
	mut store := Store{}
	mut host := MockHost{}
	buffer := arc.new(Buffer{ id: 1, version: new_version(1) })
	links := initial(mut store, &buffer, [ServerReply{ server_id: 7, links: [DocumentLink{ tooltip: 'old' }] }])
	pending := store.resolved_document_link(1, 7, links[0].id, mut host) or { panic('task') }
	owner := pending.shared_ticket() or { panic('ticket') }
	assert owner.strong_count() == 3
	store.set_buffer_version(1, new_version(2))
	assert owner.strong_count() == 2
	assert store.complete_resolve(owner.get(), DocumentLink{ target: 'stale' }) == none
	next_buffer := arc.new(Buffer{ id: 1, version: new_version(3) })
	task := store.fetch_document_links(&next_buffer, &[u64(7)])
	ticket := task.shared_ticket() or { panic('ticket') }
	store.finish_fetch(ticket.get(), [ServerReply{ server_id: 7, links: [DocumentLink{ tooltip: 'new' }] }], none) or { panic(err) }
	cache := store.cached_links(1) or { panic('cache') }
	assert cache[0].id == 0 && (cache[0].link.tooltip or { '' }) == 'new'
	assert store.complete_resolve(owner.get(), DocumentLink{ target: 'stale again' }) == none
}

fn test_remote_fetch_never_forwards_server_filter_and_refresh_evicts() {
	mut store := Store{}
	mut host := MockHost{
		remote:    true
		responses: [
			ServerReply{ server_id: 7, links: [DocumentLink{ target: 'first' }] },
			ServerReply{ server_id: 8, error_message: 'bad' },
		]
	}
	buffer := arc.new(Buffer{ id: 1, version: new_version(1) })
	store.run_fetch(&buffer, mut host)
	assert !host.last_filtered
	request := store.fetch_document_links(&buffer, &[u64(7), 9])
	ticket := request.shared_ticket() or { panic('ticket') }
	assert ticket.get().filtered
	fetch_document_links_for_buffer(ticket.get(), mut host) or { panic(err) }
	assert !host.last_filtered
	store.refresh_document_links(u64(7), mut host)
	assert (store.cached_links(1) or { panic('cache') }).len == 0
}

fn test_vector_clock_stale_response_and_wire_request_errors() {
	mut store := Store{}
	mut host := MockHost{}
	buffer := arc.new(Buffer{
		id:      1
		version: Version{
			clock: {
				u64(1): u64(2)
				u64(2): u64(1)
			}
		}
	})
	task := store.fetch_document_links(&buffer, &[u64(7)])
	owner := task.shared_ticket() or { panic('ticket') }
	store.set_buffer_version(1, Version{
		clock: {
			u64(1): u64(1)
			u64(2): u64(2)
		}
	})
	result := store.finish_fetch(owner.get(), [ServerReply{ server_id: 7, links: [DocumentLink{}] }], none) or { panic(err) }
	assert (result.value or { panic('cache') }).len == 0
	assert !can_resolve_link(none) && !can_resolve_link(false) && can_resolve_link(true)
	bytes := handle_resolve_document_link(7, 'request'.bytes(), mut host) or { panic(err) }
	assert bytes.bytestr() == 'serialized-link'
	handle_resolve_document_link(7, []u8{}, mut host) or {
		assert err.msg().contains('deserializing document link')
		return
	}
	assert false
}

fn test_public_fetch_returns_none_on_failure_and_discards_failed_shared_task() {
	mut store := Store{}
	mut host := MockHost{ remote: true, responses: [ServerReply{ server_id: 7, error_message: 'malformed remote result' }] }
	buffer := arc.new(Buffer{ id: 1, version: new_version(1) })
	result := store.run_fetch(&buffer, mut host)
	assert result.value == none
	assert host.requests == 1
	next := store.fetch_document_links(&buffer, &[u64(7)])
	ticket := next.shared_ticket() or { panic('new fetch') }
	assert ticket.get().id == 2
}
