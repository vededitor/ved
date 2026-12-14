module contextserverhttp

import sync.arc

#include "@VMODROOT/modules/agent/contextserverhttp/lease_probe.h"
fn C.context_http_probe_reset()
fn C.context_http_probe_release(u64)
fn C.context_http_probe_count(u64) u32
fn release_native(id u64) {C.context_http_probe_release(id)}
fn handle(id u64) arc.Arc[NativeHandle] {return arc.new(NativeHandle{id:id,release:release_native})}
struct SharedState {mut: session ?string version ?string challenge ?WwwAuthenticate}
struct BodyData implements IClone {text string lines []string mut: index int}
struct FakeHost {
mut:
	next_channel u64=10
	state SharedState
	responses []Response
	bodies map[u64]BodyData
	requests []Request
	messages []string
	errors []string
	sse_jobs []SseJob
	cleanup_jobs []CleanupJob
	logs []string
	token ?string
	refreshed_token string='fresh'
	refresh_success bool
	refresh_error bool
	refreshes int
	token_reads int
	parse_fail bool
	parsed_headers []string
	request_error bool
	send_error bool
	body_error bool
	line_error bool
	response_closed bool
	error_closed bool
	update_token_after_send ?string
}
fn (mut host FakeHost) unbounded_channel() ChannelPair {id:=host.next_channel;host.next_channel+=2;return ChannelPair{handle(id),handle(id+1)}}
fn (mut host FakeHost) new_shared_state() arc.Arc[NativeHandle] {host.state=SharedState{};return handle(50)}
fn (host &FakeHost) session_id(_ u64) ?string {if value:=host.state.session {return value.clone()};return none}
fn (mut host FakeHost) set_session_id(_ u64,value string) {host.state.session=value}
fn (host &FakeHost) protocol_version(_ u64) ?string {if value:=host.state.version {return value.clone()};return none}
fn (mut host FakeHost) set_protocol_version(_ u64,value string) {host.state.version=value}
fn (host &FakeHost) challenge(_ u64) ?WwwAuthenticate {if value:=host.state.challenge {return value.clone()};return none}
fn (mut host FakeHost) set_challenge(_ u64,value ?WwwAuthenticate) {host.state.challenge=value}
fn (mut host FakeHost) access_token(_ u64) ?string {host.token_reads++;return copied_token(&host)}
fn copied_token(host &FakeHost) ?string {if value:=host.token {return value.clone()};return none}
fn (mut host FakeHost) try_refresh(_ u64) !bool {
	host.refreshes++
	if host.refresh_error {return error('refresh failed')}
	if host.refresh_success {host.token=host.refreshed_token.clone()}
	return host.refresh_success
}
fn (_ &FakeHost) requires_protocol_version_header(version &string) bool {return *version>='2025-06-18'}
fn (mut host FakeHost) parse_www_authenticate(header &string) ?WwwAuthenticate {
	host.parsed_headers<<header.clone()
	if host.parse_fail {return none}
	return WwwAuthenticate{resource_metadata:header.clone(),scope:'read'}
}
fn (host &FakeHost) validate_request(request Request) !Request {if host.request_error {return error('invalid request')};return request}
fn update_token(host &FakeHost) ?string {if value:=host.update_token_after_send {return value.clone()};return none}
fn (mut host FakeHost) send_http(_ u64,request Request) !Response {
	host.requests<<request
	if host.send_error {return error('network failed')}
	if token:=update_token(&host) {host.token=token}
	if host.responses.len==0 {return error('no response fixture')}
	return host.responses.pop_left()
}
fn (host &FakeHost) read_body(body u64) !string {if host.body_error {return error('body failed')};return host.bodies[body].text.clone()}
fn (mut host FakeHost) read_line(body u64) !ReadLine {
	if host.line_error {return error('read failed')}
	mut data:=host.bodies[body].clone()
	if data.index>=data.lines.len {return ReadLine{}}
	line:=data.lines[data.index].clone()
	data.index++
	host.bodies[body]=data
	return ReadLine{true,line}
}
fn (mut host FakeHost) send_channel(sender u64,message string) ! {
	if sender==10 {if host.response_closed {return error('closed')};host.messages<<message}
	else {if host.error_closed {return error('closed')};host.errors<<message}
}
fn (mut host FakeHost) receive_channel(receiver u64) !Received {
	if receiver==11 {if host.messages.len==0 {return Received{}};return Received{true,host.messages.pop_left()}}
	if host.errors.len==0 {return Received{}}
	return Received{true,host.errors.pop_left()}
}
fn (mut host FakeHost) schedule_sse(_ u64,job SseJob) {host.sse_jobs<<job}
fn (mut host FakeHost) schedule_cleanup(_ u64,job CleanupJob) {host.cleanup_jobs<<job}
fn (mut host FakeHost) log(_ LogLevel,message string) {host.logs<<message}
fn response(status u16,body u64,headers []Header) Response {
	text:=match status {200 {'200 OK'} 202 {'202 Accepted'} 204 {'204 No Content'} 401 {'401 Unauthorized'} 500 {'500 Internal Server Error'} else {'${status}'}}
	return Response{status,text,headers,handle(body)}
}
fn header_value(request &Request,name string) ?string {return first_header(&request.headers,name)}
fn header_values(request &Request,name string) []string {mut result:=[]string{};for item in request.headers {if item.name.to_lower()==name.to_lower() {result<<item.value.clone()}};return result}

fn test_post_headers_protocol_session_and_json_forwarding() {
	C.context_http_probe_reset()
	mut host:=FakeHost{responses:[response(200,100,[Header{'CONTENT-TYPE','application/json; charset=utf-8',true},Header{header_session_id,'session-1',true}]),response(200,101,[Header{'content-type','application/json',true}])],bodies:{u64(100):BodyData{text:'{"result":1}'},u64(101):BodyData{text:''}}}
	{
		mut transport:=new(handle(1),'https://example.test/mcp',{'X-Configured':'yes'},handle(2),mut host)
		version:='2025-06-18'
		transport.set_protocol_version(&version)
		transport.send('{"id":1}') or {panic(err)}
		transport.send('{"id":2}') or {panic(err)}
	}
	assert host.requests.len==2 && host.requests[0].method==.post && host.requests[0].body.bytestr()=='{"id":1}'
	assert (header_value(&host.requests[0],'Accept') or {panic('header')})=='application/json, text/event-stream'
	assert (header_value(&host.requests[0],header_protocol_version) or {panic('header')})=='2025-06-18'
	assert header_value(&host.requests[0],header_session_id)==none
	assert (header_value(&host.requests[1],header_session_id) or {panic('session')})=='session-1'
	assert host.messages==['{"result":1}'] && host.cleanup_jobs.len==1
	assert C.context_http_probe_count(100)==1 && C.context_http_probe_count(101)==1
	host.cleanup_jobs.clear()
}
fn test_oauth_refresh_retries_once_and_preserves_original_challenge() {
	mut host:=FakeHost{token:'expired',refresh_success:true,responses:[response(401,100,[Header{'www-authenticate','original',true}]),response(401,101,[Header{'www-authenticate','retry',true}])]}
	mut caught:=?WwwAuthenticate(none)
	{
		mut transport:=new_with_token_provider(handle(1),'https://example.test',{'Authorization':'Static'},handle(2),OptionalTokenProvider{true,handle(3)},mut host)
		transport.send('{"id":1}') or {
			assert err.msg()=='OAuth authorization required'
			if err is TransportError {caught=err.www_authenticate.clone()} else {assert false}
		}
		challenge:=transport.auth_challenge() or {panic('missing challenge')}
		assert (challenge.resource_metadata or {panic('missing metadata')})=='original'
	}
	assert host.refreshes==1 && host.requests.len==2 && host.parsed_headers==['original']
	assert header_values(&host.requests[0],'Authorization')==['Static','Bearer expired']
	assert header_values(&host.requests[1],'Authorization')==['Static','Bearer fresh']
	assert ((caught or {panic('typed error lost')}).resource_metadata or {panic('metadata lost')})=='original'
}
fn test_preflight_refresh_and_restarted_send_clear_old_auth_challenge() {
	mut host:=FakeHost{refresh_success:true,responses:[response(401,100,[]),response(401,101,[]),response(200,102,[Header{'content-type','application/json',true}])],bodies:{u64(102):BodyData{text:'ok'}},parse_fail:true}
	{
		mut transport:=new_with_token_provider(handle(1),'https://example.test',{},handle(2),OptionalTokenProvider{true,handle(3)},mut host)
		transport.send('{"id":1}') or {assert err is TransportError}
		challenge:=transport.auth_challenge() or {panic('challenge absent')}
		assert challenge.resource_metadata==none && challenge.scope==none
		transport.send('{"id":2}') or {panic(err)}
		assert transport.auth_challenge()==none
	}
	assert host.refreshes==2 && host.requests.len==3
	assert header_values(&host.requests[0],'Authorization')==['Bearer fresh']
	assert host.messages==['ok'] && host.parsed_headers==['Bearer']
}
fn test_refresh_errors_and_missing_provider_produce_typed_auth_errors() {
	mut host:=FakeHost{refresh_error:true,responses:[response(401,100,[])]}
	{
		mut transport:=new_with_token_provider(handle(1),'https://example.test',{},handle(2),OptionalTokenProvider{true,handle(3)},mut host)
		transport.send('{}') or {assert err is TransportError}
	}
	assert host.refreshes==2 && host.requests.len==1 && header_value(&host.requests[0],'Authorization')==none
	mut without:=FakeHost{responses:[response(401,110,[])]}
	{
		mut transport:=new(handle(1),'https://example.test',{},handle(2),mut without)
		transport.send('{}') or {assert err is TransportError}
	}
	assert without.refreshes==0 && without.token_reads==0
}
fn test_status_content_type_and_error_channel_contracts() {
	mut host:=FakeHost{responses:[response(202,100,[]),response(202,101,[]),response(202,102,[]),response(500,103,[]),response(200,104,[Header{'content-type','text/plain',true}])],bodies:{u64(103):BodyData{text:'broken'}}}
	{
		mut transport:=new(handle(1),'https://example.test',{},handle(2),mut host)
		transport.send('{"id":1}') or {assert err.msg()=='Unexpected content type: None'}
		transport.send('{"id" : 1}') or {panic(err)}
		transport.send('{"id":2,"method":"notifications/initialized"}') or {panic(err)}
		transport.send('{"id":3}') or {panic(err)}
		transport.send('{"id":4}') or {assert err.msg()=='Unexpected content type: Some("text/plain")'}
	}
	assert host.errors==['HTTP 500 Internal Server Error: broken']
	assert host.logs==['Notification accepted','Notification accepted']
}
fn test_body_channel_validation_and_network_failures_propagate() {
	mut host:=FakeHost{response_closed:true,responses:[response(200,100,[Header{'content-type','application/json',true}])],bodies:{u64(100):BodyData{text:'value'}}}
	{
		mut transport:=new(handle(1),'https://example.test',{},handle(2),mut host)
		transport.send('{}') or {assert err.msg()=='Failed to send JSON response'}
	}
	mut closed:=FakeHost{error_closed:true,responses:[response(500,100,[])],bodies:{u64(100):BodyData{text:'bad'}}}
	{
		mut transport:=new(handle(1),'https://example.test',{},handle(2),mut closed)
		transport.send('{}') or {assert err.msg()=='Failed to send error'}
	}
	mut unreadable:=FakeHost{body_error:true,responses:[response(200,100,[Header{'content-type','application/json',true}])]}
	{
		mut transport:=new(handle(1),'https://example.test',{},handle(2),mut unreadable)
		transport.send('{}') or {assert err.msg()=='body failed'}
	}
	mut invalid:=FakeHost{request_error:true}
	{
		mut transport:=new(handle(1),'invalid endpoint',{},handle(2),mut invalid)
		transport.send('{}') or {assert err.msg()=='invalid request'}
	}
	assert invalid.requests.len==0
	mut disconnected:=FakeHost{send_error:true}
	{
		mut transport:=new(handle(1),'https://example.test',{},handle(2),mut disconnected)
		transport.send('{}') or {assert err.msg()=='network failed'}
	}
	assert disconnected.requests.len==1
}
fn test_sse_unicode_continuations_ping_eof_and_detached_owners() {
	C.context_http_probe_reset()
	mut host:=FakeHost{responses:[response(200,100,[Header{'content-type','text/event-stream; charset=utf-8',true}])],bodies:{u64(100):BodyData{lines:['data:\u2003{"a":1}\u00a0','id: 3',' continuation ','data: ping','retry: 100','data: two','','','data: ping','ignored','data: unfinished']}}}
	{
		mut transport:=new(handle(1),'https://example.test',{},handle(2),mut host)
		transport.send('{"id":1}') or {panic(err)}
	}
	assert host.sse_jobs.len==1
	assert C.context_http_probe_count(100)==0 && C.context_http_probe_count(10)==0 && C.context_http_probe_count(12)==0
	run_sse(host.sse_jobs.pop(),mut host)
	assert host.messages==['{"a":1}\n continuation \ntwo']
	assert host.logs==['Received SSE ping','Received SSE ping']
	assert C.context_http_probe_count(100)==1 && C.context_http_probe_count(10)==1 && C.context_http_probe_count(12)==1
}
fn test_sse_channel_failure_stops_and_reader_errors_report() {
	mut host:=FakeHost{response_closed:true,responses:[response(200,100,[Header{'content-type','text/event-stream',true}])],bodies:{u64(100):BodyData{lines:['data: one','','data: two','']}}}
	{
		mut transport:=new(handle(1),'https://example.test',{},handle(2),mut host)
		transport.send('{}') or {panic(err)}
	}
	run_sse(host.sse_jobs.pop(),mut host)
	assert host.logs==['Failed to send SSE message: closed']
	assert host.bodies[100].index==2
	mut unreadable:=FakeHost{line_error:true,responses:[response(200,100,[Header{'content-type','text/event-stream',true}])]}
	{
		mut transport:=new(handle(1),'https://example.test',{},handle(2),mut unreadable)
		transport.send('{}') or {panic(err)}
	}
	run_sse(unreadable.sse_jobs.pop(),mut unreadable)
	assert unreadable.errors==['SSE stream error: read failed']
}
fn test_drop_schedules_authenticated_delete_and_releases_all_native_fields() {
	C.context_http_probe_reset()
	mut host:=FakeHost{token:'old',update_token_after_send:'latest',responses:[response(200,100,[Header{'content-type','application/json',true},Header{header_session_id,'session-1',true}]),response(204,101,[])],bodies:{u64(100):BodyData{text:''}}}
	{
		mut transport:=new_with_token_provider(handle(1),'https://example.test',{'X-Key':'key'},handle(2),OptionalTokenProvider{true,handle(3)},mut host)
		version:='2025-06-18'
		transport.set_protocol_version(&version)
		transport.send('{}') or {panic(err)}
	}
	assert host.cleanup_jobs.len==1
	assert C.context_http_probe_count(1)==0
	assert C.context_http_probe_count(2)==1 && C.context_http_probe_count(3)==1 && C.context_http_probe_count(50)==1
	run_cleanup(host.cleanup_jobs.pop(),mut host)
	assert host.requests.len==2 && host.requests[1].method==.delete && host.requests[1].body.len==0
	assert (header_value(&host.requests[1],header_session_id) or {panic('session')})=='session-1'
	assert (header_value(&host.requests[1],header_protocol_version) or {panic('protocol')})=='2025-06-18'
	assert (header_value(&host.requests[1],'X-Key') or {panic('static header')})=='key'
	assert (header_value(&host.requests[1],'Authorization') or {panic('token')})=='Bearer latest'
	assert C.context_http_probe_count(1)==1 && C.context_http_probe_count(101)==1
}
fn preserved_receiver(mut host FakeHost) MessageStream {
	mut transport:=new(handle(1),'https://example.test',{},handle(2),mut host)
	return transport.receive()
}
fn test_cloned_receiver_outlives_transport_without_a_session() {
	C.context_http_probe_reset()
	mut host:=FakeHost{messages:['queued']}
	{
		stream:=preserved_receiver(mut host)
		assert host.cleanup_jobs.len==0 && C.context_http_probe_count(1)==1 && C.context_http_probe_count(11)==0
		value:=stream.next(mut host) or {panic(err)}
		assert value.present && value.text=='queued'
	}
	assert C.context_http_probe_count(11)==1
}
fn test_old_protocol_omits_version_and_cleanup_errors_are_ignored() {
	mut host:=FakeHost{responses:[response(200,100,[Header{'content-type','application/json',true},Header{header_session_id,'old-session',true}])],bodies:{u64(100):BodyData{text:''}}}
	{
		mut transport:=new(handle(1),'https://example.test',{},handle(2),mut host)
		version:='2024-11-05'
		transport.set_protocol_version(&version)
		transport.send('{}') or {panic(err)}
	}
	assert header_value(&host.requests[0],header_protocol_version)==none && host.cleanup_jobs.len==1
	host.send_error=true
	run_cleanup(host.cleanup_jobs.pop(),mut host)
	assert host.requests.len==2 && header_value(&host.requests[1],header_protocol_version)==none
}
fn test_exact_rust_whitespace_single_data_prefix_and_filtered_events() {
	spaces:=[rune(0x09),0x0a,0x0b,0x0c,0x0d,0x20,0x85,0xa0,0x1680,0x2000,0x2001,0x2002,0x2003,0x2004,0x2005,0x2006,0x2007,0x2008,0x2009,0x200a,0x2028,0x2029,0x202f,0x205f,0x3000]
	for ch in spaces {value:='${ch.str()}x${ch.str()}';assert trim_sse_data(&value)=='x'}
	for ch in [rune(0x180e),0x200b,0xfeff,0x1c,0x1d,0x1e,0x1f] {
		value:='${ch.str()}x${ch.str()}'
		assert trim_sse_data(&value)==value
	}
	mut state:=SseState{}
	assert state.process_line('data:data: hello').kind==.none
	step:=state.process_line('')
	assert step.kind==.message && step.message=='data: hello'
	state.finish_event()
	assert state.process_line('data:\u2003\u00a0').kind==.none && state.data.len==0
	mut filtered:=SseState{data:['ping'],in_message:true}
	assert filtered.process_line('').kind==.none && filtered.data.len==0 && !filtered.in_message
}
