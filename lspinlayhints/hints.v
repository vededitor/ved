module lspinlayhints

import sync.arc

pub const max_rows_in_a_chunk = u32(50)
pub struct Anchor {pub: id u64}
pub struct AnchorRange {pub: start Anchor end Anchor}
pub struct Point {pub: row u32 column u32}
pub struct PointRange {pub: start Point end Point}
pub struct RowChunk {pub: id int start_row u32 end_row u32}
pub enum ResolveState { unresolved resolving resolved }
// Payloads, persistent anchors, row chunks and wire formats belong to sibling
// modules. Their native leases and typed adapters preserve those boundaries.
pub struct HintData implements Drop {pub: id u64 release fn(u64)=no_release mut: closed bool}
pub struct Buffer implements Drop {pub: id u64 release fn(u64)=no_release mut: closed bool}
pub struct SnapshotHandle implements Drop {pub: id u64 release fn(u64)=no_release mut: closed bool}
pub struct ServerHandle implements Drop {pub: id u64 release fn(u64)=no_release mut: closed bool}
pub struct TaskHandle implements Drop {pub: id u64 release fn(u64)=no_release mut: closed bool}
fn no_release(_ u64) {}
pub fn (mut value HintData) drop() {if !value.closed {value.closed=true;value.release(value.id)}}
pub fn (mut value Buffer) drop() {if !value.closed {value.closed=true;value.release(value.id)}}
pub fn (mut value SnapshotHandle) drop() {if !value.closed {value.closed=true;value.release(value.id)}}
pub fn (mut value ServerHandle) drop() {if !value.closed {value.closed=true;value.release(value.id)}}
pub fn (mut value TaskHandle) drop() {if !value.closed {value.closed=true;value.release(value.id)}}
pub struct Snapshot {pub: length u64 owner arc.Arc[SnapshotHandle]=arc.new(SnapshotHandle{})}
pub struct InlayHint implements IClone {
pub:
	position Anchor
	data arc.Arc[HintData]=arc.new(HintData{})
pub mut:
	resolve_state ResolveState
}
pub struct HintEntry implements IClone {pub: id u64 pub mut: hint InlayHint}
pub struct ServerHints implements IClone {pub: server_id u64 pub mut: entries []HintEntry}
pub struct Cache implements IClone {pub mut: servers []ServerHints}
fn (cache &Cache) server_index(server u64) ?int {for i in 0..cache.servers.len {if cache.servers[i].server_id==server {return i}};return none}
pub fn (cache &Cache) entries_for(server u64) ?[]HintEntry {i:=cache.server_index(server) or {return none};return cache.servers[i].entries.clone()}
fn (mut cache Cache) remove_server(server u64) {i:=cache.server_index(server) or {return};cache.servers.delete(i)}
fn (mut cache Cache) set_server(server u64,entries []HintEntry) {
	if i:=cache.server_index(server) {cache.servers[i].entries=entries}
	else {cache.servers<<ServerHints{server,entries}}
}
pub struct ChunkCache implements IClone {pub mut: present bool cache Cache}
// A separate presence bit expresses Option<Shared<Task>> without extracting an
// owning optional field. An absent slot has an inert Arc with no native lease.
pub struct FetchSlot implements IClone {pub mut: present bool task arc.Arc[TaskHandle]=arc.new(TaskHandle{})}
pub struct HintForId {pub: chunk_id int server_id u64 position int}
pub struct BufferInlayHints implements IClone {
pub mut:
	chunks []RowChunk
	hints_by_chunks []ChunkCache
	fetches_by_chunks []FetchSlot
	hints_by_id map[u64]HintForId
	pending_refreshes map[u64]bool
	work_end_refreshes map[u64]bool
	fetched_servers map[u64]bool
	hint_resolves map[u64]arc.Arc[TaskHandle]
}
pub enum InvalidationKind { refresh_requested buffer_edited none }
// Refresh requests invalidate lazily on the next query; edits invalidate all
// affected hints after debounce. Opening/scrolling/settings changes only add or
// redisplay cached hints, including kind filtering and the editor's hint toggle.
pub struct InvalidationStrategy {pub: kind InvalidationKind server_id u64}
pub fn (strategy InvalidationStrategy) should_invalidate() bool {return strategy.kind in [.refresh_requested,.buffer_edited]}
fn hint_at['a](values &'a []InlayHint,index int) &'a InlayHint {return &(*values)[index]}
fn entry_at['a](values &'a []HintEntry,index int) &'a HintEntry {return &(*values)[index]}
struct HintBatch {mut: values []InlayHint}
struct EntryBatch {mut: values []HintEntry}
pub fn hints_in_range(hints []InlayHint,range &AnchorRange,snapshot &Snapshot,mut host Host) []InlayHint {
	mut owned_hints:=HintBatch{hints}
	defer {for i in 0..owned_hints.values.len {owned_hints.values[i].data.drop()}}
	if !host.anchor_valid(snapshot,range.start) || !host.anchor_valid(snapshot,range.end) {return []InlayHint{}}
	start:=host.anchor_offset(snapshot,range.start)
	end:=host.anchor_offset(snapshot,range.end)
	inclusive_end:=end==snapshot.length
	mut output:=[]InlayHint{}
	for i in 0..owned_hints.values.len {
		hint:=hint_at(&owned_hints.values,i)
		if !host.anchor_valid(snapshot,hint.position) {continue}
		offset:=host.anchor_offset(snapshot,hint.position)
		before_end:=if inclusive_end {offset<=end} else {offset<end}
		if offset>=start && before_end {output<<hint.clone()}
	}
	return output
}
pub fn (data &BufferInlayHints) str() string {
	return 'BufferInlayHints { buffer_chunks: ${data.chunks}, hints_by_chunks: ${data.hints_by_chunks}, fetches_by_chunks: ${data.fetches_by_chunks}, hints_by_id: ${data.hints_by_id}, .. }'
}
pub fn new(buffer &arc.Arc[Buffer],mut host Host) BufferInlayHints {
	chunks:=host.row_chunks(buffer.get().id,max_rows_in_a_chunk)
	count:=chunks.len
	return BufferInlayHints{chunks:chunks,hints_by_chunks:[]ChunkCache{len:count},fetches_by_chunks:[]FetchSlot{len:count}}
}
pub fn (data &BufferInlayHints) applicable_chunks(ranges &[]PointRange,mut host Host) []RowChunk {return host.applicable_chunks(&data.chunks,ranges)}
pub struct CachedChunk['a] {owner &'a BufferInlayHints chunk int}
pub fn (view &CachedChunk['a]) get['a]() Cache {return view.owner.hints_by_chunks[view.chunk].cache.clone()}
pub struct CachedHint['a] {owner &'a BufferInlayHints pointer HintForId server int}
pub fn (view &CachedHint['a]) get['a]() InlayHint {
	return view.owner.hints_by_chunks[view.pointer.chunk_id].cache.servers[view.server].entries[view.pointer.position].hint.clone()
}
pub struct MutableHint['a] {mut: owner &'a BufferInlayHints pointer HintForId server int}
pub fn (view &MutableHint['a]) get['a]() InlayHint {
	return view.owner.hints_by_chunks[view.pointer.chunk_id].cache.servers[view.server].entries[view.pointer.position].hint.clone()
}
pub fn (mut view MutableHint['a]) replace['a](hint InlayHint) {
	view.owner.hints_by_chunks[view.pointer.chunk_id].cache.servers[view.server].entries[view.pointer.position].hint=hint
}
pub fn (mut view MutableHint['a]) set_resolve_state['a](state ResolveState) {
	view.owner.hints_by_chunks[view.pointer.chunk_id].cache.servers[view.server].entries[view.pointer.position].hint.resolve_state=state
}
pub struct MutableFetch['a] {mut: owner &'a BufferInlayHints chunk int}
pub fn (view &MutableFetch['a]) get['a]() FetchSlot {return view.owner.fetches_by_chunks[view.chunk].clone()}
pub fn (mut view MutableFetch['a]) replace['a](slot FetchSlot) {view.owner.fetches_by_chunks[view.chunk]=slot}
// Views borrow the owner directly. Reads return independent owning containers
// with cloned payload Arcs: current V does not reject every escaped reference
// obtained through an interior-array getter. Mutations therefore stay within
// the scoped view's setter/replacement methods and write through to the cache.
pub fn (data &'a BufferInlayHints) cached_hints['a](chunk RowChunk) ?CachedChunk['a] {
	if !data.hints_by_chunks[chunk.id].present {return none}
	return CachedChunk['a]{data,chunk.id}
}
pub fn (mut data BufferInlayHints) fetched_hints['a](chunk RowChunk) MutableFetch['a] {return MutableFetch['a]{&data,chunk.id}}
pub fn (mut data BufferInlayHints) remove_server_data(server u64) {
	data.remove_hints_for_server(server)
	data.pending_refreshes.delete(server)
	data.work_end_refreshes.delete(server)
}
fn (data &BufferInlayHints) pointer_for_id(id u64,hide_pending bool) ?HintForId {
	pointer:=data.hints_by_id[id] or {return none}
	if hide_pending && pointer.server_id in data.pending_refreshes {return none}
	if pointer.chunk_id<0 || pointer.chunk_id>=data.hints_by_chunks.len {return none}
	chunk:=&data.hints_by_chunks[pointer.chunk_id]
	if !chunk.present {return none}
	server:=chunk.cache.server_index(pointer.server_id) or {return none}
	if pointer.position<0 || pointer.position>=chunk.cache.servers[server].entries.len {return none}
	assert chunk.cache.servers[server].entries[pointer.position].id==id, 'Invalid pointer ${pointer}'
	return pointer
}
pub fn (data &'a BufferInlayHints) cached_hint['a](id u64) ?CachedHint['a] {
	pointer:=data.pointer_for_id(id,true) or {return none}
	server:=data.hints_by_chunks[pointer.chunk_id].cache.server_index(pointer.server_id) or {return none}
	return CachedHint['a]{data,pointer,server}
}
pub fn (mut data BufferInlayHints) mark_refresh_pending(server u64) {
	data.pending_refreshes[server]=true
	data.work_end_refreshes[server]=true
}
// Work completion may generate hints without an explicit refresh. Servers such
// as rust-analyzer report work after every save, so only the first completion
// per server refreshes until the buffer changes. Explicit refresh counts too.
pub fn (mut data BufferInlayHints) mark_refresh_pending_on_work_end(server u64) bool {
	if server in data.work_end_refreshes {return false}
	data.work_end_refreshes[server]=true
	data.pending_refreshes[server]=true
	return true
}
pub fn (mut data BufferInlayHints) clear() {
	data.hints_by_chunks=[]ChunkCache{len:data.chunks.len}
	data.fetches_by_chunks=[]FetchSlot{len:data.chunks.len}
	data.hints_by_id.clear()
	data.hint_resolves.clear()
	data.pending_refreshes.clear()
	data.work_end_refreshes.clear()
	data.fetched_servers.clear()
}
fn (data &BufferInlayHints) ids_for_server(chunk int,server u64) []u64 {
	mut ids:=[]u64{}
	if data.hints_by_chunks[chunk].present {
		if index:=data.hints_by_chunks[chunk].cache.server_index(server) {
			for i in 0..data.hints_by_chunks[chunk].cache.servers[index].entries.len {ids<<data.hints_by_chunks[chunk].cache.servers[index].entries[i].id}
		}
	}
	return ids
}
pub fn (mut data BufferInlayHints) insert_new_hints(chunk RowChunk,server u64,new_hints []HintEntry) {
	mut owned_hints:=EntryBatch{new_hints}
	defer {for i in 0..owned_hints.values.len {owned_hints.values[i].hint.data.drop()}}
	data.hints_by_chunks[chunk.id].present=true
	// A response covers the whole chunk and replaces this server's prior hints.
	// Appending a concurrent refresh response would duplicate hints with new IDs.
	for stale_id in data.ids_for_server(chunk.id,server) {
		data.hints_by_id.delete(stale_id)
		data.hint_resolves.delete(stale_id)
	}
	data.hints_by_chunks[chunk.id].cache.remove_server(server)
	mut inserted:=[]HintEntry{}
	for i in 0..owned_hints.values.len {
		item:=entry_at(&owned_hints.values,i)
		if item.id !in data.hints_by_id {
			data.hints_by_id[item.id]=HintForId{chunk.id,server,inserted.len}
			inserted<<item.clone()
		}
	}
	data.hints_by_chunks[chunk.id].cache.set_server(server,inserted)
	data.fetches_by_chunks[chunk.id]=FetchSlot{}
}
pub fn (mut data BufferInlayHints) hint_for_id['a](id u64) ?MutableHint['a] {
	pointer:=data.pointer_for_id(id,false) or {return none}
	server:=data.hints_by_chunks[pointer.chunk_id].cache.server_index(pointer.server_id) or {return none}
	return MutableHint['a]{&data,pointer,server}
}
// Consume a pending refresh once. The first querier removes this server's hints;
// concurrent queriers share the replacement fetch instead of invalidating again.
pub fn (mut data BufferInlayHints) invalidate_for_server_refresh(server u64) bool {
	if server !in data.pending_refreshes {return false}
	data.pending_refreshes.delete(server)
	data.remove_hints_for_server(server)
	return true
}
pub fn (mut data BufferInlayHints) invalidate_for_chunk(chunk RowChunk) {
	data.fetches_by_chunks[chunk.id]=FetchSlot{}
	if data.hints_by_chunks[chunk.id].present {
		for i in 0..data.hints_by_chunks[chunk.id].cache.servers.len {
			server:=data.hints_by_chunks[chunk.id].cache.servers[i].server_id
			for id in data.ids_for_server(chunk.id,server) {data.hints_by_id.delete(id);data.hint_resolves.delete(id)}
		}
		data.hints_by_chunks[chunk.id]=ChunkCache{}
	}
}
pub fn (mut data BufferInlayHints) remove_hints_for_server(server u64) {
	for i in 0..data.hints_by_chunks.len {
		if data.hints_by_chunks[i].present && data.hints_by_chunks[i].cache.server_index(server)!=none {
			for id in data.ids_for_server(i,server) {data.hints_by_id.delete(id);data.hint_resolves.delete(id)}
			data.hints_by_chunks[i].cache.remove_server(server)
			data.fetches_by_chunks[i]=FetchSlot{}
		}
	}
	data.fetched_servers.delete(server)
}
pub struct Version implements IClone {pub: clocks map[u64]u64}
pub struct ProtoHint {pub: id u64}
pub struct NativeLspHint {pub: id u64}
pub struct ResolveRequest {pub: project_id u64 buffer_id u64 server_id u64 hint ?ProtoHint version Version}
pub struct ResolveResponse {pub: hint ?ProtoHint version Version}
pub enum ResolveKind { remote local }
pub struct ResolveJob {
pub:
	kind ResolveKind
	hint InlayHint
	buffer arc.Arc[Buffer]
	server_id u64
	request ResolveRequest
	server arc.Arc[ServerHandle]=arc.new(ServerHandle{})
	snapshot Snapshot
	timeout int
}
pub struct ResolveTask {pub: ready bool hint InlayHint task arc.Arc[TaskHandle]=arc.new(TaskHandle{})}
pub struct LspStore {pub mut: buffers map[u64]BufferInlayHints}
pub interface Host {
mut:
	anchor_valid(snapshot &Snapshot,anchor Anchor) bool
	anchor_offset(snapshot &Snapshot,anchor Anchor) u64
	row_chunks(buffer u64,max_rows u32) []RowChunk
	applicable_chunks(chunks &[]RowChunk,ranges &[]PointRange) []RowChunk
	can_resolve(buffer u64,server u64) bool
	upstream_project() ?u64
	version(buffer u64) Version
	project_to_proto(hint InlayHint) ProtoHint
	schedule(job ResolveJob) arc.Arc[TaskHandle]
	await_task(task_id u64) !InlayHint
	local_server(buffer u64,server u64) ?arc.Arc[ServerHandle]
	snapshot(buffer u64) Snapshot
	request_timeout() int
	request_remote(request ResolveRequest) !ResolveResponse
	wait_for_hints_version(hint ProtoHint,version &Version,buffer u64) !
	proto_to_project(hint ProtoHint) !InlayHint
	project_to_lsp(hint InlayHint,snapshot_id u64) !NativeLspHint
	request_local(server u64,hint NativeLspHint,timeout int) !NativeLspHint
	lsp_to_project(hint NativeLspHint,origin Anchor,snapshot_id u64,server u64,state ResolveState,resolve bool) !InlayHint
	emit_refresh(server u64)
	downstream_refresh(server u64) !
	decode_buffer_id(raw u64) !u64
	existing_buffer(id u64) !arc.Arc[Buffer]
	log_error(message string)
}
pub fn (store &LspStore) resolve_inlay_hint(hint InlayHint,buffer arc.Arc[Buffer],server u64,mut host Host) ResolveTask {
	mut original:=hint
	if !host.can_resolve(buffer.get().id,server) {original.resolve_state=.resolved;return ResolveTask{ready:true,hint:original}}
	if project:=host.upstream_project() {
		request:=ResolveRequest{project,buffer.get().id,server,host.project_to_proto(original.clone()),host.version(buffer.get().id)}
		return ResolveTask{task:host.schedule(ResolveJob{kind:.remote,hint:original,buffer:buffer,server_id:server,request:request})}
	}
	server_handle:=host.local_server(buffer.get().id,server) or {return ResolveTask{ready:true,hint:original}}
	snapshot:=host.snapshot(buffer.get().id)
	return ResolveTask{task:host.schedule(ResolveJob{kind:.local,hint:original,buffer:buffer,server_id:server,server:server_handle,snapshot:snapshot,timeout:host.request_timeout()})}
}
pub fn run_resolve(job ResolveJob,mut host Host) !InlayHint {
	mut owned:=job
	// Native calls receive independent owned payloads. Keep the captured owners
	// through the await and close them on success, failure or cancellation.
	defer {owned.buffer.drop();owned.server.drop();owned.snapshot.owner.drop();owned.hint.data.drop()}
	if owned.kind==.remote {
		request:=ResolveRequest{owned.request.project_id,owned.request.buffer_id,owned.request.server_id,owned.request.hint,owned.request.version.clone()}
		response:=host.request_remote(request) or {return error('inlay hints proto request: '+err.msg())}
		resolved:=response.hint or {return owned.hint.clone()}
		host.wait_for_hints_version(resolved,&response.version,owned.buffer.get().id)!
		return host.proto_to_project(resolved) or {return error('inlay hints proto resolve response conversion: '+err.msg())}
	}
	origin:=owned.hint.position
	request:=host.project_to_lsp(owned.hint.clone(),owned.snapshot.owner.get().id)!
	resolved:=host.request_local(owned.server.get().id,request,owned.timeout) or {return error('inlay hint resolve LSP request: '+err.msg())}
	return host.lsp_to_project(resolved,origin,owned.snapshot.owner.get().id,owned.server_id,.resolved,false)
}
pub fn await_resolution(task &ResolveTask,mut host Host) !InlayHint {
	if task.ready {return task.hint.clone()}
	return host.await_task(task.task.get().id)
}
// Mark every buffer for lazy invalidation, notify observers, and forward the
// refresh downstream. The native sender assigns the sibling wire request ID.
pub fn (mut store LspStore) refresh_inlay_hints(server u64,mut host Host) {
	store.mark_inlay_hints_refresh_pending(server,mut host)
	host.downstream_refresh(server) or {host.log_error('sending refresh inlay hints downstream: '+err.msg())}
}
pub fn (mut store LspStore) mark_inlay_hints_refresh_pending(server u64,mut host Host) {
	for id in store.buffers.keys() {store.buffers[id].mark_refresh_pending(server)}
	host.emit_refresh(server)
}
// Work-end refresh uses the same per-server rate limit as the cache itself.
pub fn (mut store LspStore) refresh_inlay_hints_on_work_end(server u64,mut host Host) {
	mut marked:=false
	for id in store.buffers.keys() {changed:=store.buffers[id].mark_refresh_pending_on_work_end(server);marked=marked||changed}
	if marked {host.emit_refresh(server)}
}
pub fn handle_refresh_inlay_hints(mut store LspStore,server u64,mut host Host) {store.refresh_inlay_hints(server,mut host)}
pub fn handle_resolve_inlay_hint(store &LspStore,request ResolveRequest,mut host Host) !ResolveResponse {
	proto:=request.hint or {panic('incorrect protobuf resolve inlay hint message: missing the inlay hint')}
	id:=host.decode_buffer_id(request.buffer_id)!
	mut buffer:=host.existing_buffer(id)!
	defer {buffer.drop()}
	host.wait_for_hints_version(proto,&request.version,buffer.get().id)!
	hint:=host.proto_to_project(proto) or {return error('resolved proto inlay hint conversion: '+err.msg())}
	mut task:=store.resolve_inlay_hint(hint,buffer.clone(),request.server_id,mut host)
	defer {task.task.drop()}
	resolved:=await_resolution(&task,mut host) or {return error('inlay hints fetch: '+err.msg())}
	return ResolveResponse{host.project_to_proto(resolved),host.version(buffer.get().id)}
}
