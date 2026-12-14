module lspinlayhints

import sync.arc

#include "@VMODROOT/modules/project/lspinlayhints/lease_probe.h"
fn C.inlay_probe_reset()
fn C.inlay_probe_release(u64)
fn C.inlay_probe_count(u64) u32
fn release_native(id u64) {C.inlay_probe_release(id)}
fn hint(position u64,payload u64) InlayHint {return InlayHint{position:Anchor{position},data:arc.new(HintData{id:payload,release:release_native})}}
fn buffer() arc.Arc[Buffer] {return arc.new(Buffer{id:1,release:release_native})}
fn snapshot() Snapshot {return Snapshot{100,arc.new(SnapshotHandle{id:2,release:release_native})}}
struct FakeHost {
mut:
	invalid map[u64]bool
	max_rows u32
	capable bool=true
	remote bool
	local_available bool=true
	jobs []ResolveJob
	remote_reply ResolveResponse
	remote_error bool
	decode_error bool
	wait_error bool
	local_error bool
	project_to_lsp_error bool
	waits []u64
	request_ids []u64
	origins []u64
	refreshes []u64
	downstream []u64
	downstream_error bool
	logs []string
	await_hint_id u64=90
}
fn (host &FakeHost) anchor_valid(_ &Snapshot,anchor Anchor) bool {return anchor.id !in host.invalid}
fn (_ &FakeHost) anchor_offset(_ &Snapshot,anchor Anchor) u64 {return anchor.id}
fn (mut host FakeHost) row_chunks(_ u64,max_rows u32) []RowChunk {host.max_rows=max_rows;return [RowChunk{0,0,50},RowChunk{1,50,100}]}
fn (_ &FakeHost) applicable_chunks(chunks &[]RowChunk,ranges &[]PointRange) []RowChunk {
	mut result:=[]RowChunk{}
	for chunk in *chunks {for range in *ranges {if range.end.row>=chunk.start_row && range.start.row<chunk.end_row {result<<chunk;break}}}
	return result
}
fn (host &FakeHost) can_resolve(_ u64,_ u64) bool {return host.capable}
fn (host &FakeHost) upstream_project() ?u64 {return if host.remote {?u64(8)} else {none}}
fn (_ &FakeHost) version(_ u64) Version {return Version{clocks:{u64(1):u64(7)}}}
fn (_ &FakeHost) project_to_proto(hint InlayHint) ProtoHint {return ProtoHint{hint.data.get().id}}
fn (mut host FakeHost) schedule(job ResolveJob) arc.Arc[TaskHandle] {host.jobs<<job;return arc.new(TaskHandle{id:3,release:release_native})}
fn (host &FakeHost) await_task(_ u64) !InlayHint {return hint(20,host.await_hint_id)}
fn (host &FakeHost) local_server(_ u64,_ u64) ?arc.Arc[ServerHandle] {if !host.local_available {return none};return arc.new(ServerHandle{id:4,release:release_native})}
fn (_ &FakeHost) snapshot(_ u64) Snapshot {return snapshot()}
fn (_ &FakeHost) request_timeout() int {return 35}
fn (mut host FakeHost) request_remote(request ResolveRequest) !ResolveResponse {
	host.request_ids<<request.server_id
	if host.remote_error {return error('rpc failed')}
	return ResolveResponse{host.remote_reply.hint,Version{clocks:host.remote_reply.version.clocks.clone()}}
}
fn (mut host FakeHost) wait_for_hints_version(proto ProtoHint,_ &Version,_ u64) ! {host.waits<<proto.id;if host.wait_error {return error('version failed')}}
fn (host &FakeHost) proto_to_project(proto ProtoHint) !InlayHint {if host.decode_error {return error('decode failed')};return hint(20,proto.id)}
fn (host &FakeHost) project_to_lsp(value InlayHint,_ u64) !NativeLspHint {if host.project_to_lsp_error {return error('encode failed')};return NativeLspHint{value.data.get().id}}
fn (mut host FakeHost) request_local(server u64,value NativeLspHint,timeout int) !NativeLspHint {assert timeout==35;host.request_ids<<server;if host.local_error {return error('local failed')};return NativeLspHint{value.id+1}}
fn (mut host FakeHost) lsp_to_project(value NativeLspHint,origin Anchor,_ u64,server u64,state ResolveState,resolve bool) !InlayHint {
	assert server==5 && state==.resolved && !resolve
	host.origins<<origin.id
	mut output:=hint(origin.id,value.id)
	output.resolve_state=state
	return output
}
fn (mut host FakeHost) emit_refresh(server u64) {host.refreshes<<server}
fn (mut host FakeHost) downstream_refresh(server u64) ! {host.downstream<<server;if host.downstream_error {return error('send failed')}}
fn (_ &FakeHost) decode_buffer_id(raw u64) !u64 {if raw==0 {return error('bad buffer')};return raw}
fn (_ &FakeHost) existing_buffer(_ u64) !arc.Arc[Buffer] {return buffer()}
fn (mut host FakeHost) log_error(message string) {host.logs<<message}
fn start_job(store &LspStore,value InlayHint,mut host FakeHost) ResolveJob {
	mut task:=store.resolve_inlay_hint(value,buffer(),5,mut host)
	defer {task.task.drop()}
	return host.jobs.pop()
}

fn test_range_uses_half_open_bounds_except_end_of_buffer_and_rejects_invalid_anchors() {
	mut host:=FakeHost{invalid:{u64(55):true}}
	snap:=snapshot()
	result:=hints_in_range([hint(9,10),hint(10,11),hint(20,12),hint(55,13),hint(100,14)],&AnchorRange{Anchor{10},Anchor{20}},&snap,mut host)
	assert result.len==1 && result[0].position.id==10
	end:=hints_in_range([hint(99,15),hint(100,16)],&AnchorRange{Anchor{99},Anchor{100}},&snap,mut host)
	assert end.len==2
	assert hints_in_range([hint(60,17)],&AnchorRange{Anchor{55},Anchor{100}},&snap,mut host).len==0
	assert InvalidationStrategy{kind:.buffer_edited}.should_invalidate()
	assert !InvalidationStrategy{kind:.none}.should_invalidate()
}
fn test_chunk_replacement_deduplicates_ids_and_releases_stale_resolves_and_fetches() {
	C.inlay_probe_reset()
	mut host:=FakeHost{}
	buf:=buffer()
	mut data:=new(&buf,mut host)
	assert host.max_rows==50 && data.hints_by_chunks.len==2
	assert data.applicable_chunks(&[PointRange{Point{70,0},Point{71,0}}],mut host)==[RowChunk{1,50,100}]
	chunk:=RowChunk{id:0}
	data.insert_new_hints(chunk,5,[HintEntry{10,hint(1,10)},HintEntry{11,hint(2,11)}])
	data.hint_resolves[10]=arc.new(TaskHandle{id:30,release:release_native})
	{
		mut view:=data.fetched_hints(chunk)
		view.replace(FetchSlot{true,arc.new(TaskHandle{id:31,release:release_native})})
	}
	data.insert_new_hints(RowChunk{id:1},6,[HintEntry{20,hint(3,20)}])
	data.insert_new_hints(chunk,5,[HintEntry{12,hint(4,12)},HintEntry{12,hint(5,13)},HintEntry{20,hint(6,14)}])
	assert 10 !in data.hints_by_id && 11 !in data.hints_by_id && 10 !in data.hint_resolves
	assert data.hints_by_chunks[0].cache.servers[0].entries.len==1 && data.hints_by_id[12].position==0
	assert !data.fetches_by_chunks[0].present && C.inlay_probe_count(30)==1 && C.inlay_probe_count(31)==1
	assert (data.cached_hint(12) or {panic('missing')}).get().data.get().id==12
	assert C.inlay_probe_count(10)==1, 'old hint 10: ${C.inlay_probe_count(10)}'
	assert C.inlay_probe_count(11)==1, 'old hint 11: ${C.inlay_probe_count(11)}'
}
fn test_pending_refresh_hides_cached_hint_but_mutable_lookup_remains_and_invalidation_is_once() {
	mut host:=FakeHost{}
	buf:=buffer()
	mut data:=new(&buf,mut host)
	data.insert_new_hints(RowChunk{id:0},5,[HintEntry{10,hint(1,10)}])
	data.mark_refresh_pending(5)
	assert data.cached_hint(10)==none
	{
		mut view:=data.hint_for_id(10) or {panic('missing')}
		view.set_resolve_state(.resolved)
	}
	assert data.hints_by_chunks[0].cache.servers[0].entries[0].hint.resolve_state==.resolved
	assert data.invalidate_for_server_refresh(5) && !data.invalidate_for_server_refresh(5)
	assert data.cached_hint(10)==none && !data.mark_refresh_pending_on_work_end(5)
	data.clear()
	assert data.mark_refresh_pending_on_work_end(5)
	data.remove_server_data(5)
	assert 5 !in data.pending_refreshes && 5 !in data.work_end_refreshes
}
fn owned_hint_from_local_cache() InlayHint {
	mut data:=BufferInlayHints{hints_by_chunks:[]ChunkCache{len:1},fetches_by_chunks:[]FetchSlot{len:1}}
	data.insert_new_hints(RowChunk{id:0},5,[HintEntry{9,hint(7,70)}])
	return (data.cached_hint(9) or {panic('missing hint')}).get()
}
fn owned_chunk_from_local_cache() Cache {
	mut data:=BufferInlayHints{hints_by_chunks:[]ChunkCache{len:1},fetches_by_chunks:[]FetchSlot{len:1}}
	data.insert_new_hints(RowChunk{id:0},5,[HintEntry{9,hint(7,71)}])
	return (data.cached_hints(RowChunk{id:0}) or {panic('missing chunk')}).get()
}
fn owned_entries_from_local_cache() []HintEntry {
	cache:=Cache{servers:[ServerHints{5,[HintEntry{9,hint(7,72)}]}]}
	return cache.entries_for(5) or {panic('missing entries')}
}
fn owned_fetch_from_local_cache() FetchSlot {
	mut data:=BufferInlayHints{hints_by_chunks:[]ChunkCache{len:1},fetches_by_chunks:[FetchSlot{true,arc.new(TaskHandle{id:73,release:release_native})}]}
	view:=data.fetched_hints(RowChunk{id:0})
	return view.get()
}
fn test_owned_getters_outlive_cache_and_scoped_replacement_writes_through() {
	C.inlay_probe_reset()
	{
		hint:=owned_hint_from_local_cache()
		assert hint.position.id==7 && hint.data.get().id==70 && hint.data.strong_count()==1
		assert C.inlay_probe_count(70)==0
	}
	assert C.inlay_probe_count(70)==1
	{
		cache:=owned_chunk_from_local_cache()
		assert cache.servers[0].entries[0].hint.data.get().id==71
		assert cache.servers[0].entries[0].hint.data.strong_count()==1
	}
	assert C.inlay_probe_count(71)==1
	{
		entries:=owned_entries_from_local_cache()
		assert entries.len==1 && entries[0].hint.data.get().id==72 && entries[0].hint.data.strong_count()==1
	}
	assert C.inlay_probe_count(72)==1
	{
		slot:=owned_fetch_from_local_cache()
		assert slot.present && slot.task.get().id==73 && slot.task.strong_count()==1
	}
	assert C.inlay_probe_count(73)==1
	mut data:=BufferInlayHints{hints_by_chunks:[]ChunkCache{len:1},fetches_by_chunks:[]FetchSlot{len:1}}
	data.insert_new_hints(RowChunk{id:0},5,[HintEntry{9,hint(7,74)}])
	{
		mut view:=data.hint_for_id(9) or {panic('missing mutable hint')}
		mut replacement:=view.get()
		replacement.resolve_state=.resolved
		view.replace(replacement)
	}
	assert data.hints_by_chunks[0].cache.servers[0].entries[0].hint.resolve_state==.resolved
	data.remove_server_data(5)
	assert C.inlay_probe_count(74)==1
}
fn test_chunk_and_server_invalidation_keep_unrelated_hints_and_clear_all_shared_owners() {
	C.inlay_probe_reset()
	mut host:=FakeHost{}
	buf:=buffer()
	mut data:=new(&buf,mut host)
	data.insert_new_hints(RowChunk{id:0},5,[HintEntry{10,hint(1,10)}])
	data.insert_new_hints(RowChunk{id:1},6,[HintEntry{20,hint(2,20)}])
	data.fetched_servers[5]=true
	data.fetched_servers[6]=true
	data.remove_hints_for_server(5)
	assert data.cached_hint(10)==none && data.cached_hint(20)!=none && 5 !in data.fetched_servers
	data.hint_resolves[20]=arc.new(TaskHandle{id:32,release:release_native})
	data.invalidate_for_chunk(RowChunk{id:1})
	assert data.cached_hints(RowChunk{id:1})==none && C.inlay_probe_count(32)==1
	data.fetches_by_chunks[0]=FetchSlot{true,arc.new(TaskHandle{id:33,release:release_native})}
	data.clear()
	assert C.inlay_probe_count(33)==1 && data.fetched_servers.len==0 && data.hints_by_id.len==0
}
fn test_refresh_is_lazy_rate_limited_per_server_and_forwards_only_explicit_requests() {
	mut host:=FakeHost{downstream_error:true}
	buf:=buffer()
	mut store:=LspStore{buffers:{u64(1):new(&buf,mut host),u64(2):new(&buf,mut host)}}
	store.refresh_inlay_hints_on_work_end(5,mut host)
	store.refresh_inlay_hints_on_work_end(5,mut host)
	assert host.refreshes==[u64(5)] && host.downstream.len==0
	handle_refresh_inlay_hints(mut store,6,mut host)
	assert host.refreshes==[u64(5),6] && host.downstream==[u64(6)]
	assert host.logs==['sending refresh inlay hints downstream: send failed']
	store.buffers[1].clear()
	store.refresh_inlay_hints_on_work_end(5,mut host)
	assert host.refreshes==[u64(5),6,5]
}
fn test_resolution_short_circuits_and_remote_missing_or_decoded_hint() {
	mut host:=FakeHost{capable:false,remote:true}
	store:=LspStore{}
	ready:=store.resolve_inlay_hint(hint(7,40),buffer(),5,mut host)
	assert ready.ready && ready.hint.resolve_state==.resolved && host.jobs.len==0
	host.capable=true
	host.remote=false
	host.local_available=false
	unresolved:=store.resolve_inlay_hint(hint(7,41),buffer(),5,mut host)
	assert unresolved.ready && unresolved.hint.resolve_state==.unresolved
	host.remote=true
	original:=run_resolve(start_job(&store,hint(7,42),mut host),mut host) or {panic(err)}
	assert original.data.get().id==42 && host.waits.len==0
	host.remote_reply=ResolveResponse{hint:ProtoHint{55},version:Version{clocks:{u64(1):u64(8)}}}
	resolved:=run_resolve(start_job(&store,hint(7,43),mut host),mut host) or {panic(err)}
	assert resolved.data.get().id==55 && host.waits==[u64(55)]
	host.decode_error=true
	if _:=run_resolve(start_job(&store,hint(7,44),mut host),mut host) {assert false} else {assert err.msg()=='inlay hints proto resolve response conversion: decode failed'}
}
fn test_local_resolution_retains_origin_and_native_task_resources_drop() {
	C.inlay_probe_reset()
	mut host:=FakeHost{}
	store:=LspStore{}
	resolved:=run_resolve(start_job(&store,hint(7,60),mut host),mut host) or {panic(err)}
	assert resolved.data.get().id==61 && resolved.position.id==7 && resolved.resolve_state==.resolved
	assert host.origins==[u64(7)] && host.request_ids==[u64(4)]
	assert C.inlay_probe_count(1)==1, 'buffer: ${C.inlay_probe_count(1)}'
	assert C.inlay_probe_count(2)==1, 'snapshot: ${C.inlay_probe_count(2)}'
	assert C.inlay_probe_count(4)==1, 'server: ${C.inlay_probe_count(4)}'
	assert C.inlay_probe_count(3)==1, 'task: ${C.inlay_probe_count(3)}'
	host.local_error=true
	if _:=run_resolve(start_job(&store,hint(8,62),mut host),mut host) {assert false} else {assert err.msg()=='inlay hint resolve LSP request: local failed'}
	assert C.inlay_probe_count(1)==2 && C.inlay_probe_count(2)==2 && C.inlay_probe_count(4)==2
}
fn test_wire_handler_waits_for_version_validates_buffer_and_serializes_current_clock() {
	mut host:=FakeHost{capable:false}
	store:=LspStore{}
	if _:=handle_resolve_inlay_hint(&store,ResolveRequest{buffer_id:0,hint:ProtoHint{80}},mut host) {assert false} else {assert err.msg()=='bad buffer'}
	response:=handle_resolve_inlay_hint(&store,ResolveRequest{buffer_id:1,server_id:5,hint:ProtoHint{80}},mut host) or {panic(err)}
	assert (response.hint or {panic('missing hint')}).id==80 && response.version.clocks=={u64(1):u64(7)}
	assert host.waits==[u64(80)]
	host.wait_error=true
	if _:=handle_resolve_inlay_hint(&store,ResolveRequest{buffer_id:1,hint:ProtoHint{81}},mut host) {assert false} else {assert err.msg()=='version failed'}
}
