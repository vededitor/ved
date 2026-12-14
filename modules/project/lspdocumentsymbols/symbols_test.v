module lspdocumentsymbols
import sync.arc
fn simple_symbol() DocumentSymbol {return DocumentSymbol{name:'Foo',range:PointRange{PointUtf16{0,0},PointUtf16{1,1}},selection_range:PointRange{PointUtf16{0,7},PointUtf16{0,10}}}}
fn test_enriched_and_nested_labels_with_utf16_clipping() {
	snapshot:=Snapshot{text:'  struct Foo {\n  x\n}\n'}
	child:=DocumentSymbol{name:'x',range:PointRange{PointUtf16{1,0},PointUtf16{1,3}},selection_range:PointRange{PointUtf16{1,2},PointUtf16{1,3}}}
	parent:=DocumentSymbol{name:'Foo',range:PointRange{PointUtf16{0,0},PointUtf16{2,1}},selection_range:PointRange{PointUtf16{0,9},PointUtf16{0,12}},children:[child]}
	mut items:=[]OutlineItem{}
	symbols:=[parent]
	flatten_document_symbols(&symbols,&snapshot,0,mut items)
	assert items.len==2 && items[0].depth==0 && items[1].depth==1
	assert *items[0].text.get()=='struct Foo' && items[0].name_ranges==[ByteRange{7,10}]
	assert items[0].source_range_for_text.start.offset==2 && items[0].range.start.bias==.right
	assert *items[1].text.get()=='x'
	unicode:=Snapshot{text:'a😀z'}
	assert unicode.clip_point_utf16(PointUtf16{0,2},.left)==PointUtf16{0,1}
	assert unicode.clip_point_utf16(PointUtf16{0,2},.right)==PointUtf16{0,3}
	assert unicode.clip_point_utf16(PointUtf16{99,0},.left)==PointUtf16{0,4}
	assert unicode.point_utf16_to_offset(PointUtf16{0,3})==5
}
fn test_enrichment_ignores_attributes_and_rejects_mismatches() {
	snapshot:=Snapshot{text:'#[attr]\n  struct Foo\n'}
	name:='Foo'
	label:=enriched_symbol_text(&name,PointUtf16{0,0},PointUtf16{1,9},PointUtf16{1,12},&snapshot) or {panic('missing')}
	assert label.text=='struct Foo'
	wrong:='Other'
	assert enriched_symbol_text(&wrong,PointUtf16{0,0},PointUtf16{1,9},PointUtf16{1,12},&snapshot)==none
	mut items:=[]OutlineItem{}
	symbols:=[DocumentSymbol{name:'\u00a0Foo\rBar\u2003\n\u2002Baz\u2002\n'}]
	empty:=Snapshot{}
	flatten_document_symbols(&symbols,&empty,0,mut items)
	assert *items[0].text.get()=='Foo\rBar Baz'
}
struct FakeHost {
mut:
	clock u64=1
	servers map[u64]bool={u64(1):true}
	jobs []FetchJob
	next u64
	delays []int
	refreshes int
	logs []string
	remote bool
	capable bool=true
	alive bool=true
	batch RemoteBatch
	local []DecodedResponse
	await_error bool
}
fn (mut host FakeHost) version(_ u64) Version {return Version{clocks:{u64(1):host.clock}}}
fn (mut host FakeHost) snapshot(_ u64) Snapshot {return Snapshot{text:'struct Foo {\n}\n'}}
fn (mut host FakeHost) current_servers(_ u64) map[u64]bool {return host.servers.clone()}
fn (mut host FakeHost) next_fetch_id() u64 {host.next++;return host.next}
fn (mut host FakeHost) schedule(job FetchJob) arc.Arc[TaskHandle] {id:=job.fetch_id;host.jobs<<job;return arc.new(TaskHandle{id:id})}
fn (mut host FakeHost) await_symbols(_ &TaskHandle) ![]OutlineItem {if host.await_error {return error('failure')};return []OutlineItem{}}
fn (mut host FakeHost) delay_milliseconds(ms int) {host.delays<<ms}
fn (mut host FakeHost) emit_refresh(_ ?u64) {host.refreshes++}
fn (mut host FakeHost) downstream_refresh(_ ?u64) ! {}
fn (mut host FakeHost) upstream_project() ?u64 {if host.remote {return u64(9)};return none}
fn (mut host FakeHost) capable_for_proto(_ u64) bool {return host.capable}
fn (mut host FakeHost) request_timeout() int {return 10}
fn (mut host FakeHost) request_remote(_ u64,_ u64,_ ?u64,_ int) !RemoteBatch {return host.batch.clone()}
fn (mut host FakeHost) store_alive() bool {return host.alive}
fn (mut host FakeHost) request_local(_ u64,_ ?map[u64]bool) []DecodedResponse {return host.local.clone()}
fn (mut host FakeHost) log_error(message string) {host.logs<<message}
fn clone_job(job &FetchJob) FetchJob {return FetchJob{job.buffer.clone(),job.fetch_id,job.query_version.clone(),job.queried_servers.clone(),if servers:=job.for_servers {?map[u64]bool(servers.clone())} else {none}}}
fn test_cache_deduplicates_inflight_and_fetches_new_servers() {
	mut store:=LspStore{}
	mut host:=FakeHost{local:[DecodedResponse{server_id:1,symbols:[simple_symbol()]}]}
	buffer:=arc.new(Buffer{id:4})
	first:=store.fetch_document_symbols(&buffer,mut host)
	second:=store.fetch_document_symbols(&buffer,mut host)
	assert host.jobs.len==1 && first.task_id()==second.task_id()
	job:=clone_job(&host.jobs[0])
	items:=run_fetch(&job,mut store,mut host) or {panic(err)}
	assert items.len==1 && host.delays==[30]
	cached:=store.fetch_document_symbols(&buffer,mut host)
	assert cached.ready && cached.values.len==1 && host.jobs.len==1
	host.servers[2]=true
	_:=store.fetch_document_symbols(&buffer,mut host)
	assert host.jobs.len==2 && host.jobs[1].queried_servers=={u64(2):true}
	_:=store.fetch_document_symbols(&buffer,mut host)
	assert host.jobs.len==2
}
fn test_refresh_and_stale_completions_do_not_overwrite_newer_versions() {
	mut store:=LspStore{}
	mut host:=FakeHost{local:[DecodedResponse{server_id:1,symbols:[simple_symbol()]}]}
	buffer:=arc.new(Buffer{id:4})
	_:=store.fetch_document_symbols(&buffer,mut host)
	old:=clone_job(&host.jobs[0])
	host.clock=2
	_:=store.fetch_document_symbols(&buffer,mut host)
	new:=clone_job(&host.jobs[1])
	assert (run_fetch(&old,mut store,mut host) or {panic(err)}).len==0
	running_id:=store.lsp_data[4].document_symbols.running_id() or {panic('new fetch must remain pending')}
	assert running_id==new.fetch_id
	assert (run_fetch(&new,mut store,mut host) or {panic(err)}).len==1
	store.refresh_document_symbols(u64(1),mut host)
	assert host.refreshes==1 && store.lsp_data[4].document_symbols.symbols.len==0
	assert store.lsp_data[4].document_symbols.fetched_servers.len==0
}
fn test_remote_partial_errors_and_unavailable_buffers() {
	mut store:=LspStore{}
	mut host:=FakeHost{remote:true,batch:RemoteBatch{available:true,responses:[DecodedResponse{server_id:1,error_message:'bad'},DecodedResponse{server_id:2,symbols:[simple_symbol()]}]}}
	fetched:=store.fetch_document_symbols_for_buffer(4,none,mut host) or {panic(err)}
	assert fetched.available && fetched.symbols.len==1 && 2 in fetched.symbols && host.logs.len==1
	host.batch=RemoteBatch{available:true,responses:[DecodedResponse{server_id:1,error_message:'bad'}]}
	if _:=store.fetch_document_symbols_for_buffer(4,none,mut host) {assert false} else {assert err.msg()=='Failed to fetch document symbols'}
	host.capable=false
	unavailable:=store.fetch_document_symbols_for_buffer(4,none,mut host) or {panic(err)}
	assert !unavailable.available
	host.await_error=true
	task:=SymbolsTask{shared:arc.new(TaskHandle{id:1})}
	assert await_task(&task,mut host).len==0
}
fn test_version_partial_order_and_empty_current_server_set() {
	a:=Version{clocks:{u64(1):u64(2)}}
	b:=Version{clocks:{u64(1):u64(1),u64(2):u64(2)}}
	assert a.changed_since(&b) && b.changed_since(&a)
	mut data:=DocumentSymbolsData{fetched_servers:{u64(1):true}}
	empty:=map[u64]bool{}
	assert missing_servers_to_query(mut data,&empty)==none
	assert 1 in data.fetched_servers
}
