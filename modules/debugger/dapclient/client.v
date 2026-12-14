// SPDX-License-Identifier: GPL-3.0-or-later
// Modified V translation of crates/dap/src/client.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module dapclient

import sync.arc
import modules.debugger.dapadapterregistry as adapters

pub struct SessionId implements Copy {
pub:
	value u32
}

pub fn session_id_from_proto(client_id u64) SessionId { return SessionId{u32(client_id)} }

pub fn (id SessionId) to_proto() u64 { return u64(id.value) }

pub enum MessageKind {
	request
	response
	event
}

pub struct Message {
pub:
	kind      MessageKind
	seq       u64
	command   string
	arguments ?string
	body      ?string
}

pub struct Response {
pub:
	success bool
	body    ?string
	message ?string
}

pub type InvokeMessage = fn (context_id u64, message Message)

// The lease owns the native context containing the source FnMut captures.
// Connect consumes this value; its transport adapter retains it until teardown.
pub struct DapMessageHandler implements Drop {
	native arc.Arc[Lease]
	invoke InvokeMessage @[required]
}

pub fn dap_message_handler(context_id u64, release fn (u64), invoke InvokeMessage) DapMessageHandler {
	return DapMessageHandler{arc.new(Lease{context_id, release}), invoke}
}

pub fn (mut handler DapMessageHandler) handle(message Message) {
	handler.invoke(handler.native.get().id, message)
}

pub fn (mut handler DapMessageHandler) drop() {
	handler.native.drop()
}

pub enum LogKind {
	adapter
	rpc
}

pub enum IoKind {
	stdin
	stdout
	stderr
}

pub type InvokeLog = fn (context_id u64, kind IoKind, command &string, has_command bool, text &string)

pub struct LogHandler implements Drop {
	native arc.Arc[Lease]
	invoke InvokeLog @[required]
}

pub fn log_handler(context_id u64, release fn (u64), invoke InvokeLog) LogHandler {
	return LogHandler{arc.new(Lease{context_id, release}), invoke}
}

pub fn (mut handler LogHandler) handle(kind IoKind, command &string, has_command bool, text &string) {
	handler.invoke(handler.native.get().id, kind, command, has_command, text)
}

pub fn (mut handler LogHandler) drop() {
	handler.native.drop()
}

pub struct Lease implements Drop {
	id      u64
	release fn (u64) @[required]
}

pub fn (mut lease Lease) drop() { lease.release(lease.id) }

pub type AwaitResponse = fn (id u64) !Response

pub struct PendingResponse {
	native arc.Arc[Lease]
	wait   AwaitResponse @[required]
}

pub fn pending_response(id u64, release fn (u64), wait AwaitResponse) PendingResponse {
	return PendingResponse{arc.new(Lease{id, release}), wait}
}

pub fn (pending PendingResponse) receive() !Response {
	mut owner := pending
	defer { owner.native.drop() }
	return owner.wait(owner.native.get().id)
}

pub struct TcpState {
pub:
	arguments ?adapters.TcpArguments
}

pub enum DebugEvent {
	sending_request
	sent_payload
	received_response
	received_payload
	killing
}

pub struct DebugLog {
pub:
	event       DebugEvent
	session_id  SessionId
	command     string
	sequence_id u64
	payload     string
}

pub type Factory = fn (binary &adapters.DebugAdapterBinary) !Transport

pub struct TransportApi {
pub:
	connect          fn (id u64, handler DapMessageHandler) !   = unavailable_connect
	tcp_arguments    fn (id u64) !TcpState                      = unavailable_tcp
	insert_pending   fn (id u64, sequence u64) !PendingResponse = unavailable_pending
	send_message     fn (id u64, message Message) !             = unavailable_send
	kill_process     fn (id u64) !     = unavailable_action
	shutdown_pending fn (id u64) !     = unavailable_action
	has_logs         fn (id u64) !bool = unavailable_logs
	add_log_handler  fn (id u64, handler LogHandler, kind LogKind) ! = unavailable_log_handler
	debug            fn (entry &DebugLog) = ignore_debug
}

pub fn unavailable_connect(_ u64, handler DapMessageHandler) ! {
	mut owner := handler
	owner.drop()
	return error('TransportDelegate.connect adapter is not connected')
}

pub fn unavailable_tcp(_ u64) !TcpState {
	return error('TransportDelegate.tcp_arguments adapter is not connected')
}

pub fn unavailable_pending(_ u64, _ u64) !PendingResponse {
	return error('oneshot/pending_requests adapter is not connected')
}

pub fn unavailable_send(_ u64, _ Message) ! {
	return error('TransportDelegate.send_message adapter is not connected')
}

pub fn unavailable_action(_ u64) ! {
	return error('transport kill/shutdown adapter is not connected')
}

pub fn unavailable_logs(_ u64) !bool {
	return error('TransportDelegate.has_adapter_logs adapter is not connected')
}

pub fn unavailable_log_handler(_ u64, handler LogHandler, _ LogKind) ! {
	mut owner := handler
	owner.drop()
	return error('TransportDelegate.add_log_handler adapter is not connected')
}

pub fn ignore_debug(_ &DebugLog) {}

pub fn unavailable_factory(_ &adapters.DebugAdapterBinary) !Transport {
	return error('TransportDelegate.start adapter is not connected')
}

pub struct Transport {
	native arc.Arc[Lease]
	api    TransportApi
}

pub fn transport(id u64, release fn (u64), api TransportApi) Transport {
	return Transport{arc.new(Lease{id, release}), api}
}

/// Represents a connection to the debug adapter process, either via stdout/stdin or a socket.
pub struct Client {
	session_id     SessionId
	sequence_count arc.Atomic[u64]
	binary_owner   arc.Arc[adapters.DebugAdapterBinary]
	transport      Transport
}

pub fn start(id SessionId, binary adapters.DebugAdapterBinary, handler DapMessageHandler, factory Factory) !Client {
	mut owned_handler := handler
	delegate := factory(&binary) or {
		owned_handler.drop()
		return err
	}
	client := Client{ session_id: id, sequence_count: arc.new_atomic(u64(1)), binary_owner: arc.new(binary), transport: delegate }
	client.connect(owned_handler)!
	return client
}

pub fn (client &Client) should_reconnect_for_ssh() !bool {
	state := client.transport.api.tcp_arguments(client.transport.native.get().id)!
	if state.arguments == none { return false }
	command := client.command() or { return false }
	$if test_support ? {
		return command == 'ssh' || command == 'mock'
	}
	return command == 'ssh'
}

fn (client &Client) command() ?string { return client.binary_owner.get().command?.clone() }

pub fn (client &Client) connect(handler DapMessageHandler) ! {
	client.transport.api.connect(client.transport.native.get().id, handler)!
}

fn binary_connection(binary &adapters.DebugAdapterBinary) ?adapters.TcpArguments {
	return binary.connection?.clone()
}

fn stdio_proxy(connection &adapters.TcpArguments) ?adapters.StdioProxy {
	return connection.stdio_proxy?.clone()
}

pub fn (client &Client) child_binary(binary adapters.DebugAdapterBinary) !adapters.DebugAdapterBinary {
	base := client.binary_owner.get()
	if connection := binary_connection(base) {
		if proxy := stdio_proxy(&connection) {
			return adapters.DebugAdapterBinary{
				command:      proxy.command.clone()
				arguments:    proxy.arguments.clone()
				envs:         base.envs.clone()
				cwd:          if cwd := base.cwd {
					cwd.clone()
				} else {
					none
				}
				connection:   connection.clone()
				request_args: binary.request_args.clone()
			}
		}
	}
	state := client.transport.api.tcp_arguments(client.transport.native.get().id)!
	if connection := state.arguments {
		return adapters.DebugAdapterBinary{ connection: connection.clone(), request_args: binary.request_args.clone() }
	}
	return base.clone()
}

pub fn (client &Client) create_child_connection(session_id SessionId, binary adapters.DebugAdapterBinary, handler DapMessageHandler, factory Factory) !Client {
	mut owned_handler := handler
	child := client.child_binary(binary) or {
		owned_handler.drop()
		return err
	}
	return start(session_id, child, owned_handler, factory)
}

/// Send a request to an adapter and get a response back
/// Note: This function will block until a response is sent back from the adapter
pub fn (client &Client) request[A, R](command &string, arguments A, serialize fn (A) !string, decode fn (&string) !R) !R {
	serialized := serialize(arguments)!
	sequence := client.next_sequence_id()
	request := Message{ kind: .request, seq: sequence, command: command.clone(), arguments: serialized }
	mut pending := client.transport.api.insert_pending(client.transport.native.get().id, sequence)!
	log := DebugLog{ event: .sending_request, session_id: client.session_id, command: command.clone(), sequence_id: sequence }
	client.transport.api.debug(&log)
	payload_log := DebugLog{ event: .sent_payload, session_id: client.session_id, command: command.clone(), sequence_id: sequence, payload: '${request}' }
	client.transport.api.debug(&payload_log)
	client.send_message(request) or {
		// The receiver has not been consumed by receive() on this early return.
		pending.native.drop()
		return err
	}
	response := pending.receive()!
	response_log := DebugLog{ event: .received_response, session_id: client.session_id, command: command.clone(), sequence_id: sequence }
	client.transport.api.debug(&response_log)
	received_payload := DebugLog{ event: .received_payload, session_id: client.session_id, command: command.clone(), sequence_id: sequence, payload: '${response}' }
	client.transport.api.debug(&received_payload)
	if !response.success {
		message := response.message or { ''.to_owned() }
		return error('Request failed: ${message}')
	}
	if body := response.body { return decode(&body) }
	// Note: dap types configure themselves to return `None` when an empty object is received,
	// which then fails here...
	empty := '{}'
	if result := decode(&empty) { return result }
	null_json := 'null'
	return decode(&null_json)
}

pub fn (client &Client) send_message(message Message) ! {
	client.transport.api.send_message(client.transport.native.get().id, message)!
}

pub fn (client &Client) id() SessionId { return client.session_id }

// Return an independent owning snapshot: this avoids an unenforced returned
// reference loan when callers move the client on current ownership compilers.
pub fn (client &Client) binary() adapters.DebugAdapterBinary {
	return client.binary_owner.get().clone()
}

/// Get the next sequence id to be used in a request
pub fn (client &Client) next_sequence_id() u64 { return client.sequence_count.add(1) }

pub fn (client &Client) kill() ! {
	client.transport.api.debug(&DebugLog{ event: .killing, session_id: client.session_id })
	client.transport.api.kill_process(client.transport.native.get().id) or {
		// Rust's transport kill is infallible. Preserve its unconditional pending
		// shutdown even when the runtime adapter reports a process-kill failure.
		first_error := err
		client.transport.api.shutdown_pending(client.transport.native.get().id) or {}
		return first_error
	}
	client.transport.api.shutdown_pending(client.transport.native.get().id)!
}

pub fn (client &Client) has_adapter_logs() !bool {
	return client.transport.api.has_logs(client.transport.native.get().id)
}

pub fn (client &Client) add_log_handler(handler LogHandler, kind LogKind) ! {
	client.transport.api.add_log_handler(client.transport.native.get().id, handler, kind)!
}
