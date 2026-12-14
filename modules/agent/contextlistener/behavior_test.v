// vtest vflags: -ownership
module contextlistener

import sync.arc

struct Capture { mut: writes []string }
struct FakeTransport { capture arc.Arc[Capture] mut: lines []string }
fn (mut stream FakeTransport) try_read_line() !ReadLine { if stream.lines.len == 0 { return ReadLine{eof: true} }; return ReadLine{ready: true, line: stream.lines.pop_left()} }
fn (mut stream FakeTransport) write_all(bytes &[]u8) ! { mut capture := unsafe { stream.capture.get() }; capture.writes << bytes.bytestr() }
fn (mut stream FakeTransport) wait(queue &Queue[string]) ! { return error('unexpected wait') }
fn (mut stream FakeTransport) close() {}
fn (mut stream FakeTransport) log(level &string, message &string) {}

struct NativeMock { cancelled arc.Atomic[int] }
fn (mock &NativeMock) cancel() { mock.cancelled.add(1) }
fn (mock &NativeMock) remove() {}
fn (mock &NativeMock) close() {}
fn (mock &NativeMock) accept() !Transport { return error('listener closed') }

struct TestExecutor {
mut:
	servers []ServerTask
	io []IoTask
	dispatch []DispatchTask
	cancelled arc.Atomic[int] = arc.new_atomic(0)
}
fn (mut exec TestExecutor) create_temp_dir(prefix &string) !TemporaryDirectory { assert *prefix == 'zed-mcp'; return own_directory('/tmp/zed-mcp-test', NativeMock{cancelled: exec.cancelled.clone()}) }
fn (mut exec TestExecutor) bind_unix(path &string) !Listener { assert *path == '/tmp/zed-mcp-test/mcp.sock'; return own_listener(NativeMock{cancelled: exec.cancelled.clone()}) }
fn (mut exec TestExecutor) spawn_server(task ServerTask) !TaskHandle { exec.servers << task; return own_task(NativeMock{cancelled: exec.cancelled.clone()}) }
fn (mut exec TestExecutor) spawn_io(task IoTask) { exec.io << task }
fn (mut exec TestExecutor) spawn_dispatch(task DispatchTask) { exec.dispatch << task }
fn (mut exec TestExecutor) spawn_tool(task ToolCallTask) { task.run() }
fn (mut exec TestExecutor) spawn_request(task RequestTask) { task.run() }
fn (mut exec TestExecutor) wait_incoming(queue &Queue[RawRequest]) { panic('unexpected wait') }

struct EchoTool { name string = 'echo' value string = 'ok' fail bool }
fn (tool &EchoTool) name() string { return tool.name.clone() }
fn (tool &EchoTool) input_schema() string { return '{"type":"object","description":"Echo a value"}' }
fn (tool &EchoTool) output_schema() ?string { return '{"type":"object"}' }
fn (tool &EchoTool) annotations() ToolAnnotations { return ToolAnnotations{read_only_hint: true} }
fn (tool &EchoTool) clone_tool() McpServerTool { return EchoTool{name: tool.name.clone(), value: tool.value.clone(), fail: tool.fail} }
fn (tool &EchoTool) parse_input(input &string) !string { if *input == 'null' { return error('required object') }; return checked_json(input)! }
fn (tool &EchoTool) run(input string) !ToolResponse {
	if tool.fail { return error('tool failed') }
	return ToolResponse{content: [ToolResponseContent{json: '{"type":"text","text":"${tool.value}"}'}], structured_content: '{"echo":true}'}
}

struct Handler { fail bool }
fn (handler &Handler) parse_params(params &string) !string { if *params == 'null' { return error('missing parameters') }; return params.clone() }
fn (handler &Handler) call(params string) !string { if handler.fail { return error('handler failed') }; return params }

fn dispatch(server &McpServer, line string, mut executor TestExecutor) string {
	request := parse_request(&line) or { panic(err) }
	incoming := new_queue[RawRequest]()
	outgoing := new_queue[string]()
	incoming.send(request)
	incoming.close()
	task := DispatchTask{registry: server.registry.clone(), incoming: incoming, outgoing: outgoing.clone()}
	task.run(mut executor)
	return outgoing.receive() or { '' }
}

fn test_request_parsing_notifications_and_ids() {
	line := '{"jsonrpc":"2.0","id":8,"method":"tools/list"}'
	request := parse_request(&line) or { panic(err) }
	assert (request.id or { '' }) == '8'
	assert request.params == none
	notification := '{"method":"ping"}'
	assert (parse_request(&notification) or { panic(err) }).id == none
	bad := '{"id":true,"method":"ping"}'
	parse_request(&bad) or { assert err.msg() == 'invalid request id' }
}

fn test_tool_registration_listing_and_live_shared_registry() {
	mut executor := TestExecutor{}
	mut server := new_server(mut executor) or { panic(err) }
	assert *server.socket_path() == '/tmp/zed-mcp-test/mcp.sock'
	server.add_tool(EchoTool{}) or { panic(err) }
	listing := dispatch(&server, '{"id":1,"method":"tools/list"}', mut executor)
	assert listing.contains('"name":"echo"') && listing.contains('"readOnlyHint":true')
	assert listing.contains('"description":"Echo a value"') && listing.contains('"outputSchema"')
	shared_registry := server.registry.clone()
	server.add_tool(EchoTool{value: 'updated'}) or { panic(err) }
	name := 'echo'
	entry := find_tool(&shared_registry, &name) or { panic('missing tool') }
	tool := entry.get().handler.clone_tool()
	result := tool.run('{}') or { panic(err) }
	assert result.content[0].json.contains('updated')
}

fn test_tool_success_failure_invalid_arguments_and_unknown_method() {
	mut executor := TestExecutor{}
	mut server := new_server(mut executor) or { panic(err) }
	server.add_tool(EchoTool{}) or { panic(err) }
	ok := dispatch(&server, '{"id":"x","method":"tools/call","params":{"name":"echo","arguments":{}}}', mut executor)
	assert ok.contains('"isError":false') && ok.contains('"structuredContent":{"echo":true}')
	server.add_tool(EchoTool{fail: true}) or { panic(err) }
	failed := dispatch(&server, '{"id":2,"method":"tools/call","params":{"name":"echo","arguments":{}}}', mut executor)
	assert failed.contains('"isError":true') && failed.contains('tool failed')
	invalid := dispatch(&server, '{"id":3,"method":"tools/call","params":{"name":"echo"}}', mut executor)
	assert invalid.contains('required object') && invalid.contains('"result"')
	missing := dispatch(&server, '{"id":4,"method":"tools/call","params":{"name":"missing"}}', mut executor)
	assert missing.contains('Tool not found: missing') && missing.contains('-32601')
	unknown := dispatch(&server, '{"id":5,"method":"unknown"}', mut executor)
	assert unknown.contains('unhandled method unknown') && unknown.contains('-32601')
	assert dispatch(&server, '{"method":"unknown"}', mut executor) == ''
}

fn test_custom_request_error_codes_and_success() {
	mut executor := TestExecutor{}
	mut server := new_server(mut executor) or { panic(err) }
	server.handle_request('custom', Handler{})
	parse_error := dispatch(&server, '{"id":1,"method":"custom"}', mut executor)
	assert parse_error.contains('-32700')
	success := dispatch(&server, '{"id":2,"method":"custom","params":{"x":1}}', mut executor)
	assert success.contains('"result":{"x":1}')
	server.handle_request('custom', Handler{fail: true})
	failed := dispatch(&server, '{"id":3,"method":"custom","params":{}}', mut executor)
	assert failed.contains('-32603') && failed.contains('handler failed')
}

fn test_line_io_bias_parse_error_and_eof_cleanup() {
	capture := arc.new(Capture{})
	incoming := new_queue[RawRequest]()
	outgoing := new_queue[string]()
	outgoing.send('first output')
	mut task := IoTask{streams: [Transport(FakeTransport{capture: capture.clone(), lines: ['not json', '{"id":7,"method":"tools/list"}']})], outgoing: outgoing, incoming: incoming.clone()}
	task.handle_io() or { panic(err) }
	assert capture.get().writes[0] == 'first output' && capture.get().writes[1] == '\n'
	assert capture.get().writes[2].contains('-32603') && !capture.get().writes[2].contains('"id"')
	assert capture.get().writes[3] == '\n'
	request := incoming.receive() or { panic('missing request') }
	assert (request.id or { '' }) == '7'
	assert incoming.is_closed()
}

fn test_queue_clones_share_delivery_and_closed_state() {
	queue := new_queue[string]()
	clone := queue.clone()
	assert queue.send('owned')
	assert (clone.receive() or { '' }) == 'owned'
	clone.close()
	assert queue.is_closed() && !queue.send('discarded')
}
