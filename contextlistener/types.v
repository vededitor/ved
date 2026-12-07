// SPDX-License-Identifier: GPL-3.0-or-later
// Translation of crates/context_server/src/listener.rs.
module contextlistener

import sync
import sync.arc

pub struct ToolAnnotations implements IClone {
pub:
	title ?string
	read_only_hint ?bool
	destructive_hint ?bool
	idempotent_hint ?bool
	open_world_hint ?bool
}

pub fn default_annotations() ToolAnnotations { return ToolAnnotations{} }

// Content and schemas cross the existing context_server types/serde boundary
// as owned JSON. The listener validates their JSON before serializing them.
pub struct ToolResponseContent implements IClone { pub: json string }
pub struct ToolResponse { pub: content []ToolResponseContent structured_content string = 'null' }

pub interface McpServerTool {
	name() string
	input_schema() string
	output_schema() ?string
	annotations() ToolAnnotations
	clone_tool() McpServerTool
	parse_input(json &string) !string
	run(input string) !ToolResponse
}

pub fn run_tool(tool &McpServerTool, input string) !ToolResponse { return tool.run(input)! }

pub interface RequestHandler {
	parse_params(json &string) !string
	call(params string) !string
}

pub struct Tool implements IClone {
pub:
	name string
	description ?string
	input_schema string
	output_schema ?string
	annotations ToolAnnotations
}

struct RegisteredTool { tool Tool handler McpServerTool }
struct RegisteredHandler { handler RequestHandler }

struct MutexOwner implements Drop { mut: mutex &sync.Mutex = sync.new_mutex() }
fn (mut owner MutexOwner) drop() { owner.mutex.destroy(); unsafe { free(owner.mutex) } }

struct Registry {
mut:
	guard MutexOwner
	tools map[string]arc.Arc[RegisteredTool]
	handlers map[string]arc.Arc[RegisteredHandler]
}

pub struct RawRequest {
pub:
	id ?string
	method string
	params ?string
}

struct QueueState[T] {
mut:
	guard MutexOwner
	items []T
	closed bool
}

pub struct Queue[T] { state arc.Arc[QueueState[T]] }
pub fn new_queue[T]() Queue[T] { return Queue[T]{state: arc.new(QueueState[T]{})} }
pub fn (queue &Queue[T]) clone() Queue[T] { return Queue[T]{state: queue.state.clone()} }
pub fn (queue &Queue[T]) send(value T) bool {
	mut state := unsafe { queue.state.get() }
	state.guard.mutex.lock()
	defer { state.guard.mutex.unlock() }
	if state.closed { return false }
	state.items << value
	return true
}
pub fn (queue &Queue[T]) receive() ?T {
	mut state := unsafe { queue.state.get() }
	state.guard.mutex.lock()
	defer { state.guard.mutex.unlock() }
	if state.items.len == 0 { return none }
	return state.items.pop_left()
}
pub fn (queue &Queue[T]) close() {
	mut state := unsafe { queue.state.get() }
	state.guard.mutex.lock()
	defer { state.guard.mutex.unlock() }
	state.closed = true
}
pub fn (queue &Queue[T]) is_closed() bool {
	mut state := unsafe { queue.state.get() }
	state.guard.mutex.lock()
	defer { state.guard.mutex.unlock() }
	return state.closed
}

pub struct ReadLine { pub: ready bool eof bool line string }
pub interface Transport {
mut:
	try_read_line() !ReadLine
	write_all(bytes &[]u8) !
	wait(outgoing &Queue[string]) !
	close()
	log(level &string, message &string)
}

pub struct IoTask implements Drop {
mut:
	streams []Transport
	dropped bool
pub:
	outgoing Queue[string]
	incoming Queue[RawRequest]
}
pub fn (mut task IoTask) drop() {
	if task.dropped { return }
	task.dropped = true
	for task.streams.len > 0 { mut stream := task.streams.pop(); stream.close(); drop_owned(stream) }
	unsafe { task.streams.free() }
	task.incoming.state.drop()
	task.outgoing.state.drop()
}

pub struct ToolCallTask {
	id string
	registered arc.Arc[RegisteredTool]
	params ?string
	outgoing Queue[string]
}
pub struct RequestTask {
	id string
	registered arc.Arc[RegisteredHandler]
	params ?string
	outgoing Queue[string]
}
pub struct DispatchTask { registry arc.Arc[Registry] incoming Queue[RawRequest] outgoing Queue[string] }

pub interface ListenerApi { accept() !Transport close() }
pub struct Listener implements Drop { mut: apis []ListenerApi }
pub fn own_listener(api ListenerApi) Listener { return Listener{apis: [api]} }
pub fn (listener &Listener) accept() !Transport { return listener.apis[0].accept()! }
pub fn (mut listener Listener) drop() {
	for listener.apis.len > 0 { api := listener.apis.pop(); api.close(); drop_owned(api) }
	unsafe { listener.apis.free() }
}
pub interface TempDirectoryApi { remove() }
pub struct TemporaryDirectory implements Drop { pub: path string mut: apis []TempDirectoryApi }
pub fn own_directory(path string, api TempDirectoryApi) TemporaryDirectory { return TemporaryDirectory{path: path, apis: [api]} }
pub fn (mut directory TemporaryDirectory) drop() {
	for directory.apis.len > 0 { api := directory.apis.pop(); api.remove(); drop_owned(api) }
	unsafe { directory.apis.free(); directory.path.free() }
}
pub interface TaskApi { cancel() }
pub struct TaskHandle implements Drop { mut: apis []TaskApi }
pub fn own_task(api TaskApi) TaskHandle { return TaskHandle{apis: [api]} }
pub fn (mut handle TaskHandle) drop() {
	for handle.apis.len > 0 { api := handle.apis.pop(); api.cancel(); drop_owned(api) }
	unsafe { handle.apis.free() }
}

pub struct ServerTask { directory TemporaryDirectory listener Listener registry arc.Arc[Registry] }

// Native Unix listeners, schema generation and GPUI scheduling are explicit
// service boundaries. The executor must wake a waiting IO task when its
// outgoing queue changes and preserve per-connection request ordering.
pub interface Executor {
mut:
	create_temp_dir(prefix &string) !TemporaryDirectory
	bind_unix(path &string) !Listener
	spawn_server(task ServerTask) !TaskHandle
	spawn_io(task IoTask)
	spawn_dispatch(task DispatchTask)
	spawn_tool(task ToolCallTask)
	spawn_request(task RequestTask)
	wait_incoming(queue &Queue[RawRequest])
}

pub struct McpServer {
	path string
	registry arc.Arc[Registry]
	server_task TaskHandle
}
