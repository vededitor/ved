// vtest vflags: -ownership
module webhttpclient
import sync.arc

struct FakeHost {
mut:
	method string
	url string
	credentials FetchCredentials
	redirect BrowserRedirect
	request_bytes []u8
	headers []Header
	warnings []string
	debug []string
	pumps []Pump
	reads []ReadPoll
	chunks []Chunk
	request_chunks [][]u8
	capacity int
	cancel_count int
	closed bool
	blocked bool
	receiver_closed bool
	response_reader bool
	failure string
}
fn (mut host FakeHost) foreground_fetch(_ &Resource, task FetchTask) !Response { return task.run(mut host) }
fn (mut host FakeHost) create_request(url &string, init &FetchInit) !arc.Arc[Resource] {
	if host.failure == 'create' { return error('bad URL') }
	host.url = url.clone(); host.method = init.method.clone(); host.credentials = init.credentials; host.redirect = init.redirect
	if init.body.present { host.request_bytes = init.body.bytes.clone() }
	return arc.new(Resource{id:1})
}
fn (mut host FakeHost) set_header(_ &Resource, name &string, value &string) ! { host.headers << Header{name:name.clone(),value:value.clone()} }
fn (host &FakeHost) global_fetch(_ &Resource) !arc.Arc[Resource] { if host.failure == 'fetch' { return error('network') }; return arc.new(Resource{id:2}) }
fn (host &FakeHost) await_response(_ &Resource) !BrowserResponse {
	if host.failure == 'await' { return error('offline') }
	entries := [HeaderEntry{has_name:true,has_value:true,name:'content-type',value:'application/json'}, HeaderEntry{is_array:false,description:'number'}, HeaderEntry{has_name:true,name:'missing-value'}]
	if host.response_reader { return BrowserResponse{status:200,headers:entries,has_reader:true,reader:arc.new(Resource{id:3})} }
	return BrowserResponse{status:200,headers:entries}
}
fn (mut host FakeHost) read_request_chunk(_ &Resource) !OptionalBytes {
	if host.request_chunks.len == 0 { return OptionalBytes{} }
	return OptionalBytes{present:true,bytes:host.request_chunks.pop_left()}
}
fn (mut host FakeHost) new_body_channel(capacity int) arc.Arc[Resource] { host.capacity = capacity; return arc.new(Resource{id:4}) }
fn (mut host FakeHost) spawn_pump(pump Pump) { host.pumps << pump }
fn (mut host FakeHost) poll_chunk(_ &Resource) ChunkPoll {
	if host.chunks.len > 0 { return ChunkPoll{state:.ready,chunk:host.chunks.pop_left()} }
	return ChunkPoll{state: if host.closed { .closed } else { .pending }}
}
fn (mut host FakeHost) try_send_chunk(_ &Resource, chunk &Chunk) PollState {
	if host.receiver_closed { return .closed }
	if host.blocked || host.chunks.len == host.capacity { return .pending }
	host.chunks << chunk.clone()
	return .ready
}
fn (mut host FakeHost) read_response(_ &Resource) ReadPoll {
	if host.reads.len == 0 { return ReadPoll{state:.pending} }
	return host.reads.pop_left()
}
fn (mut host FakeHost) close_body_sender(_ &Resource) { host.closed = true }
fn (mut host FakeHost) cancel_reader(_ &Resource) ! { host.cancel_count++; if host.failure == 'cancel' { return error('cancel failed') } }
fn (mut host FakeHost) log_debug(message &string) { host.debug << message.clone() }
fn (mut host FakeHost) log_warning(message &string) { host.warnings << message.clone() }

fn test_fetch_request_buffering_credentials_headers_and_redirects() {
	mut host := FakeHost{request_chunks:[[u8(2),3],[u8(4)]]}
	agent := 'Zed/1'.to_owned()
	client := with_user_agent(arc.new(Resource{id:10}),&agent) or { panic(err) }
	configured := client.with_credentials(.include)
	assert configured.user_agent()? == 'Zed/1'
	assert configured.proxy() == none
	request := Request{parts:RequestParts{method:'POST',uri:'https://example.test',headers:[Header{name:'x-test',value:'ok'}],redirect:RedirectPolicy{kind:.no_follow}},body:AsyncBody{bytes:[u8(1)],has_reader:true,reader:arc.new(Resource{id:11})}}
	task := configured.send(request)
	response := task.run(mut host) or { panic(err) }
	assert response.status == 200
	assert response.headers.len == 1
	assert response.headers[0].name == 'content-type'
	assert host.warnings.len == 2
	assert host.request_bytes == [u8(1),2,3,4]
	assert host.credentials == .include
	assert host.redirect == .manual
	assert host.method == 'POST'
	assert agent == 'Zed/1'
	for kind in [RedirectKind.follow_limit,.follow_all] {
		parts := RequestParts{method:'GET',uri:'https://example.test',redirect:RedirectPolicy{kind:kind,limit:1}}
		_ := fetch(parts,OptionalBytes{},.same_origin,mut host) or { panic(err) }
		assert host.redirect == .follow
	}
}

fn test_fetch_failures_and_empty_body() {
	mut host := FakeHost{}
	value := read_body_to_bytes(AsyncBody{},mut host) or { panic(err) }
	assert !value.present
	bad_agent := 'bad\r\nheader'
	if _ := with_user_agent(arc.new(Resource{}),&bad_agent) { assert false } else { assert err.msg() == 'invalid header value' }
	parts := RequestParts{method:'GET',uri:'https://example.test',headers:[Header{name:'x',value:'é'}]}
	if _ := fetch(parts,OptionalBytes{},.omit,mut host) { assert false } else { assert err.msg() == 'non-ASCII header value for x' }
	for failure in ['create','fetch','await'] {
		host.failure = failure.clone()
		if _ := fetch(RequestParts{method:'GET',uri:'x'},OptionalBytes{},.omit,mut host) { assert false } else { assert err.msg().contains(if failure == 'create' { 'failed to create fetch Request' } else if failure == 'fetch' { 'fetch threw an error' } else { 'fetch failed' }) }
	}
}

fn test_stream_backpressure_partial_reads_and_eof() {
	mut host := FakeHost{reads:[ReadPoll{state:.ready,result:JsReadResult{bytes:[u8(1),2,3]}}, ReadPoll{state:.ready,result:JsReadResult{done:true}}]}
	mut body := new_readable_stream_body(arc.new(Resource{id:20}),mut host)
	mut pump := host.pumps.pop()
	assert host.capacity == 8
	assert !pump_response_body(mut pump,mut host)
	host.blocked = true
	assert !pump_response_body(mut pump,mut host)
	assert host.reads.len == 1
	host.blocked = false
	assert !pump_response_body(mut pump,mut host)
	mut output := []u8{len:2}
	first := body.poll_read(mut output,mut host) or { panic(err) }
	assert first.count == 2
	assert output == [u8(1),2]
	second := body.poll_read(mut output,mut host) or { panic(err) }
	assert second.count == 1
	assert output[0] == 3
	assert pump_response_body(mut pump,mut host)
	last := body.poll_read(mut output,mut host) or { panic(err) }
	assert last.count == 0 && !last.pending
}

fn release_body(mut host FakeHost) {
	body := new_readable_stream_body(arc.new(Resource{id:30}),mut host)
	assert body.channel.strong_count() == 2
}

fn test_drop_cancellation_and_stream_errors() {
	mut host := FakeHost{}
	release_body(mut host)
	mut canceled := host.pumps.pop()
	assert pump_response_body(mut canceled,mut host)
	assert host.cancel_count == 1
	mut failing := FakeHost{reads:[ReadPoll{state:.ready,result:JsReadResult{is_byte_array:false,description:'string'}}]}
	mut body := new_readable_stream_body(arc.new(Resource{id:31}),mut failing)
	mut pump := failing.pumps.pop()
	assert !pump_response_body(mut pump,mut failing)
	assert pump_response_body(mut pump,mut failing)
	mut output := []u8{len:1}
	if _ := body.poll_read(mut output,mut failing) { assert false } else { assert err.msg().contains('non-byte chunk') }
	assert failing.cancel_count == 0
	mut closed := FakeHost{receiver_closed:true,reads:[ReadPoll{state:.ready,has_error:true,error_message:'network'}]}
	closed_body := new_readable_stream_body(arc.new(Resource{id:32}),mut closed)
	mut error_pump := closed.pumps.pop()
	assert !pump_response_body(mut error_pump,mut closed)
	assert pump_response_body(mut error_pump,mut closed)
	assert closed.cancel_count == 0
	assert closed.debug.len == 1
	_ = closed_body
}

fn test_fetch_stream_owner_transfer_and_cancel_failure() {
	mut host := FakeHost{response_reader:true,failure:'cancel'}
	mut response := fetch(RequestParts{method:'GET',uri:'https://example.test'},OptionalBytes{},.same_origin,mut host) or { panic(err) }
	mut body := response.take_body() or { panic('missing body') }
	assert response.take_body() == none
	mut pump := host.pumps.pop()
	mut output := []u8{len:1}
	poll := body.poll_read(mut output,mut host) or { panic(err) }
	assert poll.pending
	body.drop()
	assert pump_response_body(mut pump,mut host)
	assert host.cancel_count == 1
	assert host.debug.len == 1
	assert host.debug[0].contains('failed to cancel response body reader')
}
