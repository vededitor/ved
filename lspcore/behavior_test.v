// SPDX-License-Identifier: GPL-3.0-or-later
module lspcore

import sync.arc
import x.json2

struct WireFixture {
	kind    string
	id      int
	text_id string
	method  string
	params  string
}

struct Records {
mut:
	next_id          int
	created          int
	released         int
	payload_drops    int
	live             map[int]string
	events           []string
	messages         []WireFixture
	stderr           [][]u8
	input_closed     bool
	stderr_closed    bool
	clock_ns         u64
	yields           int
	future_pending   bool
	future_error     bool
	future_rpc_error bool
	decode_error     bool
	write_error      bool
	spawn_error      bool
	init_error       bool
	kill_error       bool
	root_is_dir      bool = true
	bytes            []u8
	writes           []string
}

fn records() SharedCell[Records] {
	assert queue_len() == 0
	return shared_cell(Records{})
}

fn created(state &SharedCell[Records], name string) int {
	mut guard := write_recover(state)
	mut r := unsafe { guard.get() }
	r.next_id++
	id := r.next_id
	r.created++
	r.live[id] = name
	release_guard(guard)
	return id
}

fn released(state &SharedCell[Records], id int) {
	mut guard := write_recover(state)
	mut r := unsafe { guard.get() }
	assert id in r.live, '${id} released twice'
	r.live.delete(id)
	r.released++
	release_guard(guard)
}

fn payload_dropped(state &SharedCell[Records]) {
	mut guard := write_recover(state)
	mut r := unsafe { guard.get() }
	r.payload_drops++
	release_guard(guard)
}

fn event(state &SharedCell[Records], text string) {
	mut guard := write_recover(state)
	mut r := unsafe { guard.get() }
	r.events << text
	release_guard(guard)
}

fn finish_records(state &SharedCell[Records]) {
	assert queue_len() == 0
	mut guard := read_recover(state)
	assert guard.get().live.len == 0, '${guard.get().live}'
	assert guard.get().created == guard.get().released
	assert guard.get().created == guard.get().payload_drops
	release_guard(guard)
	assert state.strong_count() == 1, '${state.strong_count()}'
}

struct MockResource implements Drop {
	id int
mut:
	state SharedCell[Records]
}

fn (native &MockResource) release() { released(&native.state, native.id) }

@[markused]
fn (mut native MockResource) drop() {
	payload_dropped(&native.state)
	native.state.drop()
}

fn fixture_resource(state &SharedCell[Records], name string) Resource {
	return resource(MockResource{ id: created(state, name), state: state.clone() })
}

struct TrackedFailure implements IError, Drop {
mut:
	resource Resource
}

fn (_ &TrackedFailure) msg() string { return 'native operation failed' }

fn (_ &TrackedFailure) code() int { return 0 }

@[markused]
fn (mut error TrackedFailure) drop() { error.resource.drop() }

struct TaskProgress {
mut:
	done      bool
	cancelled bool
	detached  bool
	result    TaskPoll = .pending
}

struct ScheduledEntry implements Drop {
	id int
mut:
	jobs     []Job
	progress SharedCell[TaskProgress]
}

@[markused]
fn (mut entry ScheduledEntry) drop() {
	entry.jobs = []Job{}
	entry.progress.drop()
}

struct ScheduleQueue {
mut:
	entries []ScheduledEntry
}

__global (
	scheduler = shared_cell(ScheduleQueue{})
)

fn queue_len() int {
	mut guard := read_recover(&scheduler)
	defer { guard.drop() }
	return guard.get().entries.len
}

fn queue_push(entry ScheduledEntry) {
	mut guard := write_recover(&scheduler)
	mut table := unsafe { guard.get() }
	table.entries << entry
	release_guard(guard)
}

fn queue_pop() ScheduledEntry {
	mut guard := write_recover(&scheduler)
	mut table := unsafe { guard.get() }
	entry := table.entries.pop_left()
	release_guard(guard)
	return entry
}

fn queue_replace(entries []ScheduledEntry) {
	mut guard := write_recover(&scheduler)
	mut table := unsafe { guard.get() }
	table.entries = entries
	release_guard(guard)
}

fn remove_queued(id int) {
	mut retained := []ScheduledEntry{}
	for queue_len() > 0 {
		entry := queue_pop()
		if entry.id == id { drop_owned(entry) } else { retained << entry }
	}
	queue_replace(retained)
}

fn pump_once() {
	mut pending := []ScheduledEntry{}
	for queue_len() > 0 {
		mut entry := queue_pop()
		mut guard := read_recover(&entry.progress)
		cancelled := guard.get().cancelled
		release_guard(guard)
		if cancelled {
			drop_owned(entry)
			continue
		}
		mut work := entry.jobs.pop()
		mut failed := false
		ready := work.poll() or {
			drop_owned(err)
			failed = true
			true
		}
		if ready {
			result := if failed { TaskPoll.none_value } else { work.completion() }
			mut update := write_recover(&entry.progress)
			mut value := unsafe { update.get() }
			value.done = true
			value.result = result
			release_guard(update)
			drop_owned(work)
			drop_owned(entry)
		} else {
			entry.jobs << work
			pending << entry
		}
	}
	queue_replace(pending)
}

fn pump(count int) {
	for _ in 0 .. count { pump_once() }
}

fn drain_fixture(state &SharedCell[Records]) {
	mut guard := write_recover(state)
	mut r := unsafe { guard.get() }
	r.clock_ns += 100_000_000_000
	release_guard(guard)
	for _ in 0 .. 128 {
		if queue_len() == 0 { return }
		pump_once()
	}
	assert queue_len() == 0, 'executor retained ${queue_len()} unfinished jobs'
}

struct MockTask implements Drop {
	id int
mut:
	state    SharedCell[Records]
	progress SharedCell[TaskProgress]
}

fn (native &MockTask) poll() !TaskPoll {
	mut guard := read_recover(&native.progress)
	defer { guard.drop() }
	return if guard.get().cancelled {
		.none_value
	} else if guard.get().done {
		guard.get().result
	} else {
		.pending
	}
}

fn (native &MockTask) cancel() {
	mut guard := write_recover(&native.progress)
	mut p := unsafe { guard.get() }
	p.cancelled = true
	release_guard(guard)
	event(&native.state, 'task:cancel:${native.id}')
	remove_queued(native.id)
}

fn (native &MockTask) detach() {
	mut guard := write_recover(&native.progress)
	mut p := unsafe { guard.get() }
	p.detached = true
	release_guard(guard)
}

fn (native &MockTask) release() { released(&native.state, native.id) }

@[markused]
fn (mut native MockTask) drop() {
	payload_dropped(&native.state)
	native.state.drop()
	native.progress.drop()
}

struct MockTimer implements Drop {
	id       int
	deadline u64
mut:
	state SharedCell[Records]
}

fn (native &MockTimer) poll() bool {
	mut guard := read_recover(&native.state)
	defer { guard.drop() }
	return guard.get().clock_ns >= native.deadline
}

fn (native &MockTimer) cancel() { event(&native.state, 'timer:cancel') }

fn (native &MockTimer) release() { released(&native.state, native.id) }

@[markused]
fn (mut native MockTimer) drop() {
	payload_dropped(&native.state)
	native.state.drop()
}

struct MockExecutor implements Drop {
	id int
mut:
	state SharedCell[Records]
}

fn (native &MockExecutor) spawn(work Job, foreground bool) Task {
	id := created(&native.state, 'task')
	progress := shared_cell(TaskProgress{})
	queue_push(ScheduledEntry{ id: id, jobs: [work], progress: progress.clone() })
	event(&native.state, if foreground { 'spawn:foreground' } else { 'spawn:background' })
	return task(MockTask{ id: id, state: native.state.clone(), progress: progress })
}

fn (native &MockExecutor) timer(duration_ns u64) Timer {
	return timer(MockTimer{ id: created(&native.state, 'timer'), deadline: native.now_ns() + duration_ns, state: native.state.clone() }, duration_ns)
}

fn (native &MockExecutor) now_ns() u64 {
	mut guard := read_recover(&native.state)
	defer { guard.drop() }
	return guard.get().clock_ns
}

fn (native &MockExecutor) yield_now() {
	mut guard := write_recover(&native.state)
	mut r := unsafe { guard.get() }
	r.yields++
	release_guard(guard)
}

fn (native &MockExecutor) log(level LogLevel, text string) {
	event(&native.state, '${level}:${text}')
}

fn (native &MockExecutor) release() { released(&native.state, native.id) }

@[markused]
fn (mut native MockExecutor) drop() {
	payload_dropped(&native.state)
	native.state.drop()
}

fn fixture_executor(state &SharedCell[Records]) Executor {
	return executor(MockExecutor{ id: created(state, 'executor'), state: state.clone() })
}

struct MockDecoder implements Drop {
	id   int
	kind DecoderKind
mut:
	state SharedCell[Records]
}

fn (native &MockDecoder) is_unit() bool { return native.kind == .unit }

fn (native &MockDecoder) decode(raw string) !Payload {
	mut guard := read_recover(&native.state)
	failed := guard.get().decode_error
	release_guard(guard)
	if failed {
		return TrackedFailure{ resource: fixture_resource(&native.state, 'decode_error_capture') }
	}
	if native.kind == .unit {
		assert raw == 'null'
		return unit_payload()
	}
	json2.decode[json2.Any](raw) or {
		drop_owned(err)
		return TrackedFailure{ resource: fixture_resource(&native.state, 'json_error_capture') }
	}
	return json_payload(raw)
}

fn (native &MockDecoder) release() { released(&native.state, native.id) }

@[markused]
fn (mut native MockDecoder) drop() {
	payload_dropped(&native.state)
	native.state.drop()
}

fn fixture_decoder(state &SharedCell[Records], kind DecoderKind) Decoder {
	return decoder(MockDecoder{ id: created(state, 'decoder'), kind: kind, state: state.clone() })
}

struct MockFuture implements Drop {
	id int
mut:
	state   SharedCell[Records]
	capture Resource
}

fn (native &MockFuture) poll() !ResponsePoll {
	mut guard := read_recover(&native.state)
	pending := guard.get().future_pending
	failed := guard.get().future_error
	rpc := guard.get().future_rpc_error
	release_guard(guard)
	if pending { return ResponsePoll{} }
	if failed {
		return TrackedFailure{ resource: fixture_resource(&native.state, 'future_error_capture') }
	}
	if rpc { return server_cancelled() }
	return ResponsePoll{ ready: true, values: [Payload{ json: '{"ok":true}'.to_owned(), captures: [native.capture.clone()] }] }
}

fn (native &MockFuture) cancel() { event(&native.state, 'future:cancel') }

fn (native &MockFuture) release() { released(&native.state, native.id) }

@[markused]
fn (mut native MockFuture) drop() {
	payload_dropped(&native.state)
	native.capture.drop()
	native.state.drop()
}

fn fixture_future(state &SharedCell[Records]) ResponseFuture {
	return response_future(MockFuture{ id: created(state, 'response_future'), state: state.clone(), capture: fixture_resource(state, 'future_capture') })
}

struct MockNotification implements Drop {
	id int
mut:
	state   SharedCell[Records]
	capture Resource
}

fn (mut native MockNotification) call(params Payload, executor &Executor) {
	event(&native.state, 'notification:${params.kind}:${params.json}')
}

fn (mut native MockNotification) release() { released(&native.state, native.id) }

@[markused]
fn (mut native MockNotification) drop() {
	payload_dropped(&native.state)
	native.capture.drop()
	native.state.drop()
}

fn fixture_notification(state &SharedCell[Records]) NativeNotificationCallback {
	return MockNotification{ id: created(state, 'notification_callback'), state: state.clone(), capture: fixture_resource(state, 'notification_capture') }
}

struct MockRequest implements Drop {
	id int
mut:
	state   SharedCell[Records]
	capture Resource
}

fn (mut native MockRequest) call(params Payload, executor &Executor) ResponseFuture {
	event(&native.state, 'request:${params.json}')
	return fixture_future(&native.state)
}

fn (mut native MockRequest) release() { released(&native.state, native.id) }

@[markused]
fn (mut native MockRequest) drop() {
	payload_dropped(&native.state)
	native.capture.drop()
	native.state.drop()
}

fn fixture_request(state &SharedCell[Records]) NativeRequestCallback {
	return MockRequest{ id: created(state, 'request_callback'), state: state.clone(), capture: fixture_resource(state, 'request_capture') }
}

struct MockIo implements Drop {
	id int
mut:
	state   SharedCell[Records]
	capture Resource
}

fn (mut native MockIo) call(kind IoKind, message &string) {
	event(&native.state, 'io:${kind}:${*message}')
}

fn (mut native MockIo) release() { released(&native.state, native.id) }

@[markused]
fn (mut native MockIo) drop() {
	payload_dropped(&native.state)
	native.capture.drop()
	native.state.drop()
}

fn fixture_io(state &SharedCell[Records]) NativeIoCallback {
	return MockIo{ id: created(state, 'io_callback'), state: state.clone(), capture: fixture_resource(state, 'io_capture') }
}

struct MockReader implements Drop {
	id int
mut:
	state SharedCell[Records]
}

fn (native &MockReader) poll_line() !ReadPoll {
	mut guard := write_recover(&native.state)
	mut r := unsafe { guard.get() }
	if r.stderr.len > 0 {
		bytes := r.stderr.pop_left()
		release_guard(guard)
		return ReadPoll{ state: .item, bytes: bytes }
	}
	closed := r.stderr_closed
	release_guard(guard)
	return ReadPoll{ state: if closed { .closed } else { .pending } }
}

fn (native &MockReader) cancel() { event(&native.state, 'reader:cancel') }

fn (native &MockReader) release() { released(&native.state, native.id) }

@[markused]
fn (mut native MockReader) drop() {
	payload_dropped(&native.state)
	native.state.drop()
}

fn fixture_reader(state &SharedCell[Records]) Reader {
	return reader(MockReader{ id: created(state, 'reader'), state: state.clone() })
}

struct MockWrite implements Drop {
	id int
mut:
	state   SharedCell[Records]
	capture Resource
}

fn (native &MockWrite) poll() !bool {
	mut guard := read_recover(&native.state)
	failed := guard.get().write_error
	release_guard(guard)
	if failed {
		return TrackedFailure{ resource: fixture_resource(&native.state, 'write_error_capture') }
	}
	return true
}

fn (native &MockWrite) cancel() { event(&native.state, 'write:cancel') }

fn (native &MockWrite) release() { released(&native.state, native.id) }

@[markused]
fn (mut native MockWrite) drop() {
	payload_dropped(&native.state)
	native.capture.drop()
	native.state.drop()
}

struct MockWriter implements Drop {
	id int
mut:
	state   SharedCell[Records]
	capture Resource
}

fn (native &MockWriter) write_all(bytes []u8) WriteFuture {
	mut guard := write_recover(&native.state)
	mut r := unsafe { guard.get() }
	r.bytes << bytes
	r.writes << bytes.bytestr()
	release_guard(guard)
	return write_future(MockWrite{ id: created(&native.state, 'write_future'), state: native.state.clone(), capture: native.capture.clone() })
}

fn (native &MockWriter) flush() WriteFuture {
	event(&native.state, 'flush')
	return write_future(MockWrite{ id: created(&native.state, 'flush_future'), state: native.state.clone(), capture: native.capture.clone() })
}

fn (native &MockWriter) release() { released(&native.state, native.id) }

@[markused]
fn (mut native MockWriter) drop() {
	payload_dropped(&native.state)
	native.capture.drop()
	native.state.drop()
}

fn fixture_writer(state &SharedCell[Records]) Writer {
	return writer(MockWriter{ id: created(state, 'writer'), state: state.clone(), capture: fixture_resource(state, 'writer_capture') })
}

struct MockProcess implements Drop {
	identity int
mut:
	state SharedCell[Records]
}

fn (_ &MockProcess) id() u32 { return 4242 }

fn (native &MockProcess) kill() ! {
	event(&native.state, 'process:kill')
	mut guard := read_recover(&native.state)
	failed := guard.get().kill_error
	release_guard(guard)
	if failed {
		return TrackedFailure{ resource: fixture_resource(&native.state, 'kill_error_capture') }
	}
}

fn (native &MockProcess) release() { released(&native.state, native.identity) }

@[markused]
fn (mut native MockProcess) drop() {
	payload_dropped(&native.state)
	native.state.drop()
}

fn fixture_process(state &SharedCell[Records]) Process {
	return process(MockProcess{ identity: created(state, 'process'), state: state.clone() })
}

struct MockInput implements Drop {
	id int
mut:
	state     SharedCell[Records]
	readers   []Reader
	responses SharedCell[ResponseHandlers]
	io        SharedCell[IoHandlers]
	executor  Executor
}

fn (native &MockInput) next() !IncomingPoll {
	mut guard := write_recover(&native.state)
	mut r := unsafe { guard.get() }
	if r.messages.len == 0 {
		closed := r.input_closed
		release_guard(guard)
		return IncomingPoll{ state: if closed { .closed } else { .pending } }
	}
	wire := r.messages.pop_left()
	release_guard(guard)
	if wire.kind == 'response' {
		if pending := deliver_response(&native.responses, int_request_id(wire.id), RpcResult{ values: [wire.params.clone()] }) {
			mut task := pending
			task.detach()
		}
		return IncomingPoll{}
	}
	mut ids := []RequestId{}
	if wire.kind == 'request' {
		ids << if wire.text_id.len > 0 {
			string_request_id(wire.text_id.clone())
		} else {
			int_request_id(wire.id)
		}
	}
	mut params := []Payload{}
	if wire.params.len > 0 { params << json_payload(wire.params.clone()) }
	return IncomingPoll{ state: .item, messages: [IncomingMessage{ ids: ids, method: wire.method.clone(), params: params }] }
}

fn (_ &MockInput) finish() !bool { return true }

fn (native &MockInput) cancel() { event(&native.state, 'input:cancel') }

fn (native &MockInput) release() { released(&native.state, native.id) }

@[markused]
fn (mut native MockInput) drop() {
	payload_dropped(&native.state)
	native.readers = []Reader{}
	native.responses.drop()
	native.io.drop()
	native.executor.drop()
	native.state.drop()
}

struct MockPlatform implements Drop {
	id int
mut:
	state SharedCell[Records]
}

fn (native &MockPlatform) path_is_directory(path &string) bool {
	mut guard := read_recover(&native.state)
	defer { guard.drop() }
	return guard.get().root_is_dir
}

fn (_ &MockPlatform) path_parent(path &string) ?string {
	i := path.last_index('/') or { return none }
	return path[..i]
}

fn (_ &MockPlatform) uri_from_file_path(path &string) !string {
	if !path.starts_with('/') { return connection_error('relative path') }
	return 'file://${*path}'
}

fn (_ &MockPlatform) uri_file_path(uri &string) !string {
	if !uri.starts_with('file://') { return connection_error('not file') }
	return uri[7..].replace('%20', ' ')
}

fn (_ &MockPlatform) uri_path_segments(uri &string) []string { return uri.split('/') }

fn (_ &MockPlatform) uri_path(uri &string) string { return uri.clone() }

fn (_ &MockPlatform) file_name_lossy(path &string) ?string {
	trimmed := path.trim_right('/')
	if trimmed.len == 0 { return none }
	return trimmed.all_after_last('/')
}

fn (_ &MockPlatform) path_lossy(path &string) string { return path.clone() }

fn (native &MockPlatform) spawn(spec SpawnSpec) !SpawnedProcess {
	assert spec.stdin_piped && spec.stdout_piped && spec.stderr_piped && spec.kill_on_drop
	event(&native.state, 'spawn:${spec.working_directory}:${spec.binary.path}:${spec.binary.arguments}')
	mut guard := read_recover(&native.state)
	failed := guard.get().spawn_error
	release_guard(guard)
	if failed {
		return TrackedFailure{ resource: fixture_resource(&native.state, 'spawn_error_capture') }
	}
	return SpawnedProcess{ stdin: [fixture_writer(&native.state)], stdout: [fixture_reader(&native.state)], stderr: [fixture_reader(&native.state)], processes: [fixture_process(&native.state)] }
}

fn (native &MockPlatform) make_input_handler(stdout Reader, responses SharedCell[ResponseHandlers], io SharedCell[IoHandlers], executor Executor) InputHandler {
	return input_handler(MockInput{ id: created(&native.state, 'input_handler'), state: native.state.clone(), readers: [stdout], responses: responses, io: io, executor: executor })
}

fn (native &MockPlatform) decoder(kind DecoderKind) Decoder {
	return fixture_decoder(&native.state, kind)
}

fn (native &MockPlatform) decode_initialize(raw &string) !InitializeResponse {
	mut guard := read_recover(&native.state)
	failed := guard.get().init_error
	release_guard(guard)
	if failed {
		return TrackedFailure{ resource: fixture_resource(&native.state, 'initialize_error_capture') }
	}
	return InitializeResponse{ capabilities: ServerCapabilities{ json: '{"hoverProvider":true}'.to_owned(), workspace_change_notifications: .enabled }, server_info: [ServerInfo{ name: 'initialized-server'.to_owned(), version: ['v1.2.3'.to_owned()] }] }
}

fn (_ &MockPlatform) process_id() u32 { return 42 }

fn (_ &MockPlatform) client_info() ?ClientInfo {
	return ClientInfo{ name: 'Zed Preview'.to_owned(), version: '0.1.2'.to_owned() }
}

fn (_ &MockPlatform) should_redact(key &string) bool {
	return key.contains('TOKEN') || key.contains('SECRET')
}

fn (native &MockPlatform) release() { released(&native.state, native.id) }

@[markused]
fn (mut native MockPlatform) drop() {
	payload_dropped(&native.state)
	native.state.drop()
}

fn fixture_platform(state &SharedCell[Records]) Platform {
	return platform(MockPlatform{ id: created(state, 'platform'), state: state.clone() })
}

struct FixtureServer {
mut:
	servers   []LanguageServer
	receivers []OutboundReceiver
}

fn bare_server(state &SharedCell[Records], folders bool) FixtureServer {
	mut channel := outbound_channel()
	mut folder_values := []SharedCell[WorkspaceFolders]{}
	if folders {
		folder_values << shared_cell(WorkspaceFolders{ uris: ['file:///root'.to_owned()] })
	}
	return FixtureServer{
		servers:   [LanguageServer{
			identity:              LanguageServerId{ value: 7 }
			next_id:               atomic_id(0)
			outbound:              channel.senders.pop()
			server_name:           language_server_name_from_proto('server'.to_owned())
			process_label:         language_server_name_from_proto('binary'.to_owned())
			binary_info:           LanguageServerBinary{
				path:      '/bin/server'.to_owned()
				arguments: ['--stdio'.to_owned()]
				env:       [Environment{
					values: {
						'API_TOKEN': 'secret'.to_owned()
						'NORMAL':    'visible'.to_owned()
					}
				}]
			}
			caps:                  shared_cell(ServerCapabilities{})
			config:                arc.new(Configuration{ settings: '{"user":true}'.to_owned() })
			code_actions:          [['quickfix'.to_owned()]]
			notification_handlers: shared_cell(NotificationHandlers{})
			response_handlers:     shared_cell(ResponseHandlers{})
			pending_respond_tasks: shared_cell(PendingTasks{})
			io_handlers:           shared_cell(IoHandlers{})
			executor:              fixture_executor(state)
			io_tasks:              shared_cell(IoTasks{})
			child:                 shared_cell(ProcessState{ values: [fixture_process(state)] })
			folders:               folder_values
			root_uri:              'file:///root'.to_owned()
			platform:              fixture_platform(state)
		}]
		receivers: [channel.receivers.pop()]
	}
}

fn fixture_arguments(state &SharedCell[Records]) ServerArguments {
	return ServerArguments{
		server_id:         LanguageServerId{ value: 7 }
		name:              language_server_name_from_proto('server'.to_owned())
		binary:            LanguageServerBinary{
			path:      '/bin/server'.to_owned()
			arguments: ['--stdio'.to_owned()]
			env:       [Environment{
				values: {
					'NORMAL': 'value'.to_owned()
				}
			}]
		}
		stderr_capture:    shared_cell(StderrCapture{ values: [''.to_owned()] })
		workspace_folders: [shared_cell(WorkspaceFolders{ uris: ['file:///root'.to_owned()] })]
		executor:          fixture_executor(state)
		platform:          fixture_platform(state)
		code_action_kinds: [['quickfix'.to_owned()]]
	}
}

fn pop_message(receiver &OutboundReceiver) string {
	mut packet := receiver.poll()
	assert packet.state == .item
	mut value := packet.messages.pop()
	return value.serialize()
}

fn dispatch_direct(server &LanguageServer, message IncomingMessage) {
	mut owned := message
	mut guard := write_recover(&server.notification_handlers)
	mut handlers := unsafe { guard.get() }
	mut handled := false
	for i in 0 .. handlers.entries.len {
		if handlers.entries[i].method == owned.method {
			handlers.entries[i].handlers[0].call(mut owned, &server.executor)
			handled = true
			break
		}
	}
	release_guard(guard)
	assert handled
}

fn send_reply(server &LanguageServer, id int, json string) {
	mut task := deliver_response(&server.response_handlers, int_request_id(id), RpcResult{ values: [json] }) or { panic('missing response owner') }
	task.detach()
	pump(2)
}

fn test_shared_names_borrow_clone_equality_and_error_codes() {
	mut name := language_server_name_from_proto('rust-analyzer'.to_owned())
	clone := name.clone()
	borrowed := name.as_ref()
	assert *borrowed == 'rust-analyzer'
	assert *name.as_os_str() == 'rust-analyzer'
	expected := 'rust-analyzer'
	assert name.equals(&expected)
	drop_owned(name)
	assert clone.str() == expected
	drop_owned(clone)
	assert language_server_id_from_proto(123).to_proto() == 123
	assert language_server_id_from_proto(123).str() == '123'
	for code in [-32700, -32601, -32803, -32802, -32801, 7] {
		assert response_error_code_from(code).to_i64() == code
	}
	method := 'm'
	error := method_not_found(&method)
	assert error.str() == 'Unrecognized method `m`'
	assert server_cancelled().is_request_denied()
	assert ResponseError{ error_code: response_error_code_from(-32801) }.is_request_denied()
	assert !ResponseError{ error_code: response_error_code_from(-32700) }.is_request_denied()
}

fn test_retrigger_default_and_json_cancellation_data() {
	state := records()
	executor := fixture_executor(&state)
	for raw in ['{"retriggerRequest":true}', '{}', 'null', '"invalid"', '{"retriggerRequest":"wrong"}',
		'{'] {
		error := ResponseError{ error_code: response_error_code_from(-32802), data: [raw.clone()] }
		assert error.should_retrigger(&executor), raw
	}
	no := ResponseError{ error_code: response_error_code_from(-32802), data: ['{"retriggerRequest":false}'.to_owned()] }
	assert !no.should_retrigger(&executor)
	assert server_cancelled().should_retrigger(&executor)
	other := ResponseError{ error_code: response_error_code_from(-32801), data: ['{"retriggerRequest":true}'.to_owned()] }
	assert !other.should_retrigger(&executor)
	drop_owned(executor)
	finish_records(&state)
	drop_owned(state)
}

fn test_unit_deserialization_ignores_spurious_wire_parameters_and_retains_decoder() {
	state := records()
	decoder := fixture_decoder(&state, .unit)
	result := deserialize_params(json_payload('{"spurious":true}'.to_owned()), &decoder) or { panic(err) }
	assert result.kind == .unit
	text := 'invalid wire result'
	result2 := deserialize_result(&text, &decoder) or { panic(err) }
	assert result2.kind == .unit
	drop_owned(result)
	drop_owned(result2)
	drop_owned(decoder)
	finish_records(&state)
	drop_owned(state)
}

fn test_deferred_serialization_and_weak_sender_release_captured_native_owners() {
	state := records()
	mut channel := outbound_channel()
	sender := channel.senders.pop()
	receiver := channel.receivers.pop()
	weak := sender.downgrade()
	retained := fixture_resource(&state, 'serialization_capture')
	notify_internal(&sender, 'hello', Payload{ json: '{"x":1}'.to_owned(), captures: [retained.clone()] }) or { panic(err) }
	assert retained.strong_count() == 2
	body := pop_message(&receiver)
	assert body == '{"jsonrpc":"2.0","method":"hello","params":{"x":1}}'
	assert retained.strong_count() == 1
	drop_owned(sender)
	assert weak.upgrade() == none
	assert receiver.poll().state == .closed
	drop_owned(receiver)
	drop_owned(weak)
	drop_owned(retained)
	finish_records(&state)
	drop_owned(state)
}

fn test_subscription_detach_and_drop_release_callback_captures_and_expire_weak_tables() {
	state := records()
	mut fixture := bare_server(&state, false)
	server := fixture.servers.pop()
	receiver := fixture.receivers.pop()
	mut subscription := server.on_notification('changed'.to_owned(), fixture_decoder(&state, .json), fixture_notification(&state))
	dispatch_direct(&server, IncomingMessage{ method: 'changed', params: [json_payload('{"v":1}')] })
	subscription.detach()
	drop_owned(subscription)
	dispatch_direct(&server, IncomingMessage{ method: 'changed', params: [json_payload('{}')] })
	method := 'changed'
	server.remove_notification_handler(&method)
	io := server.on_io(fixture_io(&state))
	visible := 'visible'
	notify_io(&server.io_handlers, .stdout, &visible)
	drop_owned(io)
	late := server.on_notification('late'.to_owned(), fixture_decoder(&state, .unit), fixture_notification(&state))
	drop_owned(server)
	drop_owned(late)
	drop_owned(receiver)
	finish_records(&state)
	drop_owned(state)
}

fn test_custom_request_response_success_error_and_native_future_cancellation() {
	for mode in 0 .. 4 {
		state := records()
		mut fixture := bare_server(&state, false)
		server := fixture.servers.pop()
		receiver := fixture.receivers.pop()
		mut guard := write_recover(&state)
		mut r := unsafe { guard.get() }
		r.future_error = mode == 1
		r.future_rpc_error = mode == 2
		r.future_pending = mode == 3
		release_guard(guard)
		sub := server.on_request('work'.to_owned(), fixture_decoder(&state, .json), fixture_request(&state))
		dispatch_direct(&server, IncomingMessage{ method: 'work', ids: [string_request_id('abc'.to_owned())], params: [json_payload('{}')] })
		if mode == 3 {
			cancel_id := string_request_id('abc')
			remove_pending(&server.pending_respond_tasks, &cancel_id)
		} else {
			pump(2)
			response := pop_message(&receiver)
			if mode == 0 {
				assert response.contains('"result":{"ok":true}')
			}
			if mode == 1 {
				assert response.contains('"code":-32803')
			}
			if mode == 2 {
				assert response.contains('"code":-32802')
			}
		}
		drop_owned(sub)
		drop_owned(server)
		drop_owned(receiver)
		finish_records(&state)
		drop_owned(state)
	}
}

fn test_request_parse_failure_sends_typed_error_and_ignores_missing_id() {
	state := records()
	mut fixture := bare_server(&state, false)
	server := fixture.servers.pop()
	receiver := fixture.receivers.pop()
	sub := server.on_request('work'.to_owned(), fixture_decoder(&state, .json), fixture_request(&state))
	dispatch_direct(&server, IncomingMessage{ method: 'work', params: [json_payload('bad')] })
	assert receiver.poll().state == .pending
	dispatch_direct(&server, IncomingMessage{ method: 'work', ids: [int_request_id(4)], params: [json_payload('bad')] })
	response := pop_message(&receiver)
	assert response.contains('"code":-32700')
	drop_owned(sub)
	drop_owned(server)
	drop_owned(receiver)
	finish_records(&state)
	drop_owned(state)
}

fn test_request_success_decoding_and_typed_rpc_failure_release_oneshot_owners() {
	for mode in 0 .. 3 {
		state := records()
		mut fixture := bare_server(&state, false)
		server := fixture.servers.pop()
		receiver := fixture.receivers.pop()
		mut request := server.request('lookup'.to_owned(), json_payload('{"q":1}'), 1000, fixture_decoder(&state, .json))
		assert request.id() == 0
		body := pop_message(&receiver)
		assert body.contains('"id":0') && body.contains('"params":{"q":1}')
		assert request.poll() == none
		if mode == 2 {
			mut task := deliver_response(&server.response_handlers, int_request_id(request.id()), RpcResult{ errors: [server_cancelled()] }) or { panic('response missing') }
			task.detach()
			pump(2)
		} else {
			if mode == 1 {
				mut guard := write_recover(&state)
				mut r := unsafe { guard.get() }
				r.decode_error = true
				release_guard(guard)
			}
			send_reply(&server, request.id(), '{"value":7}'.to_owned())
		}
		mut response := request.poll() or { panic('not delivered') }
		if mode == 0 {
			assert response.values.len == 1 && response.values[0].json == '{"value":7}'
		}
		if mode == 1 {
			assert response.errors[0].message.contains('failed to deserialize response')
		}
		if mode == 2 {
			assert response.errors[0].rpc[0].is_request_denied()
		}
		drop_owned(response)
		drop_owned(request)
		assert receiver.poll().state == .pending
		drop_owned(server)
		drop_owned(receiver)
		finish_records(&state)
		drop_owned(state)
	}
}

fn test_timeout_sends_cancel_removes_handler_and_abandonment_keeps_weak_sender_weak() {
	for mode in 0 .. 3 {
		state := records()
		mut fixture := bare_server(&state, false)
		server := fixture.servers.pop()
		receiver := fixture.receivers.pop()
		mut request := server.request('slow'.to_owned(), unit_payload(), 50, fixture_decoder(&state, .unit))
		body := pop_message(&receiver)
		assert !body.contains('params')
		if mode != 2 {
			assert request.poll() == none
		}
		if mode == 0 {
			mut guard := write_recover(&state)
			mut r := unsafe { guard.get() }
			r.clock_ns = 51
			release_guard(guard)
			result := request.poll() or { panic('timeout missing') }
			assert result.kind == .timeout
			assert pop_message(&receiver).contains('"method":"$/cancelRequest"')
			mut read := read_recover(&server.response_handlers)
			assert read.get().entries.len == 0
			release_guard(read)
			drop_owned(result)
			drop_owned(request)
			assert receiver.poll().state == .pending
		} else if mode == 1 {
			drop_owned(request)
			assert pop_message(&receiver).contains('"method":"$/cancelRequest"')
		} else {
			// The source installs the cancellation defer only once the future is polled.
			drop_owned(request)
			assert receiver.poll().state == .pending
		}
		drop_owned(server)
		drop_owned(receiver)
		finish_records(&state)
		drop_owned(state)
	}
}

fn test_request_reset_startup_errors_and_disabled_timeouts() {
	for mode in 0 .. 4 {
		state := records()
		mut fixture := bare_server(&state, false)
		server := fixture.servers.pop()
		receiver := fixture.receivers.pop()
		if mode == 1 { clear_responses(&server.response_handlers) }
		if mode == 2 { server.outbound.close() }
		mut request := server.request('wait'.to_owned(), unit_payload(), if mode == 3 {
			max_duration_ns
		} else {
			u64(0)
		}, fixture_decoder(&state, .unit))
		if mode in [0, 3] {
			assert request.poll() == none
			clear_responses(&server.response_handlers)
			result := request.poll() or { panic('reset missing') }
			assert result.kind == .connection_reset
			drop_owned(result)
		} else {
			result := request.poll() or { panic('startup error missing') }
			assert result.errors.len == 1
			assert result.errors[0].message.contains(if mode == 1 {
				'server shut down'
			} else {
				'failed to write'
			})
			drop_owned(result)
		}
		drop_owned(request)
		drop_owned(server)
		drop_owned(receiver)
		finish_records(&state)
		drop_owned(state)
	}
}

fn test_workspace_folders_preserve_pinned_asymmetric_capability_checks_and_sorted_differences() {
	state := records()
	mut fixture := bare_server(&state, true)
	server := fixture.servers.pop()
	receiver := fixture.receivers.pop()
	server.add_workspace_folder('file:///new'.to_owned())
	assert server.workspace_folders() == ['file:///root']
	mut guard := write_recover(&server.caps)
	mut caps := unsafe { guard.get() }
	caps.workspace_change_notifications = .enabled
	release_guard(guard)
	server.add_workspace_folder('file:///new'.to_owned())
	added := pop_message(&receiver)
	assert added.contains('"name":"new"')
	server.add_workspace_folder('file:///new'.to_owned())
	assert receiver.poll().state == .pending
	server.remove_workspace_folder('file:///new'.to_owned())
	assert server.workspace_folders() == ['file:///new', 'file:///root']
	mut disabled := write_recover(&server.caps)
	mut cap := unsafe { disabled.get() }
	cap.workspace_change_notifications = .disabled
	release_guard(disabled)
	server.remove_workspace_folder('file:///new'.to_owned())
	removed := pop_message(&receiver)
	assert removed.contains('"removed":[{"uri":"file:///new"')
	server.set_workspace_folders(['file:///z'.to_owned(), 'file:///a'.to_owned(),
		'file:///z'.to_owned()])
	changed := pop_message(&receiver)
	assert changed.contains('"removed":[{"uri":"file:///root"')
	assert server.workspace_folders() == ['file:///a', 'file:///z']
	server.set_workspace_folders(['file:///a'.to_owned(), 'file:///z'.to_owned()])
	assert receiver.poll().state == .pending
	drop_owned(server)
	drop_owned(receiver)
	finish_records(&state)
	drop_owned(state)
}

fn test_metadata_configuration_redaction_and_buffer_notifications() {
	state := records()
	mut fixture := bare_server(&state, false)
	mut server := fixture.servers.pop()
	receiver := fixture.receivers.pop()
	assert server.name().str() == 'server'
	assert server.server_id().to_proto() == 7
	assert *server.process_name() == 'binary'
	assert server.process_id() or { 0 } == 4242
	assert *server.configuration() == '{"user":true}'
	kinds := server.code_action_kinds() or { panic('missing code actions') }
	assert kinds.len == 1 && (*kinds)[0] == 'quickfix'
	assert server.binary().path == '/bin/server'
	debug := server.binary().debug(&server.platform)
	assert !debug.contains('secret') && debug.contains('REDACTED') && debug.contains('visible')
	server.server_name = language_server_name_from_proto('gopls'.to_owned())
	server.server_version = [language_server_name_from_proto('{"Version":"vv0.21.1"}'.to_owned())]
	assert (server.readable_version() or { panic('version missing') }).str() == '0.21.1'
	server.server_version = [language_server_name_from_proto('not-json'.to_owned())]
	assert (server.readable_version() or { panic('version missing') }).str() == 'not-json'
	assert (server.version() or { panic('version missing') }).str() == 'not-json'
	server.register_buffer('file:///a'.to_owned(), 'rust'.to_owned(), 3, 'x\ny'.to_owned())
	opened := pop_message(&receiver)
	assert opened.contains('"languageId":"rust"') && opened.contains('"version":3') && opened.contains('x\\ny')
	server.unregister_buffer('file:///a'.to_owned())
	assert pop_message(&receiver).contains('textDocument/didClose')
	drop_owned(server)
	drop_owned(receiver)
	finish_records(&state)
	drop_owned(state)
}

fn test_default_initialize_parameters_keep_complete_capability_shapes_and_switches() {
	state := records()
	mut fixture := bare_server(&state, false)
	server := fixture.servers.pop()
	receiver := fixture.receivers.pop()
	for pull in [false, true] {
		for augments in [false, true] {
			params := server.default_initialize_params(pull, augments)
			assert params.process_id == 42 && params.root_path == '/root' && params.root_uri == 'file:///root'
			assert params.workspace_folders.len == 1 && params.workspace_folders[0].name == 'root'
			assert params.client_info[0].name == 'Zed Preview'
			assert params.capabilities.contains('"positionEncodings":["utf-16"]')
			assert params.capabilities.contains('"augmentsSyntaxTokens":${augments}')
			assert params.capabilities.contains('"diagnostic":') == pull
			assert params.capabilities.contains('"diagnostics":{"refreshSupport":true}') == pull
			assert params.capabilities.contains('"properties":["additionalTextEdits","command","detail","documentation"]')
			assert !params.capabilities.contains('"properties":["textEdit"')
			assert params.capabilities.contains('"itemDefaults":["commitCharacters","editRange","insertTextMode","insertTextFormat","data"]')
			assert params.capabilities.contains('"serverCancelSupport":true') && params.capabilities.contains('"label"') && params.capabilities.contains('"lifetime"')
			assert params.capabilities.contains('"collapsedText":true') && params.capabilities.contains('"serverStatusNotification":true')
			encoded := params.encode()
			assert !encoded.contains('initializationOptions') && !encoded.contains('"trace"') && !encoded.contains('"locale"')
		}
	}
	drop_owned(server)
	drop_owned(receiver)
	finish_records(&state)
	drop_owned(state)
}

fn test_initialize_owns_server_until_result_and_installs_capabilities_configuration_version() {
	for failed in [false, true] {
		state := records()
		mut fixture := bare_server(&state, false)
		server := fixture.servers.pop()
		receiver := fixture.receivers.pop()
		params := server.default_initialize_params(false, true)
		mut initialize := server.initialize(params, arc.new(Configuration{ settings: '{"changed":true}'.to_owned() }), 1000)
		request_body := pop_message(&receiver)
		assert request_body.contains('"method":"initialize"')
		assert !(initialize.poll() or { panic(err) }).ready
		responses := initialize.servers[0].response_handlers.clone()
		mut response_task := deliver_response(&responses, int_request_id(0), RpcResult{ values: ['{}'.to_owned()] }) or { panic('initial request missing') }
		response_task.detach()
		pump(2)
		release_shared(responses)
		if failed {
			mut guard := write_recover(&state)
			mut r := unsafe { guard.get() }
			r.init_error = true
			release_guard(guard)
		}
		if mut result := initialize.poll() {
			assert !failed && result.ready
			shared := result.servers.pop()
			assert *shared.borrow().configuration() == '{"changed":true}'
			assert shared.borrow().capabilities().json == '{"hoverProvider":true}'
			assert *shared.borrow().process_name() == 'initialized-server'
			assert (shared.borrow().version() or { panic('missing version') }).str() == 'v1.2.3'
			assert pop_message(&receiver).contains('"method":"initialized"')
			drop_owned(shared)
		} else {
			assert failed
			assert err.msg().contains('initializing server')
			drop_owned(err)
		}
		drop_owned(initialize)
		drop_owned(receiver)
		finish_records(&state)
		drop_owned(state)
	}
}

fn test_incoming_dispatch_cancel_unhandled_requests_and_eof_release_native_stream() {
	state := records()
	mut fixture := bare_server(&state, false)
	server := fixture.servers.pop()
	receiver := fixture.receivers.pop()
	notification := server.on_notification('notice'.to_owned(), fixture_decoder(&state, .json), fixture_notification(&state))
	request := server.on_request('work'.to_owned(), fixture_decoder(&state, .json), fixture_request(&state))
	mut guard := write_recover(&state)
	mut r := unsafe { guard.get() }
	r.future_pending = true
	r.messages << WireFixture{ kind: 'request', id: 9, method: 'work', params: '{}' }
	r.messages << WireFixture{ kind: 'notification', method: '$/cancelRequest', params: '{"id":9}' }
	r.messages << WireFixture{ kind: 'notification', method: 'notice', params: '{"x":1}' }
	r.messages << WireFixture{ kind: 'request', id: 10, method: 'missing', params: '{}' }
	r.input_closed = true
	release_guard(guard)
	mut input := handle_incoming_messages(fixture_reader(&state), DefaultUnhandled{ executor: server.executor.clone(), server_id: server.identity }, server.notification_handlers.clone(), server.response_handlers.clone(), server.pending_respond_tasks.clone(), server.io_handlers.clone(), server.executor.clone(), server.outbound.clone(), &server.platform)
	for _ in 0 .. 6 { if input.poll() or { panic(err) } { break } }
	response := pop_message(&receiver)
	assert response.contains('"code":-32601') && response.contains('"id":10')
	mut read := read_recover(&state)
	assert read.get().yields == 3
	assert read.get().events.contains('future:cancel')
	assert read.get().events.any(it.contains('notification:json:{"x":1}'))
	release_guard(read)
	drop_owned(input)
	drop_owned(notification)
	drop_owned(request)
	drop_owned(server)
	drop_owned(receiver)
	finish_records(&state)
	drop_owned(state)
}

fn test_stderr_validates_utf8_notifies_io_appends_capture_and_yields() {
	state := records()
	mut fixture := bare_server(&state, false)
	server := fixture.servers.pop()
	receiver := fixture.receivers.pop()
	sub := server.on_io(fixture_io(&state))
	capture := shared_cell(StderrCapture{ values: ['prefix:'.to_owned()] })
	mut guard := write_recover(&state)
	mut r := unsafe { guard.get() }
	r.stderr << 'hello\n'.bytes()
	r.stderr << [u8(0xff), 10]
	r.stderr_closed = true
	release_guard(guard)
	mut work := handle_stderr(fixture_reader(&state), server.io_handlers.clone(), capture.clone(), server.executor.clone())
	assert !(work.poll() or { panic(err) })
	assert !(work.poll() or { panic(err) })
	assert work.poll() or { panic(err) }
	mut got := read_recover(&capture)
	assert got.get().values == ['prefix:hello\n']
	release_guard(got)
	mut read := read_recover(&state)
	assert read.get().yields == 2
	assert read.get().events.contains('io:stderr:hello\n')
	release_guard(read)
	drop_owned(work)
	release_shared(capture)
	drop_owned(sub)
	drop_owned(server)
	drop_owned(receiver)
	finish_records(&state)
	drop_owned(state)
}

fn test_outgoing_framing_uses_utf8_byte_length_flushes_and_closes_barrier() {
	state := records()
	executor := fixture_executor(&state)
	mut channel := outbound_channel()
	sender := channel.senders.pop()
	receiver := channel.receivers.pop()
	mut barrier := barrier_channel()
	done := barrier.receivers.pop()
	responses := shared_cell(ResponseHandlers{})
	io := shared_cell(IoHandlers{})
	sender.send(serialized_message('é'.to_owned())) or { panic(err) }
	sender.close()
	mut output := handle_outgoing_messages(fixture_writer(&state), receiver, barrier.senders.pop(), responses.clone(), io.clone(), executor.clone())
	for _ in 0 .. 8 { if output.poll() or { panic(err) } { break } }
	assert done.poll()
	mut read := read_recover(&state)
	assert read.get().writes == ['Content-Length: ', '2', '\r\n\r\n', 'é']
	assert read.get().events.contains('flush')
	release_guard(read)
	mut closed := read_recover(&responses)
	assert !closed.get().active
	release_guard(closed)
	drop_owned(output)
	drop_owned(done)
	drop_owned(sender)
	release_shared(responses)
	release_shared(io)
	drop_owned(executor)
	finish_records(&state)
	drop_owned(state)
}

fn test_outgoing_error_releases_inflight_write_and_clears_response_handlers() {
	state := records()
	executor := fixture_executor(&state)
	mut channel := outbound_channel()
	sender := channel.senders.pop()
	receiver := channel.receivers.pop()
	mut barrier := barrier_channel()
	done := barrier.receivers.pop()
	responses := shared_cell(ResponseHandlers{})
	io := shared_cell(IoHandlers{})
	sender.send(serialized_message('message'.to_owned())) or { panic(err) }
	mut guard := write_recover(&state)
	mut r := unsafe { guard.get() }
	r.write_error = true
	release_guard(guard)
	mut output := handle_outgoing_messages(fixture_writer(&state), receiver, barrier.senders.pop(), responses.clone(), io.clone(), executor.clone())
	if _ := output.poll() {
		assert false
	} else {
		drop_owned(err)
	}
	drop_owned(output)
	assert done.poll()
	mut closed := read_recover(&responses)
	assert !closed.get().active
	release_guard(closed)
	drop_owned(done)
	drop_owned(sender)
	release_shared(responses)
	release_shared(io)
	drop_owned(executor)
	finish_records(&state)
	drop_owned(state)
}

fn test_new_server_pipeline_and_drop_shutdown_release_all_native_process_io_and_jobs() {
	state := records()
	args := fixture_arguments(&state)
	root := '/root'
	server := new_server(args, &root) or { panic(err) }
	assert server.process_id() or { 0 } == 4242
	server.notify('ready', json_payload('{"ok":true}'.to_owned())) or { panic(err) }
	pump(10)
	mut read := read_recover(&state)
	assert read.get().bytes.bytestr().contains('"method":"ready"')
	release_guard(read)
	drop_owned(server)
	drain_fixture(&state)
	mut done := read_recover(&state)
	assert done.get().events.contains('process:kill')
	assert done.get().events.any(it.contains('language server shutdown finished'))
	release_guard(done)
	finish_records(&state)
	drop_owned(state)
}

fn test_shutdown_response_drains_output_before_cancelling_io_and_killing_child() {
	state := records()
	args := fixture_arguments(&state)
	root := '/root'
	server := new_server(args, &root) or { panic(err) }
	mut shutdown := server.shutdown() or { panic('shutdown missing') }
	assert server.shutdown() == none
	assert !(shutdown.poll() or { panic(err) })
	send_reply(&server, shutdown.requests[0].id(), 'null'.to_owned())
	assert !(shutdown.poll() or { panic(err) })
	pump(20)
	assert shutdown.poll() or { panic(err) }
	mut read := read_recover(&state)
	assert read.get().bytes.bytestr().contains('"method":"exit"')
	assert read.get().events.contains('process:kill')
	release_guard(read)
	drop_owned(shutdown)
	drop_owned(server)
	drain_fixture(&state)
	finish_records(&state)
	drop_owned(state)
}

fn test_shutdown_outer_timeout_and_native_kill_failure_release_error_payload() {
	state := records()
	args := fixture_arguments(&state)
	root := '/root'
	server := new_server(args, &root) or { panic(err) }
	mut shutdown := server.shutdown() or { panic('shutdown missing') }
	// Keep the request deadline pending to exercise the independent overall timer.
	shutdown.requests[0].state.timers = [never_timer()]
	mut guard := write_recover(&state)
	mut r := unsafe { guard.get() }
	r.clock_ns = server_shutdown_timeout_ns + 1
	r.kill_error = true
	release_guard(guard)
	assert shutdown.poll() or { panic(err) }
	mut read := read_recover(&state)
	assert read.get().events.any(it.contains('failed to kill language server'))
	release_guard(read)
	drop_owned(shutdown)
	drop_owned(server)
	drain_fixture(&state)
	finish_records(&state)
	drop_owned(state)
}

fn test_spawn_failure_and_non_directory_working_dir_release_owned_arguments() {
	state := records()
	mut guard := write_recover(&state)
	mut r := unsafe { guard.get() }
	r.spawn_error = true
	r.root_is_dir = false
	release_guard(guard)
	args := fixture_arguments(&state)
	root := '/root/file.rs'
	if _ := new_server(args, &root) {
		assert false
	} else {
		assert err.msg().contains('failed to spawn command')
		drop_owned(err)
	}
	mut read := read_recover(&state)
	assert read.get().events.any(it.starts_with('spawn:/root:/bin/server'))
	release_guard(read)
	finish_records(&state)
	drop_owned(state)
}

fn test_cancel_id_decoder_rejects_non_integer_numeric_and_wrong_variant_values() {
	for raw in ['{"id":1.5}', '{"id":null}', '{"id":true}', '{"id":[]}', '{"id":2147483648}',
		'{"id":{"present":true,"value":{"integer":9}}}', '{}'] {
		assert cancel_request_id(&raw) == none, raw
	}
	numeric := '{"id":-7}'
	assert (cancel_request_id(&numeric) or { panic('id missing') }).integer == -7
	textual := '{"id":"abc"}'
	assert (cancel_request_id(&textual) or { panic('id missing') }).text == 'abc'
	escaped := '{"id":"a\\nb"}'
	assert (cancel_request_id(&escaped) or { panic('escaped id missing') }).text == 'a\nb'
}

fn test_name_derived_equality_ordering_and_transparent_json_use_value_not_arc_identity() {
	left := language_server_name_from_proto('server'.to_owned())
	right := language_server_name_from_proto('server'.to_owned())
	later := language_server_name_from_proto('z-server'.to_owned())
	assert left == right && left < later
	assert left.hash_key() == right.hash_key()
	assert left.to_json() == '"server"'
	raw := '"line\\nbreak"'
	decoded := language_server_name_from_json(&raw) or { panic(err) }
	assert decoded.str() == 'line\nbreak'
	for invalid in ['null', '42', '{}', '[]'] {
		if _ := language_server_name_from_json(&invalid) {
			assert false
		} else {
			drop_owned(err)
		}
	}
	assert language_server_name_json_schema() == '{"type":"string"}'
}
