// vtest vflags: -ownership
module dapclient

import sync.arc
import os
import modules.debugger.dapadapterregistry as adapters
import modules.tasks.taskdebugformat

fn release(_ u64) {}

fn ignore_message(_ u64, _ Message) {}

fn message_handler() DapMessageHandler {
	return dap_message_handler(0, release, ignore_message)
}

fn connect(_ u64, handler DapMessageHandler) ! {
	mut owner := handler
	owner.handle(Message{ kind: .event, command: 'connected' })
	owner.drop()
}

fn tcp(_ u64) !TcpState {
	args := adapters.tcp_from_proto(taskdebugformat.ProtoTcpHost{ host: '127.0.0.1', port: u32(1234) })!
	return TcpState{args}
}

fn no_tcp(_ u64) !TcpState { return TcpState{} }

fn await_response(id u64) !Response {
	return match id {
		1 { Response{ success: true, body: '{"ok":true}'.to_owned() } }
		2 { Response{ success: true } }
		3 { Response{ success: false, message: 'denied'.to_owned() } }
		4 { return error('callback channel canceled') }
		else { Response{ success: false } }
	}
}

fn pending(id u64, sequence u64) !PendingResponse {
	assert sequence > 0
	if id == 5 { return error('pending registry is shut down') }
	return pending_response(id, release, await_response)
}

fn send(_ u64, message Message) ! {
	assert message.kind == .request && message.seq > 0 && message.arguments != none
}

fn action(_ u64) ! {}

fn logs(_ u64) !bool { return true }

fn add_log(_ u64, handler LogHandler, kind LogKind) ! {
	assert kind == .rpc
	command := 'launch'
	text := 'sent'
	mut owner := handler
	owner.handle(.stdin, &command, true, &text)
	owner.drop()
}

fn log_event(_ u64, io IoKind, command &string, has_command bool, text &string) {
	assert io == .stdin && *command == 'launch' && has_command && *text == 'sent'
}

fn factory(binary &adapters.DebugAdapterBinary) !Transport {
	command := binary.command or { '' }
	id := match command {
		'missing' { u64(2) }
		'denied' { 3 }
		'cancel' { 4 }
		'closed' { 5 }
		else { 1 }
	}
	api := TransportApi{ connect: connect, tcp_arguments: tcp, insert_pending: pending, send_message: send, kill_process: action, shutdown_pending: action, has_logs: logs, add_log_handler: add_log }
	return transport(id, release, api)
}

fn stdio_factory(_ &adapters.DebugAdapterBinary) !Transport {
	return transport(1, release, TransportApi{ connect: connect, tcp_arguments: no_tcp })
}

fn serialize(value string) !string { return value }

fn deserialize(value &string) !string { return value.clone() }

fn decode_null(value &string) !string {
	if *value == '{}' { return error('empty object unsupported') }
	return value.clone()
}

fn test_ids_sequence_and_borrowed_binary() {
	assert session_id_from_proto(u64(0x1ffffffff)).value == u32(0xffffffff)
	assert SessionId{42}.to_proto() == 42
	client := start(SessionId{9}, adapters.DebugAdapterBinary{ command: 'ssh' }, message_handler(), factory)!
	assert client.id().value == 9 && client.binary().command? == 'ssh'
	assert client.next_sequence_id() == 1 && client.next_sequence_id() == 2
	assert client.should_reconnect_for_ssh()!
	mock := start(SessionId{10}, adapters.DebugAdapterBinary{ command: 'mock' }, message_handler(), factory)!
	$if test_support ? {
		assert mock.should_reconnect_for_ssh()!
	} $else {
		assert !mock.should_reconnect_for_ssh()!
	}
	stdio := start(SessionId{11}, adapters.DebugAdapterBinary{ command: 'ssh' }, message_handler(), stdio_factory)!
	assert !stdio.should_reconnect_for_ssh()!
}

fn test_proxy_child_inherits_base_and_only_overrides_request_args() {
	base := adapters.tcp_from_proto(taskdebugformat.ProtoTcpHost{ host: '127.0.0.1', port: u32(99) })!
	connection := adapters.TcpArguments{ host: base.host, port: 99, stdio_proxy: adapters.StdioProxy{ command: 'proxy'.to_owned(), arguments: ['--child'] } }
	parent := start(SessionId{1}, adapters.DebugAdapterBinary{
		command:      'ssh'
		arguments:    ['parent']
		envs:         {
			'ENV': 'keep'
		}
		cwd:          '/work'
		connection:   connection
		request_args: adapters.StartDebuggingRequestArguments{ configuration_json: 'parent' }
	}, message_handler(), factory)!
	child := parent.child_binary(adapters.DebugAdapterBinary{ command: 'ignored', request_args: adapters.StartDebuggingRequestArguments{ configuration_json: 'child' } })!
	assert child.command? == 'proxy' && child.arguments == ['--child'] && child.envs['ENV'] == 'keep' && child.cwd? == '/work'
	assert child.request_args.configuration_json == 'child' && child.connection?.port == 99
	assert parent.binary().command? == 'ssh'
}

fn test_tcp_and_stdio_child_configuration() {
	parent := start(SessionId{1}, adapters.DebugAdapterBinary{
		command:   'ssh'
		arguments: ['x']
		envs:      {
			'X': 'Y'
		}
		cwd:       '/work'
	}, message_handler(), factory)!
	child := parent.child_binary(adapters.DebugAdapterBinary{ request_args: adapters.StartDebuggingRequestArguments{ configuration_json: 'child' } })!
	assert child.command == none && child.arguments.len == 0 && child.envs.len == 0 && child.cwd == none
	assert child.connection?.port == 1234 && child.request_args.configuration_json == 'child'
	stdio := start(SessionId{2}, adapters.DebugAdapterBinary{ command: 'adapter', request_args: adapters.StartDebuggingRequestArguments{ configuration_json: 'parent' } }, message_handler(), stdio_factory)!
	other := stdio.child_binary(adapters.DebugAdapterBinary{ request_args: adapters.StartDebuggingRequestArguments{ configuration_json: 'child' } })!
	assert other.command? == 'adapter' && other.request_args.configuration_json == 'parent'
	created := parent.create_child_connection(SessionId{3}, adapters.DebugAdapterBinary{}, message_handler(), factory)!
	assert created.id().value == 3 && created.next_sequence_id() == 1
}

fn test_request_body_and_absent_body_fallback_order() {
	client := start(SessionId{1}, adapters.DebugAdapterBinary{}, message_handler(), factory)!
	command := 'launch'
	assert client.request[string, string](&command, '{}'.to_owned(), serialize, deserialize)! == '{"ok":true}'
	missing := start(SessionId{1}, adapters.DebugAdapterBinary{ command: 'missing' }, message_handler(), factory)!
	assert missing.request[string, string](&command, '{}'.to_owned(), serialize, deserialize)! == '{}'
	assert missing.request[string, string](&command, '{}'.to_owned(), serialize, decode_null)! == 'null'
}

fn test_request_rejection_and_channel_errors() {
	command := 'launch'
	for transport_name, expected in {
		'denied': 'Request failed: denied'
		'cancel': 'callback channel canceled'
		'closed': 'pending registry is shut down'
	} {
		client := start(SessionId{1}, adapters.DebugAdapterBinary{ command: transport_name.clone() }, message_handler(), factory)!
		if _ := client.request[string, string](&command, '{}'.to_owned(), serialize, deserialize) {
			assert false
		} else {
			assert err.msg() == expected
		}
	}
}

fn test_kill_and_log_forwarding() {
	client := start(SessionId{1}, adapters.DebugAdapterBinary{}, message_handler(), factory)!
	assert client.has_adapter_logs()!
	client.add_log_handler(log_handler(0, release, log_event), .rpc)!
	client.kill()!
}

fn released_transport() !arc.Weak[Lease] {
	client := start(SessionId{1}, adapters.DebugAdapterBinary{}, message_handler(), factory)!
	return client.transport.native.downgrade()
}

fn test_client_releases_transport_and_pending_response() {
	weak := released_transport()!
	assert weak.upgrade() == none
	pending := pending_response(1, release, await_response)
	pending_weak := pending.native.downgrade()
	response := pending.receive()!
	assert response.success
	assert pending_weak.upgrade() == none
}

fn fail_serialization(_ string) !string { return error('invalid arguments') }

fn fail_decode(_ &string) !string { return error('response type mismatch') }

fn test_codec_errors_and_sequence_allocation_order() {
	client := start(SessionId{1}, adapters.DebugAdapterBinary{}, message_handler(), factory)!
	command := 'launch'
	if _ := client.request[string, string](&command, 'bad'.to_owned(), fail_serialization, deserialize) {
		assert false
	} else {
		assert err.msg() == 'invalid arguments'
	}
	assert client.next_sequence_id() == 1
	if _ := client.request[string, string](&command, '{}'.to_owned(), serialize, fail_decode) {
		assert false
	} else {
		assert err.msg() == 'response type mismatch'
	}
}

fn test_failed_wait_releases_receiver() {
	pending := pending_response(4, release, await_response)
	weak := pending.native.downgrade()
	if _ := pending.receive() {
		assert false
	} else {
		assert err.msg() == 'callback channel canceled'
	}
	assert weak.upgrade() == none
}

fn lifecycle_path(id u64) string {
	return os.join_path(os.temp_dir(), 'dapclient_lifecycle_${os.getpid()}_${id}.txt')
}

fn lifecycle_event(id u64, event string) {
	path := lifecycle_path(id)
	previous := os.read_file(path) or { ''.to_owned() }
	os.write_file(path, previous + event + '\n') or { panic(err) }
}

fn lifecycle_events(id u64) string {
	return os.read_file(lifecycle_path(id)) or { ''.to_owned() }
}

fn clear_lifecycle(id u64) {
	os.rm(lifecycle_path(id)) or {}
}

fn lifecycle_release_transport(id u64) {
	lifecycle_event(id, 'transport_release'.to_owned())
}

fn lifecycle_release_receiver(id u64) {
	lifecycle_event(id, 'receiver_release'.to_owned())
}

fn lifecycle_connect(id u64, handler DapMessageHandler) ! {
	mut owner := handler
	lifecycle_event(id, 'connect'.to_owned())
	owner.drop()
	if id == 101 || id == 110 { return error('connect failed') }
}

fn lifecycle_wait(id u64) !Response {
	lifecycle_event(id, 'wait'.to_owned())
	return Response{ success: true }
}

fn lifecycle_pending(id u64, _ u64) !PendingResponse {
	lifecycle_event(id, 'pending'.to_owned())
	return pending_response(id, lifecycle_release_receiver, lifecycle_wait)
}

fn lifecycle_send(id u64, _ Message) ! {
	lifecycle_event(id, 'send'.to_owned())
	if id == 102 { return error('send failed') }
}

fn lifecycle_kill(id u64) ! {
	lifecycle_event(id, 'kill'.to_owned())
	if id == 104 || id == 106 { return error_with_code('kill failed', 71) }
}

fn lifecycle_shutdown(id u64) ! {
	lifecycle_event(id, 'shutdown'.to_owned())
	if id == 105 || id == 106 { return error_with_code('shutdown failed', 72) }
}

fn lifecycle_add_log(id u64, handler LogHandler, _ LogKind) ! {
	mut owner := handler
	lifecycle_event(id, 'add_log'.to_owned())
	owner.drop()
	if id == 111 { return error('log registration failed') }
}

fn lifecycle_factory(binary &adapters.DebugAdapterBinary) !Transport {
	command := binary.command or { return error('lifecycle scenario is missing') }
	return transport(command.u64(), lifecycle_release_transport, TransportApi{
		connect:          lifecycle_connect
		insert_pending:   lifecycle_pending
		send_message:     lifecycle_send
		kill_process:     lifecycle_kill
		shutdown_pending: lifecycle_shutdown
		add_log_handler:  lifecycle_add_log
	})
}

fn test_connect_failure_releases_started_transport_once() {
	clear_lifecycle(101)
	defer { clear_lifecycle(101) }
	if _ := start(SessionId{1}, adapters.DebugAdapterBinary{ command: '101' }, message_handler(), lifecycle_factory) {
		assert false
	} else {
		assert err.msg() == 'connect failed'
	}
	assert lifecycle_events(101) == 'connect\ntransport_release\n'
}

fn lifecycle_send_failure_scope() ! {
	client := start(SessionId{1}, adapters.DebugAdapterBinary{ command: '102' }, message_handler(), lifecycle_factory)!
	command := 'launch'
	if _ := client.request[string, string](&command, '{}'.to_owned(), serialize, deserialize) {
		assert false
	} else {
		assert err.msg() == 'send failed'
	}
	assert lifecycle_events(102) == 'connect\npending\nsend\nreceiver_release\n'
}

fn test_send_failure_releases_unawaited_receiver_once() {
	clear_lifecycle(102)
	defer { clear_lifecycle(102) }
	lifecycle_send_failure_scope()!
	assert lifecycle_events(102) == 'connect\npending\nsend\nreceiver_release\ntransport_release\n'
}

fn lifecycle_abandon_receiver() {
	pending := pending_response(103, lifecycle_release_receiver, lifecycle_wait)
	assert pending.native.get().id == 103
}

fn test_abandoned_receiver_releases_lease_without_waiting() {
	clear_lifecycle(103)
	defer { clear_lifecycle(103) }
	lifecycle_abandon_receiver()
	assert lifecycle_events(103) == 'receiver_release\n'
}

fn lifecycle_kill_scope(id u64) ! {
	client := start(SessionId{1}, adapters.DebugAdapterBinary{ command: id.str() }, message_handler(), lifecycle_factory)!
	expected_code := if id == 104 || id == 106 {
		71
	} else if id == 105 {
		72
	} else {
		0
	}
	mut succeeded := true
	client.kill() or {
		succeeded = false
		assert err.code() == expected_code
		assert err.msg() == if expected_code == 71 { 'kill failed' } else { 'shutdown failed' }
	}
	assert succeeded == (expected_code == 0)
	assert lifecycle_events(id) == 'connect\nkill\nshutdown\n'
}

fn test_kill_always_shuts_down_pending_and_preserves_first_error() {
	for id in [u64(104), 105, 106, 107] {
		clear_lifecycle(id)
		lifecycle_kill_scope(id)!
		assert lifecycle_events(id) == 'connect\nkill\nshutdown\ntransport_release\n'
		clear_lifecycle(id)
	}
}

fn release_message_capture(id u64) {
	lifecycle_event(id, 'message_release'.to_owned())
}

fn release_log_capture(id u64) {
	lifecycle_event(id, 'log_release'.to_owned())
}

fn captured_message(id u64, message Message) {
	assert message.command == 'event'
	lifecycle_event(id, 'message'.to_owned())
}

fn captured_log(id u64, kind IoKind, command &string, has_command bool, text &string) {
	assert kind == .stdout && has_command && *command == 'event' && *text == 'payload'
	lifecycle_event(id, 'log'.to_owned())
}

fn test_start_factory_error_releases_untransferred_message_capture() {
	clear_lifecycle(109)
	defer { clear_lifecycle(109) }
	handler := dap_message_handler(109, release_message_capture, captured_message)
	if _ := start(SessionId{1}, adapters.DebugAdapterBinary{}, handler, unavailable_factory) {
		assert false
	} else {
		assert err.msg() == 'TransportDelegate.start adapter is not connected'
	}
	assert lifecycle_events(109) == 'message_release\n'
}

fn test_connect_error_releases_capture_and_transport() {
	clear_lifecycle(110)
	defer { clear_lifecycle(110) }
	handler := dap_message_handler(110, release_message_capture, captured_message)
	if _ := start(SessionId{1}, adapters.DebugAdapterBinary{ command: '110' }, handler, lifecycle_factory) {
		assert false
	} else {
		assert err.msg() == 'connect failed'
	}
	assert lifecycle_events(110) == 'connect\nmessage_release\ntransport_release\n'
}

fn lifecycle_log_error_scope() ! {
	client := start(SessionId{1}, adapters.DebugAdapterBinary{ command: '111' }, message_handler(), lifecycle_factory)!
	handler := log_handler(111, release_log_capture, captured_log)
	client.add_log_handler(handler, .rpc) or {
		assert err.msg() == 'log registration failed'
		assert lifecycle_events(111) == 'connect\nadd_log\nlog_release\n'
		return
	}
	assert false
}

fn test_log_registration_error_releases_capture() {
	clear_lifecycle(111)
	defer { clear_lifecycle(111) }
	lifecycle_log_error_scope()!
	assert lifecycle_events(111) == 'connect\nadd_log\nlog_release\ntransport_release\n'
}

fn lifecycle_abandon_captures() {
	message := dap_message_handler(112, release_message_capture, captured_message)
	log := log_handler(112, release_log_capture, captured_log)
	assert message.native.get().id == 112 && log.native.get().id == 112
}

fn test_abandoned_handlers_release_owned_captures_once() {
	clear_lifecycle(112)
	defer { clear_lifecycle(112) }
	lifecycle_abandon_captures()
	events := lifecycle_events(112)
	assert events.count('message_release\n') == 1 && events.count('log_release\n') == 1
	assert events.len == 'message_release\nlog_release\n'.len
}

// A native transport must retain these transferred owners for as long as its
// callbacks can run. The fake owner exercises that same consuming boundary.
struct RetainedCallbacks {
mut:
	message DapMessageHandler
	log     LogHandler
}

fn retain_callbacks(message DapMessageHandler, log LogHandler) RetainedCallbacks {
	return RetainedCallbacks{message, log}
}

fn lifecycle_retained_callbacks_scope() {
	message := dap_message_handler(113, release_message_capture, captured_message)
	log := log_handler(113, release_log_capture, captured_log)
	mut retained := retain_callbacks(message, log)
	assert lifecycle_events(113) == ''
	retained.message.handle(Message{ kind: .event, command: 'event' })
	command := 'event'
	text := 'payload'
	retained.log.handle(.stdout, &command, true, &text)
	retained.message.handle(Message{ kind: .event, command: 'event' })
	assert lifecycle_events(113) == 'message\nlog\nmessage\n'
}

fn test_transferred_handlers_retain_captures_until_owner_teardown() {
	clear_lifecycle(113)
	defer { clear_lifecycle(113) }
	lifecycle_retained_callbacks_scope()
	events := lifecycle_events(113)
	assert events.starts_with('message\nlog\nmessage\n')
	assert events.count('message_release\n') == 1 && events.count('log_release\n') == 1
	assert events.len == 'message\nlog\nmessage\nmessage_release\nlog_release\n'.len
}

fn lifecycle_child_error_scope() ! {
	client := start(SessionId{1}, adapters.DebugAdapterBinary{ command: '114' }, message_handler(), lifecycle_factory)!
	handler := dap_message_handler(114, release_message_capture, captured_message)
	if _ := client.create_child_connection(SessionId{2}, adapters.DebugAdapterBinary{}, handler, lifecycle_factory) {
		assert false
	} else {
		assert err.msg() == 'TransportDelegate.tcp_arguments adapter is not connected'
	}
	assert lifecycle_events(114) == 'connect\nmessage_release\n'
}

fn test_child_configuration_error_releases_untransferred_capture() {
	clear_lifecycle(114)
	defer { clear_lifecycle(114) }
	lifecycle_child_error_scope()!
	assert lifecycle_events(114) == 'connect\nmessage_release\ntransport_release\n'
}

fn test_unavailable_handlers_release_transferred_captures() {
	clear_lifecycle(115)
	defer { clear_lifecycle(115) }
	unavailable_connect(0, dap_message_handler(115, release_message_capture, captured_message)) or {
		assert err.msg() == 'TransportDelegate.connect adapter is not connected'
	}
	unavailable_log_handler(0, log_handler(115, release_log_capture, captured_log), .rpc) or {
		assert err.msg() == 'TransportDelegate.add_log_handler adapter is not connected'
	}
	assert lifecycle_events(115) == 'message_release\nlog_release\n'
}
