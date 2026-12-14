// SPDX-License-Identifier: GPL-3.0-or-later
module lspfoldingranges

import sync.arc

pub fn (mut data FoldingRangeData) remove_server_data(server_id u64) {
	data.ranges.delete(server_id)
	data.fetched_servers.delete(server_id)
	if data.ranges_update.len > 0 && server_id in data.ranges_update[0].servers {
		data.ranges_update.clear()
	}
}

pub fn (mut data FoldingRangeData) evict(for_server ?u64) {
	if server_id := for_server {
		data.remove_server_data(server_id)
	} else {
		data.ranges.clear()
		data.fetched_servers.clear()
		data.ranges_update.clear()
	}
}

pub fn (mut store LspStore) refresh_folding_ranges[H](for_server ?u64, mut host H) {
	for buffer_id in store.lsp_data.keys() {
		if store.lsp_data[buffer_id].folding_ranges.len > 0 {
			store.lsp_data[buffer_id].folding_ranges[0].evict(for_server)
		}
	}
	host.emit_refresh(for_server)
	if project_id := host.downstream_project() {
		host.send_refresh(project_id, for_server) or {
			host.log_error('sending refresh folding ranges downstream: ${err.msg()}')
		}
	}
}

pub fn handle_refresh_folding_ranges[H](mut store LspStore, server_id ?u64, mut host H) Ack {
	store.refresh_folding_ranges(server_id, mut host)
	return Ack{}
}

fn missing_servers_to_query(mut data FoldingRangeData, current &map[u64]bool) ?map[u64]bool {
	if current.len == 0 { return none }
	for id in data.ranges.keys() { if id !in *current { data.ranges.delete(id) } }
	for id in data.fetched_servers.keys() { if id !in *current { data.fetched_servers.delete(id) } }
	mut missing := map[u64]bool{}
	for id, _ in *current { if id !in data.fetched_servers { missing[id] = true } }
	if missing.len == 0 { return none }
	return missing
}

fn subset(wanted &map[u64]bool, available &map[u64]bool) bool {
	for id, _ in *wanted { if id !in *available { return false } }
	return true
}

fn cached_ranges(data &FoldingRangeData, snapshot &Snapshot) []LspFoldingRange {
	mut result := []LspFoldingRange{}
	for server_id in data.ranges.keys() {
		for index in 0 .. data.ranges[server_id].len {
			result << data.ranges[server_id][index].clone()
		}
	}
	result.sort_with_compare(fn [snapshot] (a &LspFoldingRange, b &LspFoldingRange) int {
		return snapshot.compare(a.range.start, b.range.start)
	})
	return result
}

fn latest_data(store &LspStore, buffer_id u64, version &Version) LspData {
	if buffer_id !in store.lsp_data { return LspData{buffer_version: version.clone()} }
	cached := store.lsp_data[buffer_id].clone()
	if !version.changed_since(&cached.buffer_version) { return cached }
	return LspData{buffer_version: version.clone()}
}

pub fn (mut store LspStore) fetch_folding_ranges[H](buffer &arc.Arc[NativeLease], mut host H) FoldingRangeTask {
	id := buffer.get().id
	version := host.buffer_version(id)
	current_servers := host.current_servers(id)
	mut data := if id in store.lsp_data { store.lsp_data[id].clone() } else { LspData{buffer_version: version.clone()} }
	mut servers_to_query := []map[u64]bool{}
	if id in store.lsp_data {
		if !version.changed_since(&data.buffer_version) && data.folding_ranges.len > 0 {
			if missing := missing_servers_to_query(mut data.folding_ranges[0], &current_servers) {
				servers_to_query << missing
			} else {
				snapshot := host.snapshot(id)
				values := cached_ranges(&data.folding_ranges[0], &snapshot)
				store.lsp_data[id] = data
				return FoldingRangeTask{ready: true, values: values}
			}
		}
		if data.folding_ranges.len > 0 && data.folding_ranges[0].ranges_update.len > 0 {
			running := &data.folding_ranges[0].ranges_update[0]
			covered := servers_to_query.len == 0 || subset(&servers_to_query[0], &running.servers)
			if !version.changed_since(&running.version) && covered {
				shared := running.task.clone()
				store.lsp_data[id] = data
				return FoldingRangeTask{shared: [shared]}
			}
		}
	}
	if version.changed_since(&data.buffer_version) { data = LspData{buffer_version: version.clone()} }
	if data.folding_ranges.len == 0 { data.folding_ranges << FoldingRangeData{} }
	fetch_id := C.zed_folding_next_fetch_id()
	queried_servers := if servers_to_query.len > 0 { servers_to_query[0].clone() } else { current_servers.clone() }
	state := arc.new(FetchState{
		handle: host.create_fetch_task(fetch_id)
		jobs: [FetchJob{
			buffer: buffer.clone()
			fetch_id: fetch_id
			query_version: version.clone()
			queried_servers: queried_servers.clone()
			for_servers: servers_to_query
		}]
	})
	data.folding_ranges[0].ranges_update = [RunningFetch{fetch_id, version.clone(), queried_servers, state.clone()}]
	store.lsp_data[id] = data
	// The scheduler receives only a weak registration. Owning task handles and
	// the cache keep the future alive, so dropping both cancels pending work.
	host.schedule_fetch(state.downgrade())
	return FoldingRangeTask{shared: [state]}
}

fn take_finished(mut data FoldingRangeData, fetch_id u64) bool {
	if data.ranges_update.len == 0 || data.ranges_update[0].id != fetch_id { return false }
	data.ranges_update.clear()
	return true
}

pub fn await_task[H](task FoldingRangeTask, mut host H) []LspFoldingRange {
	defer { drop_owned(task) }
	if task.ready { return task.values.clone() }
	weak := task.shared[0].downgrade()
	host.wait_for_fetch(&weak)
	state := task.shared[0].get()
	assert state.completed, 'executor returned before shared folding fetch completed'
	if state.failed { return []LspFoldingRange{} }
	return state.values.clone()
}

// Called by the context executor for one scheduled future. Context operations
// are serialized, as in GPUI; only this boundary mutates shared future state.
pub fn execute_fetch[H](weak &arc.Weak[FetchState], mut store LspStore, mut host H) bool {
	owner := weak.upgrade() or { return false }
	defer { drop_owned(owner) }
	mut state := unsafe { owner.get() }
	if state.started || state.completed { return false }
	state.started = true
	job := state.jobs.pop()
	defer { drop_owned(job) }
	values := run_fetch(&job, mut store, mut host) or {
		state.failed = true
		state.error_message = err.msg().clone()
		state.completed = true
		return true
	}
	state.values = values
	state.completed = true
	return true
}

fn run_fetch[H](job &FetchJob, mut store LspStore, mut host H) ![]LspFoldingRange {
	host.delay_milliseconds(30)
	if !host.store_update_allowed() { return error('LSP store was dropped') }
	fetched := store.fetch_folding_ranges_for_buffer(&job.buffer, &job.for_servers, mut host) or {
		id := job.buffer.get().id
		if id in store.lsp_data && store.lsp_data[id].folding_ranges.len > 0 {
			take_finished(mut store.lsp_data[id].folding_ranges[0], job.fetch_id)
		}
		return error('fetching folding ranges: ${err.msg()}')
	}
	if !host.store_update_allowed() { return error('LSP store was dropped') }
	return complete_fetch(job, &fetched, mut store, mut host)
}

pub fn complete_fetch[H](job &FetchJob, fetched &Fetched, mut store LspStore, mut host H) []LspFoldingRange {
	id := job.buffer.get().id
	version := host.buffer_version(id)
	mut data := latest_data(&store, id, &version)
	if data.folding_ranges.len == 0 { data.folding_ranges << FoldingRangeData{} }
	if take_finished(mut data.folding_ranges[0], job.fetch_id) && fetched.available {
		if data.buffer_version.equal(&job.query_version) {
			for server, ranges in fetched.ranges { data.folding_ranges[0].ranges[server] = ranges.clone() }
			for server, _ in job.queried_servers { data.folding_ranges[0].fetched_servers[server] = true }
		} else if !data.buffer_version.changed_since(&job.query_version) {
			data.buffer_version = job.query_version.clone()
			data.folding_ranges[0].ranges = fetched.ranges.clone()
			data.folding_ranges[0].fetched_servers = job.queried_servers.clone()
		}
	}
	snapshot := host.snapshot(id)
	values := cached_ranges(&data.folding_ranges[0], &snapshot)
	store.lsp_data[id] = data
	return values
}
