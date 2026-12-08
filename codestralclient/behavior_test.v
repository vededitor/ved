module codestralclient

import json2
import sync.arc

struct TestHost {
mut:
	requests []HttpRequest
	body string = '{"id":"id","object":"completion","model":"m","usage":{"prompt_tokens":1,"completion_tokens":2,"total_tokens":3},"created":1,"choices":[{"index":0,"message":{"content":"answer","role":"assistant"},"finish_reason":"stop"}]}'
	status u16 = 200
	fail_post bool
	key_present bool = true
	state_calls int
	loaded_urls []string
	looked_up_urls []string
	timers []u64
	logs []string
	context CursorContext = CursorContext{excerpt:'0123456789',cursor_offset_in_excerpt:5,context_start:2,context_end:8}
	current_snapshot BufferSnapshot = BufferSnapshot{text:'text',revision:1}
	interpolation_valid bool
	interpolation_empty bool
	preview_calls int
}
fn (mut h TestHost) create_key_state(url string, env_var string) arc.Arc[ApiKeyState] { h.state_calls++; return arc.new(ApiKeyState{url:url,env_var:env_var}) }
fn (mut h TestHost) key(_ &ApiKeyState,url string) ?arc.Arc[string] { h.looked_up_urls << url; if !h.key_present { return none }; return arc.new('key'.to_owned()) }
fn (mut h TestHost) load_cached(_ arc.Arc[ApiKeyState],url string) ! { h.loaded_urls << url }
fn (mut h TestHost) post(_ &HttpClient,request HttpRequest) !ResponseHead { h.requests << request; if h.fail_post { return error('offline') }; return ResponseHead{status:h.status,status_display:'${h.status} status'} }
fn (mut h TestHost) read_text(_ ResponseHead) !string { return h.body.clone() }
fn (mut _ TestHost) now_seconds() f64 { return 2.0 }
fn (mut h TestHost) log(_ string,message string) { h.logs << message }
fn (mut h TestHost) snapshot(_ &Buffer) BufferSnapshot { return h.current_snapshot.clone() }
fn (mut h TestHost) interpolate(_ &BufferSnapshot,_ &BufferSnapshot,edits &Edits) ?[]Edit {
	if !h.interpolation_valid { return none }
	if h.interpolation_empty { return []Edit{} }
	mut result := []Edit{}
	for edit in edits.values { result << edit.clone() }
	return result
}
fn (mut h TestHost) cursor_context(_ &BufferSnapshot,_ Anchor,max_editable u64,max_context u64) !CursorContext {
	assert max_editable == 350 && max_context == 150
	return CursorContext{excerpt:h.context.excerpt.clone(),cursor_offset_in_excerpt:h.context.cursor_offset_in_excerpt,context_start:h.context.context_start,context_end:h.context.context_end}
}
fn (mut h TestHost) timer(duration u64) { h.timers << duration }
fn (mut h TestHost) preview(_ &Buffer,edits arc.Arc[Edits]) !EditPreview {
	h.preview_calls++
	assert edits.get().values.len == 1
	assert edits.get().values[0].start.id == edits.get().values[0].end.id
	return EditPreview{resource:arc.new(NativeResource{id:42})}
}

fn initialized_app(mut h TestHost) App {
	mut app := App{}
	state := codestral_api_key_state(mut app,mut h)
	assert state.get().env_var == 'CODESTRAL_API_KEY'
	return app
}

fn test_global_key_identity_urls_and_credentials() {
	mut h := TestHost{}
	mut app := initialized_app(mut h)
	a := codestral_api_key_state(mut app,mut h)
	b := codestral_api_key_state(mut app,mut h)
	assert arc.ptr_eq(&a,&b) && h.state_calls == 1
	assert codestral_api_url(&app) == codestral_api_url_default
	app.settings = Settings{api_url:'https://custom'}
	key := codestral_api_key(&app,mut h) or { panic('key') }
	assert *key.get() == 'key' && h.looked_up_urls == ['https://custom']
	job := load_codestral_api_key(mut app,mut h)
	execute_credentials(job,mut h) or { panic(err) }
	assert h.loaded_urls == ['https://custom']
}

fn test_fim_request_defaults_empty_suffix_status_and_schema() {
	mut h := TestHost{}
	key := 'secret'
	assert fetch_completion(arc.new(HttpClient{}),&key,'prompt','', 'model',none,'https://api',mut h) or { panic(err) } == 'answer'
	{
	r := &h.requests[0]
	assert r.method == 'POST' && r.url == 'https://api/v1/fim/completions'
	assert r.headers['Authorization'] == 'Bearer secret'
	wire := json2.decode[CodestralRequest](r.body,strict:true) or { panic(err) }
	assert wire.max_tokens or { u32(0) } == 350
	assert wire.suffix == none && wire.stream or { true } == false
	assert !r.body.contains('min_tokens') && !r.body.contains('suffix')
	}
	h.status = 503; h.body = 'unavailable'
	if _ := fetch_completion(arc.new(HttpClient{}),&key,'p','s','m',u32(0),'url',mut h) { assert false } else { assert err.msg() == 'Codestral API error: 503 status - unavailable' }
	h.status = 200; h.body = '{}'
	if _ := fetch_completion(arc.new(HttpClient{}),&key,'p','s','m',none,'url',mut h) { assert false }
	h.body = '{"id":"i","object":"o","model":"m","usage":{"prompt_tokens":0,"completion_tokens":0,"total_tokens":0},"created":0,"choices":[]}'
	if _ := fetch_completion(arc.new(HttpClient{}),&key,'p','s','m',none,'url',mut h) { assert false } else { assert err.msg() == 'No completion returned from Codestral' }
}

fn test_refresh_context_preview_interpolation_and_accept() {
	mut h := TestHost{}
	app := initialized_app(mut h)
	mut delegate := new(arc.new(HttpClient{}))
	buffer := arc.new(Buffer{})
	job := delegate.refresh(buffer.clone(),Anchor{id:5},10,&app,mut h) or { panic('no job') }
	assert delegate.is_refreshing() && delegate.is_enabled(&app,mut h)
	result := run_refresh(job,mut h)
	assert result.error == '' && delegate.complete(result)
	assert !delegate.is_refreshing() && delegate.notification_count() == 1
	assert h.timers == [u64(10)] && h.preview_calls == 1
	request := json2.decode[CodestralRequest](h.requests[0].body) or { panic(err) }
	assert request.prompt == '234' && request.suffix or { '' } == '567'
	assert request.model == 'codestral-latest'
	h.interpolation_valid = true
	prediction := delegate.suggest(buffer.get(),mut h) or { panic('no prediction') }
	assert *prediction.edits[0].text.get() == 'answer'
	assert prediction.edit_preview.resource.get().id == 42
	if _ := delegate.refresh(buffer.clone(),Anchor{},0,&app,mut h) { assert false }
	assert h.requests.len == 1
	delegate.accept(mut h)
	if _ := delegate.suggest(buffer.get(),mut h) { assert false }
}

fn test_replacement_discard_and_missing_key_cancel_correctly() {
	mut h := TestHost{}
	app := initialized_app(mut h)
	mut delegate := new(arc.new(HttpClient{}))
	buffer := arc.new(Buffer{})
	old := delegate.refresh(buffer.clone(),Anchor{},1,&app,mut h) or { panic('job') }
	latest := delegate.refresh(buffer.clone(),Anchor{},1,&app,mut h) or { panic('job') }
	old_result := run_refresh(old,mut h)
	assert old_result.cancelled && !delegate.complete(old_result)
	assert h.requests.len == 0
	delegate.discard(mut h)
	result := run_refresh(latest,mut h)
	assert result.cancelled && !delegate.complete(result)
	h.key_present = false
	assert !delegate.is_enabled(&app,mut h)
	if _ := delegate.refresh(buffer.clone(),Anchor{},0,&app,mut h) { assert false }
	assert !delegate.is_refreshing()
}

fn test_fetch_errors_empty_completion_and_cursor_clamping() {
	mut h := TestHost{fail_post:true}
	app := initialized_app(mut h)
	mut delegate := new(arc.new(HttpClient{}))
	buffer := arc.new(Buffer{})
	job := delegate.refresh(buffer.clone(),Anchor{},0,&app,mut h) or { panic('job') }
	result := run_refresh(job,mut h)
	assert result.error == 'offline'
	assert delegate.complete(result) && !delegate.is_refreshing()
	h.fail_post = false
	h.body = h.body.replace('answer','\\u00a0\\u3000')
	h.context = CursorContext{excerpt:'abcd',cursor_offset_in_excerpt:0,context_start:2,context_end:4}
	job2 := delegate.refresh(buffer.clone(),Anchor{},0,&app,mut h) or { panic('job') }
	result2 := run_refresh(job2,mut h)
	assert result2.current.len == 0 && delegate.complete(result2)
	assert h.preview_calls == 0
	request := json2.decode[CodestralRequest](h.requests[1].body) or { panic(err) }
	assert request.prompt == '' && request.suffix or { '' } == 'cd'
	assert delegate.notification_count() == 2
}
