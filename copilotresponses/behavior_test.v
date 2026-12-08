module copilotresponses

import json2
import sync.arc

struct TestHost {
	body_owner arc.Arc[Body]
mut:
	requests []HttpRequest
	lines []string
	line_index int
	error_index int = -1
	body_text string = '{"output":[]}'
	status u16 = 200
	read_failure string
	logs []string
	initiated bool
	location string
	token string
}
fn (mut h TestHost) request_headers(token &string, initiated bool,location &ChatLocation) !map[string]string {
	h.token=token.clone(); h.initiated=initiated; h.location=location.wire_name.clone()
	return {'Common':'header'}
}
fn (mut h TestHost) send(_ &HttpClient,request HttpRequest) !ResponseHead {
	h.requests<<request
	return ResponseHead{status:h.status,status_display:'${h.status} status',body:h.body_owner.clone()}
}
fn (mut h TestHost) read_body(_ arc.Arc[Body]) !string { if h.read_failure!='' { return error(h.read_failure.clone()) }; return h.body_text.clone() }
fn (mut h TestHost) next_line(_ &Body) !Line {
	if h.line_index==h.error_index { h.line_index++; return error('reader failed') }
	if h.line_index>=h.lines.len { return Line{eof:true} }
	text:=h.lines[h.line_index].clone(); h.line_index++; return Line{text:text}
}
fn (mut h TestHost) log_error(message string) { h.logs<<message }
fn make_host() TestHost { return TestHost{body_owner:arc.new(Body{})} }

fn test_request_wire_tool_choices_defaults_and_input_types() {
	for pair in [[ToolChoiceKind.required,ToolChoiceKind.required],[.auto,.auto],[.none,.none]] {
		choice:=ToolChoice{kind:pair[0]}
		assert json2.encode(choice.value())=='"${pair[0]}"'
		parsed:=decode_tool_choice(json2.encode(choice.value())) or { panic(err) }
		assert parsed.kind==pair[0]
	}
	if _:=decode_tool_choice('"any"') { assert false }
	choice:=decode_tool_choice('{"type":"function","name":"lookup","strict":false,"parameters":{"type":"object"}}') or { panic(err) }
	assert choice.kind==.other && choice.definition.name=='lookup'
	request:=Request{model:'m',tool_choice:choice,include:[]ResponseIncludable{},input:[ResponseInputItem{kind:.reasoning}]}
	text:=request.json()
	assert text.contains('"stream":false') && text.contains('"store":false')
	assert text.contains('"include":[]') && text.contains('"summary":[]')
	assert !text.contains('"tools"') && !text.contains('"temperature"')
	image:=decode_input_content('{"type":"input_image"}') or { panic(err) }
	assert image.detail==.auto && image.image_url==none
	for raw in [
		'{"type":"message","role":"user","content":[{"type":"input_text","text":"hello"}],"status":"custom"}',
		'{"type":"function_call","call_id":"c","name":"n","arguments":"{}","status":"in_progress","thought_signature":"sig"}',
		'{"type":"function_call_output","call_id":"c","output":[{"type":"input_image","image_url":"url","detail":"high"}]}',
		'{"type":"function_call_output","call_id":"c","output":"text"}',
		'{"type":"reasoning","id":"r","summary":[{"type":"summary_text","text":"thinking"}],"encrypted_content":"encrypted"}'
	] {
		item:=decode_input_item(raw) or { panic(err) }
		roundtrip:=decode_input_item(json2.encode(item.value())) or { panic(err) }
		assert roundtrip.kind==item.kind
	}
}

fn test_vision_only_checks_message_images() {
	image:=ResponseInputContent{kind:.input_image}
	function_request:=Request{input:[ResponseInputItem{kind:.function_call_output,output:ResponseFunctionOutput{kind:.content,content:[image.clone()]}}]}
	assert !is_vision_request(&function_request)
	message_request:=Request{input:[ResponseInputItem{kind:.message,content:[image]}]}
	assert is_vision_request(&message_request)
	mut host:=make_host()
	stream:=stream_response(arc.new(HttpClient{}),'token','api',message_request,true,ChatLocation{wire_name:'native-location'},mut host) or { panic(err) }
	assert host.requests[0].headers['Copilot-Vision-Request']=='true'
	assert host.requests[0].headers['Common']=='header'
	assert host.initiated && host.location=='native-location' && host.token=='token'
	drop_owned(stream)
}

fn test_lazy_stream_filtering_errors_unknown_and_done_continuation() {
	mut host:=TestHost{body_owner:arc.new(Body{}),error_index:7,lines:[
		'event: ignored',
		'data:{"type":"ignored"}',
		'data: ',
		'data: [DONE]suffix',
		'data: {"type":"new.event"}',
		'data: {"type":"response.output_text.delta","item_id":"i","output_index":2,"delta":"hi"}',
		'data: broken',
		'io error slot',
		'data: {"type":"error","error":{"code":"bad","message":"failed"}}'
	]}
	client:=arc.new(HttpClient{})
	mut stream:=stream_response(client.clone(),'token','api',Request{stream:true},false,ChatLocation{},mut host) or { panic(err) }
	assert host.line_index==0 && client.strong_count()==1
	assert host.body_owner.strong_count()==2
	first:=stream.next(mut host) or { panic('event') }; assert first.event.kind==.unknown
	delta:=stream.next(mut host) or { panic('event') }; assert delta.event.kind==.output_text_delta && delta.event.delta=='hi' && delta.event.output_index==2
	invalid:=stream.next(mut host) or { panic('error') }; assert invalid.failed && invalid.error!=''
	io_error:=stream.next(mut host) or { panic('error') }; assert io_error.failed && io_error.error=='reader failed'
	api_error:=stream.next(mut host) or { panic('event') }; assert !api_error.failed && api_error.event.kind==.generic_error
	assert host.logs.len==1 && host.logs[0].contains('broken')
	if _:=stream.next(mut host) { assert false }
	assert host.body_owner.strong_count()==1
	if _:=stream.next(mut host) { assert false }
}

fn test_synthetic_events_and_final_status_precedence() {
	raw:='{"status":"failed","output":[{"type":"message","id":"i","role":"assistant","content":[{"type":"output_text","text":"a"},{"type":"refusal","refusal":"no"},{"type":"output_text","text":"b"}]},{"type":"function_call","call_id":"c","name":"f","arguments":"{}"},{"type":"reasoning","id":"r","summary":[],"encrypted_content":"e"}]}'
	response:=decode_response(raw) or { panic(err) }
	events:=simulate_stream(response)
	assert events.len==10
	assert events[0].event.kind==.created && events[1].event.kind==.output_item_added
	assert events[2].event.delta=='a' && events[3].event.delta=='b'
	assert events[4].event.kind==.output_item_done
	assert events[5].event.output_index==1 && events[6].event.output_index==1
	assert events[9].event.kind==.completed
	assert events[1].event.sequence_number==none
	for pair in [['{"output":[],"incomplete_details":{}}','incomplete'],['{"output":[],"error":{"code":"x","message":"m"},"incomplete_details":{}}','failed']] {
		parsed:=decode_response(pair[0]) or { panic(err) }
		result:=simulate_stream(parsed)
		assert result.last().event.kind.str()==pair[1]
	}
}

fn test_response_schema_required_fields_all_events_and_unknown() {
	for bad in ['{}','{"output":null}','{"output":[{"type":"message","role":"assistant"}]}','{"output":[{"type":"function_call","name":"f","arguments":"{}"}]}','{"output":[],"incomplete_details":{"reason":"unknown"}}'] {
		if _:=decode_response(bad) { assert false }
	}
	for kind in ['response.created','response.completed','response.failed','response.incomplete'] {
		parsed:=decode_event('{"type":"${kind}","response":{"output":[]}}') or { panic(err) }
		assert parsed.response!=none
	}
	for kind in ['response.output_item.added','response.output_item.done'] {
		parsed:=decode_event('{"type":"${kind}","output_index":1,"sequence_number":7,"item":{"type":"function_call","call_id":"c","name":"f","arguments":"{}","thought_signature":"sig"}}') or { panic(err) }
		assert parsed.sequence_number or { u64(0) }==7
	}
	if _:=decode_event('{"type":"response.output_text.delta","item_id":"i","delta":"x"}') { assert false }
	assert (decode_event('{"type":"future.event","anything":null}') or { panic(err) }).kind==.unknown
}

fn test_http_nonstream_and_parse_failure_paths() {
	mut host:=make_host()
	mut stream:=stream_response(arc.new(HttpClient{}),'t','url',Request{},false,ChatLocation{},mut host) or { panic(err) }
	assert (stream.next(mut host) or { panic('created') }).event.kind==.created
	assert (stream.next(mut host) or { panic('completed') }).event.kind==.completed
	if _:=stream.next(mut host) { assert false }
	host.status=500; host.body_text='server error'
	if _:=stream_response(arc.new(HttpClient{}),'t','url',Request{stream:true},false,ChatLocation{},mut host) { assert false } else { assert err.msg()=='Failed to connect to API: 500 status server error' }
	host.status=200; host.body_text='invalid'
	if _:=stream_response(arc.new(HttpClient{}),'t','url',Request{},false,ChatLocation{},mut host) { assert false }
	assert host.logs.len==1 && host.logs[0].contains('invalid')
	host.read_failure='UTF-8 read error'
	if _:=stream_response(arc.new(HttpClient{}),'t','url',Request{},false,ChatLocation{},mut host) { assert false } else { assert err.msg()=='UTF-8 read error' }
	mut missing:=MissingHost{}
	if _:=stream_response(arc.new(HttpClient{}),'t','url',Request{},false,ChatLocation{},mut missing) { assert false } else { assert err.msg().contains('copilot_request_headers') }
}
