// SPDX-License-Identifier: GPL-3.0-or-later
module contextlistener

import json2
import os
import strconv
import sync.arc

type Value = []Value | bool | f64 | i64 | u64 | map[string]Value | string | json2.Null

fn checked_json(text &string) !string {
	_ := json2.decode[Value](*text, strict: true)!
	return text.clone()
}

pub fn new_server(mut executor Executor) !McpServer {
	prefix := 'zed-mcp'
	directory := executor.create_temp_dir(&prefix)!
	path := os.join_path(directory.path, 'mcp.sock')
	listener := executor.bind_unix(&path) or { return error('creating mcp socket: ${err.msg()}') }
	registry := arc.new(Registry{})
	task := executor.spawn_server(ServerTask{directory: directory, listener: listener, registry: registry.clone()})!
	return McpServer{path: path, registry: registry, server_task: task}
}

pub fn (task ServerTask) run(mut executor Executor) {
	defer { drop_owned(task) }
	for {
		stream := task.listener.accept() or { break }
		serve_connection(stream, task.registry.clone(), mut executor)
	}
}

pub fn (mut server McpServer) add_tool(handler McpServerTool) ! {
	input_schema := handler.input_schema()
	input := json2.decode[Value](input_schema, strict: true)!
	mut description := ?string(none)
	if input is map[string]Value {
		if value := input['description'] { if value is string { description = value.clone() } }
	}
	assert description != none, 'Input schema struct must include a doc comment for the tool description'
	output_schema := handler.output_schema()
	if schema := output_schema { _ := checked_json(&schema)! }
	tool := Tool{name: handler.name(), description: description, input_schema: input_schema, output_schema: output_schema, annotations: handler.annotations()}
	key := tool.name.clone()
	entry := arc.new(RegisteredTool{tool: tool, handler: handler})
	mut registry := unsafe { server.registry.get() }
	registry.guard.mutex.lock()
	defer { registry.guard.mutex.unlock() }
	registry.tools[key] = entry
}

pub fn (mut server McpServer) handle_request(method string, handler RequestHandler) {
	mut registry := unsafe { server.registry.get() }
	registry.guard.mutex.lock()
	defer { registry.guard.mutex.unlock() }
	registry.handlers[method] = arc.new(RegisteredHandler{handler: handler})
}

pub fn (server &'a McpServer) socket_path['a]() &'a string { return &server.path }

pub fn (server &McpServer) serve(stream Transport, mut executor Executor) {
	serve_connection(stream, server.registry.clone(), mut executor)
}

fn serve_connection(stream Transport, registry arc.Arc[Registry], mut executor Executor) {
	incoming := new_queue[RawRequest]()
	outgoing := new_queue[string]()
	executor.spawn_io(IoTask{streams: [stream], incoming: incoming.clone(), outgoing: outgoing.clone()})
	executor.spawn_dispatch(DispatchTask{registry: registry, incoming: incoming, outgoing: outgoing})
}

fn find_tool(shared_registry &arc.Arc[Registry], name &string) ?arc.Arc[RegisteredTool] {
	mut registry := unsafe { shared_registry.get() }
	registry.guard.mutex.lock()
	defer { registry.guard.mutex.unlock() }
	if *name in registry.tools { return registry.tools[*name].clone() }
	return none
}

fn find_handler(shared_registry &arc.Arc[Registry], name &string) ?arc.Arc[RegisteredHandler] {
	mut registry := unsafe { shared_registry.get() }
	registry.guard.mutex.lock()
	defer { registry.guard.mutex.unlock() }
	if *name in registry.handlers { return registry.handlers[*name].clone() }
	return none
}

pub fn (task DispatchTask) run(mut executor Executor) {
	defer { drop_owned(task) }
	for {
		request := task.incoming.receive() or {
			if task.incoming.is_closed() { break }
			executor.wait_incoming(&task.incoming)
			continue
		}
		id := request.id or { continue }
		if request.method == 'tools/call' {
			handle_call_tool(id.clone(), request.params, &task.registry, &task.outgoing, mut executor)
		} else if request.method == 'tools/list' {
			handle_list_tools(&id, &task.registry, &task.outgoing)
		} else if handler := find_handler(&task.registry, &request.method) {
			executor.spawn_request(RequestTask{id: id.clone(), registered: handler, params: request.params, outgoing: task.outgoing.clone()})
		} else { send_err(&id, 'unhandled method ${request.method}', &task.outgoing) }
	}
}

fn success_response(id &string, body &string) string { return '{"jsonrpc":"2.0","id":${*id},"result":${*body}}' }
fn error_response(id &string, code int, message &string) string { return '{"jsonrpc":"2.0","id":${*id},"error":{"message":${json2.encode(*message)},"code":${code}}}' }

fn annotations_json(value &ToolAnnotations) string {
	mut fields := []string{}
	if title := value.title { fields << '"title":${json2.encode(title)}' }
	if hint := value.read_only_hint { fields << '"readOnlyHint":${hint}' }
	if hint := value.destructive_hint { fields << '"destructiveHint":${hint}' }
	if hint := value.idempotent_hint { fields << '"idempotentHint":${hint}' }
	if hint := value.open_world_hint { fields << '"openWorldHint":${hint}' }
	return '{${fields.join(',')}}'
}

fn tool_json(tool &Tool) string {
	mut fields := ['"name":${json2.encode(tool.name)}', '"inputSchema":${tool.input_schema}', '"annotations":${annotations_json(&tool.annotations)}']
	if description := tool.description { fields << '"description":${json2.encode(description)}' }
	if schema := tool.output_schema { fields << '"outputSchema":${schema}' }
	return '{${fields.join(',')}}'
}

fn handle_list_tools(id &string, shared_registry &arc.Arc[Registry], outgoing &Queue[string]) {
	mut tools := []string{}
	{
		mut registry := unsafe { shared_registry.get() }
		registry.guard.mutex.lock()
		defer { registry.guard.mutex.unlock() }
		for _, entry in registry.tools { tools << tool_json(&entry.get().tool) }
	}
	body := '{"tools":[${tools.join(',')}]}'
	outgoing.send(success_response(id, &body))
}

struct CallToolParams {
	name string @[required]
	arguments string @[raw]
}

fn handle_call_tool(id string, params ?string, registry &arc.Arc[Registry], outgoing &Queue[string], mut executor Executor) {
	raw := params or { 'null' }
	value := json2.decode[CallToolParams](raw, strict: true) or { send_err(&id, err.msg(), outgoing); return }
	tool := find_tool(registry, &value.name) or { send_err(&id, 'Tool not found: ${value.name}', outgoing); return }
	input := if value.arguments == '' || value.arguments == 'null' { ?string(none) } else { ?string(value.arguments.clone()) }
	executor.spawn_tool(ToolCallTask{id: id, registered: tool, params: input, outgoing: outgoing.clone()})
}

pub fn (task ToolCallTask) run() {
	defer { drop_owned(task) }
	tool := task.registered.get().handler.clone_tool()
	raw := if params := task.params { params.clone() } else { 'null' }
	mut content := []string{}
	mut structured := ?string(none)
	mut failure := false
	if input := tool.parse_input(&raw) {
		if result := tool.run(input) {
			for entry in result.content { content << checked_json(&entry.json) or { 'null' } }
			if result.structured_content != 'null' { structured = checked_json(&result.structured_content) or { 'null' } }
		} else { failure = true; content << '{"type":"text","text":${json2.encode(err.msg())}}' }
	} else { failure = true; content << '{"type":"text","text":${json2.encode(err.msg())}}' }
	mut fields := ['"content":[${content.join(',')}]', '"isError":${failure}']
	if value := structured { fields << '"structuredContent":${value}' }
	body := '{${fields.join(',')}}'
	task.outgoing.send(success_response(&task.id, &body))
}

pub fn (task RequestTask) run() {
	defer { drop_owned(task) }
	raw := if params := task.params { params.clone() } else { 'null' }
	params := task.registered.get().handler.parse_params(&raw) or { message := err.msg(); task.outgoing.send(error_response(&task.id, -32700, &message)); return }
	if result := task.registered.get().handler.call(params) {
		value := checked_json(&result) or { 'null' }
		task.outgoing.send(success_response(&task.id, &value))
	} else { message := err.msg(); task.outgoing.send(error_response(&task.id, -32603, &message)) }
}

pub fn send_err(id &string, message string, outgoing &Queue[string]) { outgoing.send(error_response(id, -32601, &message)) }

struct RequestEnvelope {
	id string @[raw]
	method string @[required]
	params string @[raw]
}

pub fn parse_request(line &string) !RawRequest {
	value := json2.decode[RequestEnvelope](*line, strict: true)!
	mut id := ?string(none)
	if value.id != '' && value.id != 'null' {
		if value.id.starts_with('"') {
			_ := json2.decode[string](value.id, strict: true)!
		} else if value.id.starts_with('-') {
			_ := strconv.parse_int(value.id, 10, 64) or { return error('invalid request id') }
		} else {
			_ := strconv.parse_uint(value.id, 10, 64) or { return error('invalid request id') }
		}
		id = value.id.clone()
	}
	params := if value.params == '' || value.params == 'null' { ?string(none) } else { ?string(value.params.clone()) }
	return RawRequest{id: id, method: value.method.clone(), params: params}
}

pub fn (mut task IoTask) handle_io() ! {
	defer { task.incoming.close(); task.outgoing.close() }
	for {
		// select_biased gives already queued output precedence over input.
		if message := task.outgoing.receive() {
			level := 'trace'
			trace := 'send: ${message}'
			task.streams[0].log(&level, &trace)
			bytes := message.bytes()
			task.streams[0].write_all(&bytes)!
			newline := [u8(`\n`)]
			task.streams[0].write_all(&newline)!
			continue
		}
		if task.outgoing.is_closed() { break }
		line := task.streams[0].try_read_line()!
		if line.eof { break }
		if !line.ready { task.streams[0].wait(&task.outgoing)!; continue }
		level := 'trace'
		trace := 'recv: ${line.line}'
		task.streams[0].log(&level, &trace)
		if request := parse_request(&line.line) {
			if !task.incoming.send(request) {
				failure_level := 'error'
				failure := 'failed to send incoming request: channel closed'
				task.streams[0].log(&failure_level, &failure)
			}
		} else {
			error_level := 'error'
			error_message := 'failed to parse incoming message: ${err.msg()}. Raw: ${line.line}'
			task.streams[0].log(&error_level, &error_message)
			message := 'Failed to parse: ${err.msg()}'
			response := '{"jsonrpc":"2.0","error":{"code":-32603,"message":${json2.encode(message)}}}'
			bytes := response.bytes()
			task.streams[0].write_all(&bytes)!
			newline := [u8(`\n`)]
			task.streams[0].write_all(&newline)!
		}
	}
}
