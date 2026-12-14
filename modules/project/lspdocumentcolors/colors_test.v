module lspdocumentcolors

import sync.arc

#include "@VMODROOT/modules/project/lspdocumentcolors/lease_probe.h"
fn C.colors_probe_reset()
fn C.colors_probe_release(u64)
fn C.colors_probe_count(u64) u32
fn release_native(id u64) {C.colors_probe_release(id)}
fn red_color() DocumentColor {return DocumentColor{lsp_range:Range{PointUtf16{0,0},PointUtf16{0,4}},color:Rgba{1,0,0,1}}}
fn clone_job(job &FetchJob) FetchJob {
	return FetchJob{job.buffer.clone(),job.fetch_id,job.query_version.clone(),job.queried_servers.clone(),if servers:=job.for_servers {?map[u64]bool(servers.clone())} else {none}}
}
struct FakeHost {
mut:
	clock u64=1
	servers map[u64]bool={u64(1):true}
	next_id u64
	jobs []FetchJob
	delays []int
	refreshes int
	logs []string
	remote bool
	capable bool=true
	alive bool=true
	remote_error bool
	await_error bool
	remote_starts int
	remote_awaits int
	filter ?u64
	batch RemoteBatch
	local []DecodedColors
	proto_presentations []ProtoPresentation
	native_presentations []LocalPresentation
	presentation_error bool
	presentation_calls int
	path ?string='/file.v'
	has_server bool=true
	last_uri string
}
fn (host &FakeHost) version(_ u64) Version {return Version{clocks:{u64(1):host.clock}}}
fn (host &FakeHost) current_servers(_ u64) map[u64]bool {return host.servers.clone()}
fn (mut host FakeHost) next_fetch_id() u64 {host.next_id++;return host.next_id}
fn (mut host FakeHost) schedule(job FetchJob) arc.Arc[TaskHandle] {id:=job.fetch_id;host.jobs<<job;return arc.new(TaskHandle{id:100+id,release:release_native})}
fn (host &FakeHost) await_colors(_ &TaskHandle) !DocumentColors {if host.await_error {return error('task failed')};return DocumentColors{}}
fn (mut host FakeHost) delay_milliseconds(ms int) {host.delays<<ms}
fn (mut host FakeHost) emit_refresh(_ ?u64) {host.refreshes++}
fn (_ &FakeHost) downstream_refresh(_ ?u64) ! {}
fn (host &FakeHost) upstream_project() ?u64 {return if host.remote {?u64(9)} else {none}}
fn (host &FakeHost) capable_for_proto(_ u64) bool {return host.capable}
fn (_ &FakeHost) request_timeout() int {return 45}
fn (mut host FakeHost) start_remote(_ u64,buffer arc.Arc[Buffer],filter ?u64,_ int) RemoteRequest {host.remote_starts++;host.filter=filter;return RemoteRequest{buffer,RequestHandle{id:2,release:release_native}}}
fn (host &FakeHost) retain_store() ?arc.Arc[StoreHandle] {if !host.alive {return none};return arc.new(StoreHandle{id:3,release:release_native})}
fn (mut host FakeHost) await_remote(request_id u64,store_id u64) !RemoteBatch {assert request_id==2 && store_id==3;host.remote_awaits++;if host.remote_error {return error('rpc failed')};return host.batch.clone()}
fn (host &FakeHost) request_local(_ u64,_ ?map[u64]bool) []DecodedColors {return host.local.clone()}
fn (mut host FakeHost) remote_presentations(_ PresentationRequest) ![]ProtoPresentation {host.presentation_calls++;if host.presentation_error {return error('rpc failed')};return host.proto_presentations.clone()}
fn (host &FakeHost) local_path(_ u64) ?string {if path:=host.path {return path.clone()};return none}
fn (host &FakeHost) has_local_server(_ u64,_ u64) bool {return host.has_server}
fn (_ &FakeHost) text_document_identifier(path &string) !string {return 'file://'+*path}
fn (mut host FakeHost) local_presentations(_ u64,uri string,_ Rgba,_ Range,_ int) ![]LocalPresentation {host.presentation_calls++;host.last_uri=uri;if host.presentation_error {return error('lsp failed')};return host.native_presentations.clone()}
fn (_ &FakeHost) deserialize_edit(edit &ProtoEdit) ?TextEdit {if !edit.valid {return none};return TextEdit{edit.range,edit.text.clone()}}
fn (_ &FakeHost) serialize_edit(edit TextEdit) ProtoEdit {return ProtoEdit{range:edit.range,text:edit.new_text}}
fn (_ &FakeHost) decode_buffer_id(raw u64) !u64 {if raw==0 {return error('invalid buffer id')};return raw}
fn (_ &FakeHost) existing_buffer(id u64) !arc.Arc[Buffer] {return arc.new(Buffer{id:id,release:release_native})}
fn (mut host FakeHost) log_error(message string) {host.logs<<message}

fn test_cache_deduplicates_tasks_colors_and_requests_only_new_servers() {
	mut host:=FakeHost{local:[DecodedColors{server_id:1,colors:[red_color(),red_color()]}]}
	mut store:=LspStore{}
	buffer:=arc.new(Buffer{id:4})
	first:=store.document_colors(buffer.clone(),mut host) or {panic('missing task')}
	second:=store.document_colors(buffer.clone(),mut host) or {panic('missing task')}
	assert host.jobs.len==1 && arc.ptr_eq(&first.shared,&second.shared)
	job:=clone_job(&host.jobs[0])
	result:=run_fetch(&job,mut store,mut host) or {panic(err)}
	assert result.colors.len==1 && host.delays==[30]
	cached:=store.document_colors(buffer.clone(),mut host) or {panic('missing cache')}
	assert cached.ready && (await_task(&cached,mut host) or {panic(err)}).colors.len==1
	host.servers[2]=true
	_:=store.document_colors(buffer.clone(),mut host)
	assert host.jobs.len==2 && host.jobs[1].queried_servers=={u64(2):true}
	_:=store.document_colors(buffer.clone(),mut host)
	assert host.jobs.len==2
	store.refresh_document_colors(u64(1),mut host)
	assert host.refreshes==1 && 1 !in store.lsp_data[4].document_colors.fetched_servers
}
fn test_changed_buffer_returns_empty_without_consuming_new_fetch_identity() {
	mut host:=FakeHost{local:[DecodedColors{server_id:1,colors:[red_color()]}]}
	mut store:=LspStore{}
	buffer:=arc.new(Buffer{id:4})
	_:=store.document_colors(buffer.clone(),mut host)
	old:=clone_job(&host.jobs[0])
	host.clock=2
	assert (run_fetch(&old,mut store,mut host) or {panic(err)}).colors.len==0
	assert (store.lsp_data[4].document_colors.running_id() or {panic('slot lost')})==old.fetch_id
	_:=store.document_colors(buffer.clone(),mut host)
	new:=clone_job(&host.jobs[1])
	assert (run_fetch(&old,mut store,mut host) or {panic(err)}).colors.len==0
	assert (store.lsp_data[4].document_colors.running_id() or {panic('slot lost')})==new.fetch_id
	assert (run_fetch(&new,mut store,mut host) or {panic(err)}).colors.len==1
}
fn test_remote_union_errors_and_dead_store_cancel_request() {
	C.colors_probe_reset()
	mut host:=FakeHost{remote:true,batch:RemoteBatch{available:true,responses:[DecodedColors{server_id:1,colors:[red_color()]},DecodedColors{server_id:1,colors:[red_color()]},DecodedColors{server_id:2,error_message:'decode failed'}]}}
	mut store:=LspStore{}
	buffer:=arc.new(Buffer{id:4})
	fetched:=store.fetch_document_colors_for_buffer(&buffer,{u64(1):true},mut host) or {panic(err)}
	assert fetched.available && fetched.colors.len==2 && fetched.colors[1].len==1 && fetched.colors[2].len==0
	assert (host.filter or {panic('missing filter')})==1 && host.logs==['decode failed']
	assert C.colors_probe_count(2)==1, 'request releases: ${C.colors_probe_count(2)}'
	assert C.colors_probe_count(3)==1, 'store releases: ${C.colors_probe_count(3)}'
	host.remote_error=true
	failed:=store.fetch_document_colors_for_buffer(&buffer,none,mut host) or {panic(err)}
	assert failed.available && failed.colors.len==0 && host.logs.last()=='rpc failed'
	host.alive=false
	awaits:=host.remote_awaits
	dead:=store.fetch_document_colors_for_buffer(&buffer,none,mut host) or {panic(err)}
	assert !dead.available && host.remote_awaits==awaits
	assert C.colors_probe_count(2)==3
	host.capable=false
	starts:=host.remote_starts
	unsupported:=store.fetch_document_colors_for_buffer(&buffer,none,mut host) or {panic(err)}
	assert !unsupported.available && host.remote_starts==starts
}
fn test_remote_presentation_decoding_filters_invalid_edits() {
	mut host:=FakeHost{remote:true,proto_presentations:[ProtoPresentation{label:'rgb',text_edit:ProtoEdit{valid:false},additional_text_edits:[ProtoEdit{valid:false},ProtoEdit{text:'replacement'}]}]}
	mut store:=LspStore{}
	buffer:=arc.new(Buffer{id:4})
	resolved:=store.resolve_color_presentation(red_color(),buffer.clone(),1,mut host) or {panic(err)}
	assert resolved.resolved && resolved.color_presentations.len==1
	{
		presentation:=&resolved.color_presentations[0]
		assert *presentation.label.get()=='rgb' && presentation.text_edit==none
		assert presentation.additional_text_edits.len==1 && presentation.additional_text_edits[0].new_text=='replacement'
	}
	_:=store.resolve_color_presentation(resolved,buffer.clone(),1,mut host) or {panic(err)}
	assert host.presentation_calls==1
	host.presentation_error=true
	if _:=store.resolve_color_presentation(red_color(),buffer.clone(),1,mut host) {assert false} else {assert err.msg()=='color presentation proto request: rpc failed'}
}
fn test_local_resolution_absent_server_path_and_default_additional_edits() {
	mut host:=FakeHost{native_presentations:[LocalPresentation{label:'hex',text_edit:TextEdit{new_text:'#ff0000'}}]}
	mut store:=LspStore{}
	buffer:=arc.new(Buffer{id:4})
	host.has_server=false
	unresolved:=store.resolve_color_presentation(red_color(),buffer.clone(),1,mut host) or {panic(err)}
	assert !unresolved.resolved && host.presentation_calls==0
	host.has_server=true
	resolved:=store.resolve_color_presentation(red_color(),buffer.clone(),1,mut host) or {panic(err)}
	assert resolved.resolved && resolved.color_presentations[0].additional_text_edits.len==0 && host.last_uri=='file:///file.v'
	host.path=none
	if _:=store.resolve_color_presentation(red_color(),buffer.clone(),1,mut host) {assert false} else {assert err.msg()=='buffer with the missing path'}
}
fn test_wire_handler_validates_fields_and_serializes_resolved_edits() {
	mut host:=FakeHost{native_presentations:[LocalPresentation{label:'hex',text_edit:TextEdit{new_text:'main'},additional_text_edits:[TextEdit{new_text:'extra'}]}]}
	mut store:=LspStore{}
	if _:=handle_get_color_presentation(PresentationRequest{buffer_id:0},mut store,mut host) {assert false} else {assert err.msg()=='invalid buffer id'}
	if _:=handle_get_color_presentation(PresentationRequest{buffer_id:4},mut store,mut host) {assert false} else {assert err.msg()=='invalid color resolve request'}
	request:=PresentationRequest{buffer_id:4,server_id:1,color:ProtoColorInfo{color:Rgba{1,0,0,1},start:PointUtf16{},end:PointUtf16{0,3}}}
	response:=handle_get_color_presentation(request,mut store,mut host) or {panic(err)}
	assert response.len==1 && response[0].label=='hex'
	assert (response[0].text_edit or {panic('missing edit')}).text=='main'
	assert response[0].additional_text_edits[0].text=='extra'
}
fn expired_task() arc.Weak[TaskHandle] {
	mut host:=FakeHost{}
	mut store:=LspStore{}
	buffer:=arc.new(Buffer{id:4})
	task:=store.document_colors(buffer,mut host) or {panic('missing task')}
	weak:=task.shared.downgrade()
	store.refresh_document_colors(none,mut host)
	assert task.shared.strong_count()==1
	return weak
}
fn test_refresh_releases_shared_task_and_await_errors_remain_errors() {
	C.colors_probe_reset()
	weak:=expired_task()
	assert weak.upgrade()==none && C.colors_probe_count(101)==1
	mut host:=FakeHost{await_error:true}
	task:=ColorTask{shared:arc.new(TaskHandle{})}
	if _:=await_task(&task,mut host) {assert false} else {assert err.msg()=='task failed'}
}
