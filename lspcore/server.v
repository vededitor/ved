// SPDX-License-Identifier: GPL-3.0-or-later
module lspcore

import sync.arc
import x.json2

pub struct IoTasks {
pub mut:
	tasks       []Task
	output_done []BarrierReceiver
}

pub struct ServerArguments implements Drop {
pub mut:
	server_id         LanguageServerId
	name              LanguageServerName
	binary            LanguageServerBinary
	root_uri          string
	code_action_kinds [][]string
	stderr_capture    SharedCell[StderrCapture]
	workspace_folders []SharedCell[WorkspaceFolders]
	executor          Executor
	platform          Platform
}

pub struct LanguageServer implements Drop {
mut:
	identity              LanguageServerId
	next_id               AtomicId
	outbound              OutboundSender
	server_name           LanguageServerName
	server_version        []LanguageServerName
	process_label         LanguageServerName
	binary_info           LanguageServerBinary
	caps                  SharedCell[ServerCapabilities]
	config                arc.Arc[Configuration]
	code_actions          [][]string
	notification_handlers SharedCell[NotificationHandlers]
	response_handlers     SharedCell[ResponseHandlers]
	pending_respond_tasks SharedCell[PendingTasks]
	io_handlers           SharedCell[IoHandlers]
	executor              Executor
	io_tasks              SharedCell[IoTasks]
	child                 SharedCell[ProcessState]
	folders               []SharedCell[WorkspaceFolders]
	root_uri              string
	platform              Platform
}

pub fn new_server(args ServerArguments, root_path &string) !LanguageServer {
	working_dir := if args.platform.native().path_is_directory(root_path) {
		root_path.clone()
	} else {
		args.platform.native().path_parent(root_path) or { '/'.to_owned() }
	}
	root_uri := args.platform.native().uri_from_file_path(&working_dir) or {
		drop_owned(err)
		return connection_error('${working_dir} is not a valid URI')
	}
	args.executor.log(.info, 'starting language server process. binary path: ${args.binary.path}, working directory: ${working_dir}, args: ${args.binary.arguments}')
	mut child := args.platform.native().spawn(SpawnSpec{
		binary:            args.binary.clone()
		working_directory: working_dir
		environment:       if args.binary.env.len > 0 {
			args.binary.env[0].values.clone()
		} else {
			map[string]string{}
		}
	}) or {
		message := err.msg()
		drop_owned(err)
		return connection_error('failed to spawn command ${args.binary.path}: ${message}')
	}
	assert child.stdin.len == 1 && child.stdout.len == 1 && child.stderr.len == 1 && child.processes.len == 1
	mut stderr_readers := []Reader{}
	for child.stderr.len > 0 { stderr_readers << child.stderr.pop() }
	mut processes := []Process{}
	for child.processes.len > 0 { processes << child.processes.pop() }
	return new_internal(args, root_uri, child.stdin.pop(), child.stdout.pop(), stderr_readers, processes, none)
}

pub fn new_internal(args ServerArguments, root_uri string, stdin Writer, stdout Reader, stderr []Reader, processes []Process, on_unhandled ?NativeUnhandledCallback) LanguageServer {
	mut outbound := outbound_channel()
	mut serialized := outbound_channel()
	mut output_done := barrier_channel()
	notifications := shared_cell(NotificationHandlers{})
	responses := shared_cell(ResponseHandlers{})
	pending := shared_cell(PendingTasks{})
	io := shared_cell(IoHandlers{})
	outbound_tx := outbound.senders.pop()
	unhandled := on_unhandled or { NativeUnhandledCallback(DefaultUnhandled{ executor: args.executor.clone(), server_id: args.server_id }) }
	stdout_task := args.executor.spawn(logged_job(job(handle_incoming_messages(stdout, unhandled, notifications.clone(), responses.clone(), pending.clone(), io.clone(), args.executor.clone(), outbound_tx.clone(), &args.platform)), args.executor.clone()), true)
	mut stderr_readers := stderr
	stderr_task := if stderr_readers.len > 0 {
		args.executor.spawn(logged_job(job(handle_stderr(stderr_readers.pop(), io.clone(), args.stderr_capture.clone(), args.executor.clone())), args.executor.clone()), false)
	} else {
		args.executor.spawn(job(EmptyInputJob{}), false)
	}
	input_task := args.executor.spawn(job(JoinInputJob{ tasks: [stdout_task, stderr_task] }), false)
	output_task := args.executor.spawn(logged_job(job(handle_outgoing_messages(stdin, serialized.receivers.pop(), output_done.senders.pop(), responses.clone(), io.clone(), args.executor.clone())), args.executor.clone()), false)
	args.executor.detach(job(SerializeJob{ input: [outbound.receivers.pop()], output: [serialized.senders.pop()] }), false)
	process_label := args.platform.native().file_name_lossy(&args.binary.path) or { ''.to_owned() }
	mut folders := []SharedCell[WorkspaceFolders]{}
	for i in 0 .. args.workspace_folders.len { folders << args.workspace_folders[i].clone() }
	return LanguageServer{
		identity:              args.server_id
		next_id:               atomic_id(0)
		outbound:              outbound_tx
		server_name:           args.name.clone()
		process_label:         language_server_name_from_proto(process_label)
		binary_info:           args.binary.clone()
		caps:                  shared_cell(ServerCapabilities{})
		config:                arc.new(Configuration{})
		code_actions:          args.code_action_kinds.clone()
		notification_handlers: notifications
		response_handlers:     responses
		pending_respond_tasks: pending
		io_handlers:           io
		executor:              args.executor.clone()
		io_tasks:              shared_cell(IoTasks{ tasks: [input_task, output_task], output_done: [output_done.receivers.pop()] })
		child:                 shared_cell(ProcessState{ values: processes })
		folders:               folders
		root_uri:              root_uri
		platform:              args.platform.clone()
	}
}

pub fn (server &'a LanguageServer) code_action_kinds['a]() ?&'a []string {
	if server.code_actions.len == 0 { return none }
	return &server.code_actions[0]
}

pub fn (server &LanguageServer) name() LanguageServerName { return server.server_name.clone() }

pub fn (server &LanguageServer) version() ?LanguageServerName {
	if server.server_version.len == 0 { return none }
	return server.server_version[0].clone()
}

struct GoplsVersion {
	version string @[json: 'Version'; required]
}

pub fn (server &LanguageServer) readable_version() ?LanguageServerName {
	if server.server_version.len == 0 { return none }
	gopls := 'gopls'
	if server.server_name.equals(&gopls) {
		if parsed := json2.decode[GoplsVersion](server.server_version[0].str()) {
			mut offset := 0
			for offset < parsed.version.len && parsed.version[offset] == `v` { offset++ }
			return language_server_name_from_proto(parsed.version[offset..])
		} else {
			drop_owned(err)
		}
	}
	return server.server_version[0].clone()
}

pub fn (server &'a LanguageServer) process_name['a]() &'a string {
	return server.process_label.as_ref()
}

pub fn (server &LanguageServer) capabilities() ServerCapabilities {
	mut guard := read_recover(&server.caps)
	defer { guard.drop() }
	return guard.get().clone()
}

pub interface CapabilityUpdate {
mut:
	apply(mut capabilities ServerCapabilities)
	release()
}

pub fn (server &LanguageServer) update_capabilities(update CapabilityUpdate) {
	mut update_fn := update
	mut guard := write_recover(&server.caps)
	mut capabilities := unsafe { guard.get() }
	update_fn.apply(mut capabilities)
	release_guard(guard)
	update_fn.release()
	drop_owned(update_fn)
}

pub fn (server &'a LanguageServer) configuration['a]() &'a string {
	return &server.config.get().settings
}

pub fn (server &LanguageServer) server_id() LanguageServerId { return server.identity }

pub fn (server &LanguageServer) process_id() ?u32 {
	mut guard := read_recover(&server.child)
	defer { guard.drop() }
	if guard.get().values.len == 0 { return none }
	return guard.get().values[0].id()
}

pub fn (server &'a LanguageServer) binary['a]() &'a LanguageServerBinary {
	return &server.binary_info
}

pub fn (server &LanguageServer) on_notification(method string, decoder Decoder, callback NativeNotificationCallback) Subscription {
	return server.on_custom_notification(method, decoder, callback)
}

pub fn (server &LanguageServer) on_request(method string, decoder Decoder, callback NativeRequestCallback) Subscription {
	return server.on_custom_request(method, decoder, callback)
}

pub fn (server &LanguageServer) on_io(callback NativeIoCallback) Subscription {
	id := server.next_id.next()
	mut guard := write_recover(&server.io_handlers)
	mut handlers := unsafe { guard.get() }
	handlers.entries << IoEntry{ id: id, callbacks: [callback] }
	release_guard(guard)
	return Subscription{ kind: .io, id: id, io_handlers: [server.io_handlers.downgrade()] }
}

pub fn (server &LanguageServer) remove_request_handler(method &string) {
	remove_handler(&server.notification_handlers, method)
}

pub fn (server &LanguageServer) remove_notification_handler(method &string) {
	remove_handler(&server.notification_handlers, method)
}

pub fn (server &LanguageServer) on_custom_notification(method string, decoder Decoder, callback NativeNotificationCallback) Subscription {
	insert_handler(&server.notification_handlers, method.clone(), RegisteredHandler{ decoder: decoder, notifications: [callback] })
	return Subscription{ method: method, notification_handlers: [server.notification_handlers.downgrade()] }
}

pub fn (server &LanguageServer) on_custom_request(method string, decoder Decoder, callback NativeRequestCallback) Subscription {
	insert_handler(&server.notification_handlers, method.clone(), RegisteredHandler{ decoder: decoder, requests: [callback], outbound: [server.outbound.clone()], pending: [server.pending_respond_tasks.clone()] })
	return Subscription{ method: method, notification_handlers: [server.notification_handlers.downgrade()] }
}

pub fn (server &LanguageServer) request(method string, params Payload, timeout_ns u64, decoder Decoder) LspRequest {
	return request_internal(&server.next_id, &server.response_handlers, &server.outbound, &server.executor, timeout_ns, method, params, decoder)
}

pub fn (server &LanguageServer) request_timer(timeout_ns u64) Timer {
	return request_timeout_future(&server.executor, timeout_ns)
}

pub fn (server &LanguageServer) notify(method string, params Payload) ! {
	return notify_internal(&server.outbound, method, params)
}

pub fn (server &LanguageServer) str() string {
	return 'LanguageServer { id: ${server.identity.value}, name: ${server.server_name.str()}, .. }'
}

pub fn (binary &LanguageServerBinary) debug(platform &Platform) string {
	mut environment := 'None'.to_owned()
	if binary.env.len > 0 {
		mut keys := binary.env[0].values.keys()
		keys.sort()
		mut entries := []string{}
		for key in keys {
			value := if platform.native().should_redact(&key) {
				'REDACTED'.to_owned()
			} else {
				binary.env[0].values[key].clone()
			}
			entries << '${json2.encode(key)}: ${json2.encode(value)}'
		}
		environment = 'Some({${entries.join(', ')}})'
	}
	return 'LanguageServerBinary { path: ${json2.encode(binary.path)}, arguments: ${json2.encode(binary.arguments)}, env: ${environment} }'
}

pub struct SharedServer implements IClone, Drop {
mut:
	server arc.Arc[LanguageServer]
}

pub fn (server &SharedServer) clone() SharedServer {
	return SharedServer{ server: server.server.clone() }
}

pub fn (server &'a SharedServer) borrow['a]() &'a LanguageServer { return server.server.get() }

@[markused]
pub fn (mut server SharedServer) drop() { server.server.drop() }

pub struct InitializeJob implements Drop {
mut:
	servers       []LanguageServer
	requests      []LspRequest
	configuration arc.Arc[Configuration]
	completed     bool
}

pub struct InitializePoll {
pub:
	ready bool
pub mut:
	servers []SharedServer
}

pub fn (server LanguageServer) initialize(params InitializeParams, configuration arc.Arc[Configuration], timeout_ns u64) InitializeJob {
	request := server.request('initialize', json_payload(params.encode()), timeout_ns, server.platform.native().decoder(.initialize))
	return InitializeJob{ servers: [server], requests: [request], configuration: configuration }
}

pub fn (mut work InitializeJob) poll() !InitializePoll {
	assert !work.completed
	mut response := work.requests[0].poll() or { return InitializePoll{} }
	work.completed = true
	mut server := work.servers.pop()
	context := 'initializing server ${server.server_name.str()}, id ${server.identity.str()}'
	if response.kind != .result {
		failure := connection_error('${context}: ${response.kind}')
		response.values = []Payload{}
		response.errors = []ConnectionError{}
		drop_owned(server)
		return failure
	}
	if response.errors.len > 0 {
		error := response.errors.pop()
		failure := ConnectionError{ message: '${context}: ${error.message}', rpc: error.rpc.clone() }
		drop_owned(error)
		response.values = []Payload{}
		response.errors = []ConnectionError{}
		drop_owned(server)
		return failure
	}
	assert response.values.len == 1
	payload := response.values.pop()
	mut initialized := server.platform.native().decode_initialize(&payload.json) or {
		error := take_connection_error(err)
		failure := ConnectionError{ message: '${context}: ${error.message}', rpc: error.rpc.clone() }
		drop_owned(error)
		drop_owned(payload)
		response.values = []Payload{}
		response.errors = []ConnectionError{}
		drop_owned(server)
		return failure
	}
	drop_owned(payload)
	response.values = []Payload{}
	response.errors = []ConnectionError{}
	if initialized.server_info.len > 0 {
		info := &initialized.server_info[0]
		if info.version.len > 0 {
			server.server_version = [language_server_name_from_proto(info.version[0].clone())]
		}
		server.process_label = language_server_name_from_proto(info.name.clone())
	}
	mut guard := write_recover(&server.caps)
	mut caps := unsafe { guard.get() }
	caps.json = initialized.capabilities.json.clone()
	caps.workspace_change_notifications = initialized.capabilities.workspace_change_notifications
	release_guard(guard)
	server.config = work.configuration.clone()
	drop_owned(initialized)
	server.notify('initialized', json_payload('{}')) or {
		failure := take_connection_error(err)
		drop_owned(server)
		return failure
	}
	return InitializePoll{ ready: true, servers: [SharedServer{ server: arc.new(server) }] }
}

@[markused]
pub fn (mut work InitializeJob) drop() {
	work.requests = []LspRequest{}
	work.servers = []LanguageServer{}
	work.configuration.drop()
}

@[markused]
pub fn (mut server LanguageServer) drop() {
	if shutdown := server.shutdown() { server.executor.detach(job(shutdown), false) }
	server.next_id.drop()
	server.outbound.drop()
	server.server_name.drop()
	server.server_version = []LanguageServerName{}
	server.process_label.drop()
	server.binary_info.path = ''
	server.binary_info.arguments = []string{}
	server.binary_info.env = []Environment{}
	server.caps.drop()
	server.config.drop()
	server.code_actions = [][]string{}
	server.notification_handlers.drop()
	server.response_handlers.drop()
	server.pending_respond_tasks.drop()
	server.io_handlers.drop()
	server.io_tasks.drop()
	server.child.drop()
	for server.folders.len > 0 { release_shared(server.folders.pop()) }
	server.folders = []SharedCell[WorkspaceFolders]{}
	server.root_uri = ''
	server.platform.drop()
	server.executor.drop()
}

@[markused]
pub fn (mut args ServerArguments) drop() {
	args.name.drop()
	args.binary.path = ''
	args.binary.arguments = []string{}
	args.binary.env = []Environment{}
	args.root_uri = ''
	args.code_action_kinds = [][]string{}
	args.stderr_capture.drop()
	for args.workspace_folders.len > 0 { release_shared(args.workspace_folders.pop()) }
	args.workspace_folders = []SharedCell[WorkspaceFolders]{}
	args.executor.drop()
	args.platform.drop()
}
