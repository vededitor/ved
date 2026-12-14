module lspfoldingranges

import sync.arc

#include "@VMODROOT/modules/project/lspfoldingranges/fixture.h"
fn C.zed_folding_reset()
fn C.zed_folding_release(u64)
fn C.zed_folding_count(int) int
fn release_native(id u64) { C.zed_folding_release(id) }

fn version(value u64) Version { return Version{clocks: {u64(1): value}} }
fn fold(start u64, end u64, label string) LspFoldingRange {
	return LspFoldingRange{AnchorRange{Anchor{start}, Anchor{end}}, label}
}

struct DecodeRecord {
	id u64
	server_id u64
}

struct FilterRecord {
	value ?u64
}

struct Host {
mut:
	version Version
	servers map[u64]bool
	scheduled []arc.Weak[FetchState]
	store_owner []arc.Arc[NativeLease]
	local []ServerRanges
	remote []RemoteResponse
	decoded map[u64][]LspFoldingRange
	fail_decode []u64
	decode_requests []DecodeRecord
	expected_decode_count int
	native_sequence u64 = 1000
	upstream ?u64
	downstream ?u64
	capable bool = true
	allow_update bool = true
	remote_available bool = true
	remote_error bool
	downstream_error bool
	upgrade_available bool = true
	delays []int
	refreshes []FilterRecord
	sent_refreshes []FilterRecord
	errors []string
	remote_filters []FilterRecord
	timeouts []int
	local_filters []map[u64]bool
	local_starts int
	remote_starts int
	decoded_awaits int
}

fn make_host() Host {
	return Host{
		version: version(1)
		servers: {u64(1): true}
		store_owner: [buffer(200, release_native)]
		local: [ServerRanges{1, [fold(3, 4, 'later'), fold(1, 2, 'earlier')]}]
	}
}
fn (host &Host) buffer_version(id u64) Version { return host.version.clone() }
fn (host &Host) current_servers(id u64) map[u64]bool { return host.servers.clone() }
fn (host &Host) snapshot(id u64) Snapshot {
	return Snapshot{anchor_order: {u64(1): 1, 2: 2, 3: 3, 4: 4}}
}
fn (mut host Host) create_fetch_task(id u64) NativeLease { return NativeLease{id, release_native} }
fn (mut host Host) schedule_fetch(weak arc.Weak[FetchState]) { host.scheduled << weak }
fn (mut host Host) wait_for_fetch(weak &arc.Weak[FetchState]) {
	owner := weak.upgrade() or { panic('task cancelled before wait') }
	assert owner.get().completed
	drop_owned(owner)
}
fn (mut host Host) delay_milliseconds(delay int) { host.delays << delay }
fn (host &Host) store_update_allowed() bool { return host.allow_update }
fn (mut host Host) emit_refresh(server ?u64) { host.refreshes << FilterRecord{server} }
fn (host &Host) downstream_project() ?u64 { return host.downstream }
fn (mut host Host) send_refresh(project_id u64, server ?u64) ! {
	assert project_id == 90
	if host.downstream_error { return error('disconnected') }
	host.sent_refreshes << FilterRecord{server}
}
fn (mut host Host) log_error(message string) { host.errors << message }
fn (host &Host) upstream_project() ?u64 { return host.upstream }
fn (host &Host) capable_for_proto(buffer_id u64) bool { return host.capable }
fn (host &Host) request_timeout() int { return 777 }
fn (mut host Host) native_task() NativeLease {
	host.native_sequence++
	return NativeLease{host.native_sequence, release_native}
}
fn (mut host Host) start_remote_request(project_id u64, buffer_id u64, filter ?u64, timeout int) NativeLease {
	assert project_id == 80 && buffer_id == 100
	host.remote_starts++
	host.remote_filters << FilterRecord{filter}
	host.timeouts << timeout
	return host.native_task()
}
fn (host &Host) upgrade_store() ?arc.Arc[NativeLease] {
	if !host.upgrade_available { return none }
	return host.store_owner[0].clone()
}
fn (mut host Host) await_remote_response(id u64) !RemoteBatch {
	if host.remote_error { return error('RPC failed') }
	return RemoteBatch{available: host.remote_available, responses: host.remote.clone()}
}
fn (mut host Host) start_decode_response(response RemoteResponse, buffer &arc.Arc[NativeLease]) NativeLease {
	defer { drop_owned(response) }
	assert buffer.get().id == 100
	request := host.native_task()
	host.decode_requests << DecodeRecord{request.id, response.server_id}
	return request
}
fn (mut host Host) await_decoded_response(id u64) ![]LspFoldingRange {
	assert host.decode_requests.len == host.expected_decode_count
	host.decoded_awaits++
	for request in host.decode_requests {
		if request.id == id {
			if request.server_id in host.fail_decode { return error('invalid response') }
			if request.server_id in host.decoded { return host.decoded[request.server_id].clone() }
			return []LspFoldingRange{}
		}
	}
	return error('unknown response')
}
fn (mut host Host) start_local_request(buffer_id u64, for_servers &[]map[u64]bool) NativeLease {
	assert buffer_id == 100
	host.local_starts++
	host.local_filters = for_servers.clone()
	return host.native_task()
}
fn (mut host Host) await_local_response(id u64) []ServerRanges { return host.local.clone() }

fn execute_next(mut store LspStore, mut host Host) bool {
	weak := host.scheduled.pop_left()
	result := execute_fetch(&weak, mut store, mut host)
	drop_owned(weak)
	return result
}

fn test_first_fetch_deduplicates_and_cached_results_are_sorted() {
	C.zed_folding_reset()
	mut store := LspStore{}
	mut host := make_host()
	buffer := buffer(100, release_native)
	first := store.fetch_folding_ranges(&buffer, mut host)
	second := store.fetch_folding_ranges(&buffer, mut host)
	assert first.same_work(&second)
	assert host.scheduled.len == 1 && host.local_starts == 0
	id := first.task_id() or { panic('missing task') }
	assert execute_next(mut store, mut host)
	assert host.delays == [30] && host.local_starts == 1
	first_values := await_task(first, mut host)
	second_values := await_task(second, mut host)
	assert first_values.len == 2 && second_values == first_values
	assert first_values[0].collapsed_text or { '' } == 'earlier'
	assert C.zed_folding_count(int(id)) == 1
	cached := store.fetch_folding_ranges(&buffer, mut host)
	assert cached.task_id() == none
	cached_values := await_task(cached, mut host)
	assert cached_values == first_values && host.scheduled.len == 0
}

fn test_new_servers_query_only_missing_and_removed_servers_are_pruned() {
	mut store := LspStore{}
	mut host := make_host()
	buffer := buffer(100, release_native)
	initial := store.fetch_folding_ranges(&buffer, mut host)
	assert execute_next(mut store, mut host)
	initial_values := await_task(initial, mut host)
	assert initial_values.len == 2
	host.servers[2] = true
	host.local = [ServerRanges{2, [fold(1, 2, 'same start is retained')]}]
	next := store.fetch_folding_ranges(&buffer, mut host)
	reused := store.fetch_folding_ranges(&buffer, mut host)
	assert next.same_work(&reused)
	assert execute_next(mut store, mut host)
	assert host.local_filters.len == 1 && host.local_filters[0] == {u64(2): true}
	values := await_task(next, mut host)
	assert values.len == 3
	drop_owned(reused)
	host.servers.delete(1)
	pruned := store.fetch_folding_ranges(&buffer, mut host)
	remaining := await_task(pruned, mut host)
	assert remaining.len == 1
	assert 1 !in store.lsp_data[100].folding_ranges[0].ranges
	host.servers.clear()
	unknown_servers := store.fetch_folding_ranges(&buffer, mut host)
	unknown_values := await_task(unknown_servers, mut host)
	assert unknown_values.len == 1
}

fn test_version_changes_and_stale_completion_do_not_replace_newer_work() {
	mut store := LspStore{}
	mut host := make_host()
	buffer := buffer(100, release_native)
	old := store.fetch_folding_ranges(&buffer, mut host)
	host.version = version(2)
	newer := store.fetch_folding_ranges(&buffer, mut host)
	assert !old.same_work(&newer)
	new_id := newer.task_id() or { panic('missing task') }
	assert execute_next(mut store, mut host)
	assert store.lsp_data[100].folding_ranges[0].ranges_update[0].id == new_id
	old_values := await_task(old, mut host)
	assert old_values.len == 0
	assert execute_next(mut store, mut host)
	new_values := await_task(newer, mut host)
	assert new_values.len == 2
	expected_version := version(2)
	assert store.lsp_data[100].buffer_version.equal(&expected_version)
}

fn test_cache_eviction_cancels_only_queried_work_and_releases_pending_buffer() {
	C.zed_folding_reset()
	mut store := LspStore{}
	mut host := make_host()
	owner := buffer(100, release_native)
	weak_buffer := owner.downgrade()
	task := store.fetch_folding_ranges(&owner, mut host)
	id := task.task_id() or { panic('missing task') }
	drop_owned(owner)
	store.refresh_folding_ranges(u64(99), mut host)
	assert store.lsp_data[100].folding_ranges[0].ranges_update.len == 1
	store.refresh_folding_ranges(u64(1), mut host)
	assert store.lsp_data[100].folding_ranges[0].ranges_update.len == 0
	drop_owned(task)
	assert weak_buffer.upgrade() == none
	assert C.zed_folding_count(100) == 1 && C.zed_folding_count(int(id)) == 1
	assert !execute_next(mut store, mut host)
	assert host.local_starts == 0
}

fn test_refresh_emits_propagates_and_acknowledges_even_downstream_error() {
	mut store := LspStore{lsp_data: {u64(100): LspData{folding_ranges: [FoldingRangeData{
		ranges: {u64(1): [fold(1, 2, 'one')], 2: [fold(3, 4, 'two')]}
		fetched_servers: {u64(1): true, 2: true}
	}]}}}
	mut host := make_host()
	host.downstream = 90
	ack := handle_refresh_folding_ranges(mut store, u64(1), mut host)
	assert ack == Ack{}
	assert store.lsp_data[100].folding_ranges[0].ranges.len == 1
	assert host.refreshes.len == 1 && host.sent_refreshes.len == 1
	host.downstream_error = true
	store.refresh_folding_ranges(none, mut host)
	assert store.lsp_data[100].folding_ranges[0].ranges.len == 0
	assert host.errors == ['sending refresh folding ranges downstream: disconnected']
}

fn test_remote_partial_success_parallel_decode_and_single_server_filter() {
	mut store := LspStore{}
	mut host := make_host()
	host.upstream = 80
	host.remote = [RemoteResponse{1, 'a'}, RemoteResponse{2, 'b'}]
	host.decoded[1] = [fold(1, 2, 'ok')]
	host.fail_decode = [u64(2)]
	host.expected_decode_count = 2
	owner := buffer(100, release_native)
	filter := [{u64(1): true}]
	fetched := store.fetch_folding_ranges_for_buffer(&owner, &filter, mut host) or { panic(err) }
	assert fetched.available && fetched.ranges.len == 1
	assert host.decoded_awaits == 2 && host.errors == ['Failed to fetch folding ranges: invalid response']
	assert host.remote_filters[0].value or { 0 } == 1
	assert host.timeouts == [777]
}

fn test_remote_all_errors_clear_finished_guard_and_public_task_defaults_empty() {
	mut store := LspStore{}
	mut host := make_host()
	host.upstream = 80
	host.remote = [RemoteResponse{1, 'bad'}]
	host.fail_decode = [u64(1)]
	host.expected_decode_count = 1
	owner := buffer(100, release_native)
	task := store.fetch_folding_ranges(&owner, mut host)
	assert execute_next(mut store, mut host)
	assert store.lsp_data[100].folding_ranges[0].ranges_update.len == 0
	values := await_task(task, mut host)
	assert values.len == 0
	assert host.errors == ['Failed to fetch folding ranges: invalid response']
}

fn test_remote_unavailable_capability_store_and_response_return_no_data() {
	mut store := LspStore{}
	mut host := make_host()
	host.upstream = 80
	host.capable = false
	owner := buffer(100, release_native)
	no_filter := []map[u64]bool{}
	incapable := store.fetch_folding_ranges_for_buffer(&owner, &no_filter, mut host) or { panic(err) }
	assert !incapable.available && host.remote_starts == 0
	host.capable = true
	host.upgrade_available = false
	closed := store.fetch_folding_ranges_for_buffer(&owner, &no_filter, mut host) or { panic(err) }
	assert !closed.available && host.remote_starts == 1
	host.upgrade_available = true
	host.remote_available = false
	missing := store.fetch_folding_ranges_for_buffer(&owner, &no_filter, mut host) or { panic(err) }
	assert !missing.available && host.remote_starts == 2
	host.remote_available = true
	host.remote_error = true
	if _ := store.fetch_folding_ranges_for_buffer(&owner, &no_filter, mut host) { assert false }
}

fn test_older_cache_is_replaced_and_vector_versions_are_partial_ordered() {
	mut store := LspStore{}
	mut host := make_host()
	host.version = version(2)
	owner := buffer(100, release_native)
	task := store.fetch_folding_ranges(&owner, mut host)
	store.lsp_data[100].buffer_version = version(1)
	store.lsp_data[100].folding_ranges[0].ranges[99] = [fold(1, 2, 'stale')]
	store.lsp_data[100].folding_ranges[0].fetched_servers[99] = true
	host.version = version(1)
	assert execute_next(mut store, mut host)
	values := await_task(task, mut host)
	assert values.len == 2 && 99 !in store.lsp_data[100].folding_ranges[0].ranges
	expected_version := version(2)
	assert store.lsp_data[100].buffer_version.equal(&expected_version)
	left := Version{clocks: {u64(1): 2}}
	right := Version{clocks: {u64(2): 2}}
	assert left.changed_since(&right) && right.changed_since(&left)
}
