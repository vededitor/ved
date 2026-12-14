// SPDX-License-Identifier: GPL-3.0-or-later
module remoteclient

#include "remoteclient_fixture.h"

fn C.zrt_reset()
fn C.zrt_alloc() voidptr
fn C.zrt_release(u64, voidptr)
fn C.zrt_released(int) int
fn C.zrt_next() int
fn C.zrt_connections() int
fn C.zrt_op_release()
fn C.zrt_ops() int
fn C.zrt_now() u64
fn C.zrt_time(u64)
fn C.zrt_set_mode(int)
fn C.zrt_get_mode() int
fn C.zrt_kill(int)
fn C.zrt_is_killed(int) int
fn C.zrt_notify()
fn C.zrt_event(int)
fn C.zrt_event_count(int) int
fn C.zrt_report()
fn C.zrt_reports() int

fn fixture_release(value &NativeResource) { C.zrt_release(value.id, value.pointer) }

fn tracked(id int) NativeHandle {
	return native_handle(NativeResource{ id: u64(id), name: 'tracked resource', pointer: C.zrt_alloc(), release: fixture_release })
}

fn quiet(_ &NativeResource, _ &string) {}

fn fixture_time(_ &NativeResource) u64 { return C.zrt_now() }

fn fixture_notify(_ &NativeResource) { C.zrt_notify() }

fn fixture_emit(_ &NativeResource, event &RemoteEvent) { C.zrt_event(int(event.kind)) }

fn fixture_telemetry(_ &NativeResource, event &Telemetry) {
	assert event.name == 'Remote Connection Established'
	assert event.remote
	C.zrt_report()
}

fn fixture_killed(value &NativeResource) bool { return C.zrt_is_killed(int(value.id)) != 0 }

fn fixture_backend(handle NativeHandle) Backend {
	return Backend{ resource: handle, begin: fixture_begin, call: fixture_call }
}

fn fixture_host() Host {
	return Host{ backend: fixture_backend(tracked(1)), debug_assertions: true, now_ms: fixture_time, log: quiet, notify: fixture_notify, emit: fixture_emit, telemetry: fixture_telemetry }
}

fn fixture_connection(options RemoteConnectionOptions) Connection {
	return connection(ConnectionData{ backend: fixture_backend(tracked(C.zrt_next())), options: options, platform: RemotePlatform{ os: .linux, arch: .aarch64 }, os_version: 'test 1', shell: '/bin/bash', default_system_shell: '/bin/sh', has_been_killed: fixture_killed })
}

struct FixtureOperation implements Owned, Drop {
mut:
	request      NativeRequest
	transport_id int
	sent_started bool
	serial       u32 = 100
}

@[markused]
fn (mut value FixtureOperation) drop() { value.request.drop() }

fn fixture_operation_release(value &NativeResource) {
	mut context := unsafe { &FixtureOperation(value.pointer) }
	context.drop()
	unsafe { free(context) }
	C.zrt_op_release()
}

fn fixture_begin(resource &NativeResource, request NativeRequest) !NativeOperation {
	context := &FixtureOperation{ request: request, transport_id: int(resource.id) }
	return native_operation(native_handle(NativeResource{ name: 'fixture operation', pointer: context, release: fixture_operation_release }), fixture_poll)
}

fn fixture_poll(resource &NativeResource) !NativePoll {
	mut context := unsafe { &FixtureOperation(resource.pointer) }
	request := &context.request
	match request.kind {
		.connect_ssh, .connect_wsl, .connect_docker {
			if C.zrt_get_mode() == 3 {
				return NativePoll{ status: .ready, reply: NativeReply{ failure: 'connect failed' } }
			}
			return NativePoll{ status: .ready, reply: NativeReply{ connections: [fixture_connection(request.options.clone())] } }
		}
		.kill {
			if C.zrt_get_mode() == 2 {
				return NativePoll{ status: .ready, reply: NativeReply{ failure: 'kill failed' } }
			}
			C.zrt_kill(context.transport_id)
			return NativePoll{ status: .ready }
		}
		.start_proxy {
			if C.zrt_get_mode() == 4 {
				return NativePoll{ status: .ready, reply: NativeReply{ code: 17, server_not_running: true } }
			}
			if C.zrt_get_mode() == 5 { return NativePoll{ status: .pending } }
			if !context.sent_started {
				request.senders[0].send(Envelope{ id: context.serial, kind: .remote_started })!
				context.serial++
				context.sent_started = true
			}
			for {
				mut received := request.receivers[0].poll()
				defer { received.drop() }
				if received.status != .ready { break }
				mut message := received.items[0].message.clone()
				defer { message.drop() }
				if message.kind in [.remote_started, .flush_buffered_messages, .ping] {
					if message.kind == .ping && C.zrt_get_mode() == 1 { continue }
					request.senders[0].send(Envelope{ id: context.serial, responding_to: message.id, ack_id: if message.kind == .remote_started {
						?u32(4000000000)
					} else {
						message.id
					}, kind: .ack })!
					context.serial++
				}
			}
			return NativePoll{ status: .pending }
		}
		.handle_message {
			return NativePoll{ status: .ready, reply: NativeReply{ failure: if C.zrt_get_mode() == 6 {
				'first\nsecond'
			} else {
				''
			} } }
		}
		else { return NativePoll{ status: .ready } }
	}
}

fn fixture_call(_ &NativeResource, request NativeRequest) !NativeReply {
	mut value := request
	defer { value.drop() }
	return match value.kind {
		.set_status { NativeReply{ resources: [tracked(30)] } }
		.lookup_message_handler {
			NativeReply{ code: if value.message.kind == .absent { 0 } else { 1 }, found: value.message.type_name == 'Handled', texts: [value.message.type_name.clone()] }
		}
		.identity { NativeReply{ texts: [value.options.host_key()] } }
		.build_command {
			NativeReply{ commands: [CommandTemplate{ program: value.program or { '' }, args: value.args.clone(), env: value.env.clone() }] }
		}
		.build_stdio_command {
			NativeReply{ commands: [CommandTemplate{ program: 'stdio' }], bytes: value.command.encoded.clone() }
		}
		.tcp_proxy_commands {
			NativeReply{ commands: [
				CommandTemplate{ program: value.address.host.clone() },
				CommandTemplate{ program: 'attach' },
			] }
		}
		.build_forward_ports_command {
			NativeReply{ commands: [CommandTemplate{ program: value.forwards[0].host.clone() }] }
		}
		else { return error('unsupported fixture call ${value.kind}') }
	}
}

fn pair() (ChannelClient, Sender, Receiver) {
	outgoing, receiver := channel(0)
	sender, incoming := channel(0)
	return channel_client(incoming, outgoing, Host{ log: quiet }, 'test', false), sender, receiver
}

fn take_message(receiver &Receiver) Envelope {
	mut result := receiver.poll()
	defer { result.drop() }
	assert result.status == .ready
	return result.items[0].message.clone()
}

fn test_options_platform_and_identifiers() {
	assert RemoteOs.macos.display_name() == 'macOS'
	assert RemoteOs.windows.is_windows()
	assert RemoteArch.aarch64.as_str() == 'aarch64'
	a := setup_identifier()
	b := setup_identifier()
	assert b.id == a.id + 1
	assert ConnectionIdentifier{ kind: .workspace, id: 12 }.to_string(.stable) == 'workspace-12'
	assert ConnectionIdentifier{ kind: .workspace, id: -2 }.to_string(.nightly) == 'nightly-workspace--2'
	mut ssh := RemoteConnectionOptions{ kind: .ssh, host_name: 'host', username: 'user', port: u16(2222), nickname: '' }
	assert ssh.host_key() == 'ssh:user@host:2222'
	assert ssh.display_name() == ''
	ssh.nickname = none
	assert ssh.display_name() == 'host'
	assert RemoteConnectionOptions{ kind: .wsl, distro: 'Ubuntu', user: 'root' }.host_key() == 'wsl:root@Ubuntu'
	assert RemoteConnectionOptions{ kind: .docker, name: 'dev', container_id: '123', remote_user: 'u', use_podman: true }.display_name() == '[podman] dev'
	assert RemoteConnectionOptions{ kind: .docker, use_podman: true }.connection_type() == 'podman'
	assert RemoteConnectionOptions{ kind: .ssh }.pool_key() != RemoteConnectionOptions{ kind: .ssh, username: '' }.pool_key()
}

fn test_real_channels_signal_barrier_and_exact_release() {
	C.zrt_reset()
	mut sender, mut receiver := channel(1)
	sender.send(Envelope{ resources: [tracked(10)] })!
	sender.send(Envelope{ resources: [tracked(11)] }) or { assert err.msg() == 'channel full' }
	assert C.zrt_released(11) == 1
	mut delivery := receiver.poll()
	assert delivery.status == .ready
	assert C.zrt_released(10) == 0
	delivery.drop()
	assert C.zrt_released(10) == 1
	sender.drop()
	mut end := receiver.poll()
	assert end.status == .closed
	end.drop()
	receiver.drop()
	mut pending_signal := signal[NativeHandle]()
	mut wait := pending_signal.wait()
	pending_signal.set(tracked(12))
	pending_signal.set(tracked(13))
	assert C.zrt_released(13) == 1
	pending_signal.drop()
	result := wait.poll()
	assert result.status == .ready
	assert result.values[0].resource().id == 12
	drop_owned(result)
	wait.drop()
	assert C.zrt_released(12) == 1
	mut closed := signal[bool]()
	mut observer := closed.wait()
	closed.drop()
	assert observer.poll().status == .closed
	observer.drop()
}

fn test_rpc_handshake_ack_replay_and_malformed_response_barrier() {
	mut client, mut server, mut outgoing := pair()
	mut hello := take_message(&outgoing)
	assert hello.id == 0 && hello.kind == .remote_started
	hello.drop()
	mut request := client.request(envelope(.message, 'Question'), .ack)
	mut sent := take_message(&outgoing)
	id := sent.id
	assert sent.ack_id == ?u32(0)
	sent.drop()
	server.send(Envelope{ id: 10, responding_to: u32(0), ack_id: u32(999), kind: .ack })!
	client.read_messages()!
	assert client.buffered_messages().len == 1
	server.send(Envelope{ id: 11, responding_to: id, kind: .absent })!
	client.read_messages()!
	assert client.pending_requests() == 1
	server.send(Envelope{ id: 12, responding_to: id, kind: .ack })!
	server.send(Envelope{ id: 13, kind: .flush_buffered_messages })!
	client.read_messages()!
	mut empty := outgoing.poll()
	assert empty.status == .pending
	empty.drop()
	mut response := request.poll(0)
	assert response.status == .ready && response.failure == ''
	response.drop()
	client.read_messages()!
	mut replay := take_message(&outgoing)
	assert replay.id == id
	replay.drop()
	mut ack := take_message(&outgoing)
	assert ack.responding_to == ?u32(13)
	assert ack.ack_id == none
	ack.drop()
	server.send(Envelope{ id: 14, responding_to: u32(999), ack_id: id, kind: .ack })!
	client.read_messages()!
	assert client.buffered_messages().len == 0
	request.drop()
	client.drop()
	server.drop()
	outgoing.drop()
}

fn test_rpc_stream_cancellation_terminal_error_and_request_timeout() {
	mut client, mut server, mut outgoing := pair()
	mut hello := take_message(&outgoing)
	hello.drop()
	mut stream := client.request_stream(envelope(.message, 'Stream'))
	mut sent := take_message(&outgoing)
	id := sent.id
	sent.drop()
	server.send(Envelope{ id: 1, responding_to: id, kind: .message, body: [u8(7)] })!
	server.send(Envelope{ id: 2, responding_to: id, kind: .end_stream })!
	client.read_messages()!
	assert client.pending_streams() == 1
	mut item := stream.poll()
	assert item.messages[0].body == [u8(7)]
	item.drop()
	client.read_messages()!
	assert client.pending_streams() == 0
	mut end := stream.poll()
	assert end.status == .closed
	end.drop()
	stream.drop()
	mut cancelled := client.request_stream(envelope(.message, 'Cancelled'))
	assert client.pending_streams() == 1
	cancelled.drop()
	assert client.pending_streams() == 0
	mut ping := client.ping(5, 0)
	mut pending := ping.poll(100)
	assert pending.status == .pending
	pending.drop()
	mut timeout := ping.poll(105)
	assert timeout.failure == 'Timed out pinging remote client'
	timeout.drop()
	ping.drop()
	client.drop()
	server.drop()
	outgoing.drop()
}

fn test_pool_shared_attempt_weak_cache_killed_replacement_and_exact_cleanup() {
	C.zrt_reset()
	mut host := fixture_host()
	mut app := application(host.clone())
	mut delegate := delegate(host.backend.clone())
	mut first := connect(&app, RemoteConnectionOptions{ kind: .ssh, host_name: 'server' }, .linux, delegate.clone())
	mut joined := connect(&app, RemoteConnectionOptions{ kind: .ssh, host_name: 'server' }, .windows, delegate.clone())
	assert C.zrt_released(30) == 1
	mut result := first.poll()
	assert result.status == .ready && result.failure == ''
	mut same := joined.poll()
	assert same.connections[0].data().backend.resource.resource().id == result.connections[0].data().backend.resource.resource().id
	assert C.zrt_connections() == 1
	options := RemoteConnectionOptions{ kind: .ssh, host_name: 'server' }
	assert has_active_connection(&app, &options)
	mut reused := connect(&app, options.clone(), none, delegate.clone())
	mut reused_result := reused.poll()
	assert C.zrt_connections() == 1
	mut kill := result.connections[0].kill()!
	mut killed := kill.poll()
	killed.drop()
	kill.drop()
	assert !has_active_connection(&app, &options)
	mut replacement := connect(&app, options.clone(), none, delegate.clone())
	mut replaced := replacement.poll()
	assert replaced.failure == '' && C.zrt_connections() == 2
	result.drop()
	same.drop()
	reused_result.drop()
	replaced.drop()
	first.drop()
	joined.drop()
	reused.drop()
	replacement.drop()
	assert C.zrt_released(100) == 1 && C.zrt_released(101) == 1
	assert !has_active_connection(&app, &options)
	delegate.drop()
	app.drop()
	host.drop()
	assert C.zrt_released(1) == 1
}

fn await_client(mut pending ClientFuture) RemoteClient {
	for _ in 0 .. 12 {
		mut result := pending.poll()
		defer { result.drop() }
		if result.status == .ready {
			assert result.failure == ''
			assert result.clients.len == 1
			return result.clients[0].clone()
		}
	}
	panic('fixture client did not become ready')
}

fn connected_fixture(app &Application) RemoteClient {
	mut cancellation := signal[bool]()
	mut pending := new_remote_client(ConnectionIdentifier{ kind: .workspace, id: 1 }, fixture_connection(RemoteConnectionOptions{ kind: .ssh, host_name: 'remote' }), cancellation.wait(), delegate(app.host.backend.clone()), app)
	return await_client(mut pending)
}

fn test_initial_connect_cancellation_timeout_telemetry_and_shutdown() {
	C.zrt_reset()
	mut app := application(fixture_host())
	mut client := connected_fixture(&app)
	assert client.connection_state() == .connected && C.zrt_reports() == 1
	assert client.shell() or { '' } == '/bin/bash'
	assert client.remote_platform().arch == .aarch64
	mut shutdown := client.shutdown_processes(true) or { panic('missing shutdown') }
	assert client.is_disconnected()
	assert shutdown.poll() == .pending
	C.zrt_time(49)
	assert shutdown.poll() == .pending
	C.zrt_time(50)
	assert shutdown.poll() == .ready
	shutdown.drop()
	assert C.zrt_released(100) == 1
	client.drop()
	mut cancel := signal[bool]()
	mut cancelled := new_remote_client(setup_identifier(), fixture_connection(RemoteConnectionOptions{}), cancel.wait(), delegate(app.host.backend.clone()), &app)
	cancel.set(true)
	mut outcome := cancelled.poll()
	assert outcome.cancelled && outcome.clients.len == 0
	outcome.drop()
	cancelled.drop()
	cancel.drop()
	assert C.zrt_released(101) == 1
	C.zrt_set_mode(5)
	mut waiting_cancel := signal[bool]()
	mut waiting := new_remote_client(setup_identifier(), fixture_connection(RemoteConnectionOptions{}), waiting_cancel.wait(), delegate(app.host.backend.clone()), &app)
	C.zrt_time(5050)
	mut timeout := waiting.poll()
	assert timeout.failure == 'client did not become ready within the timeout'
	timeout.drop()
	waiting.drop()
	waiting_cancel.drop()
	assert C.zrt_released(102) == 1
	app.drop()
	assert C.zrt_released(1) == 1
}

fn test_reconnect_resync_attempt_exhaustion_and_superseding() {
	C.zrt_reset()
	mut app := application(fixture_host())
	mut client := connected_fixture(&app)
	client.reconnect()!
	assert client.connection_state() == .reconnecting
	for _ in 0 .. 12 { app.poll() }
	assert client.connection_state() == .connected
	assert C.zrt_event_count(int(EventKind.reconnected)) == 1
	assert C.zrt_released(100) == 1
	C.zrt_set_mode(2)
	client.reconnect()!
	for _ in 0 .. 6 { app.poll() }
	assert client.is_disconnected()
	assert C.zrt_event_count(int(EventKind.disconnected)) == 1
	assert C.zrt_released(101) == 1
	client.drop()
	C.zrt_set_mode(0)
	mut old := connected_fixture(&app)
	mut newer := connected_fixture(&app)
	assert old.is_disconnected()
	assert newer.connection_state() == .connected
	assert C.zrt_released(102) == 1
	old.drop()
	newer.drop()
	app.drop()
	assert C.zrt_released(103) == 1 && C.zrt_released(1) == 1
}

fn test_heartbeat_fused_timer_activity_and_forced_take_semantics() {
	C.zrt_reset()
	mut app := application(fixture_host())
	mut client := connected_fixture(&app)
	C.zrt_time(5000)
	app.poll()
	app.poll()
	app.poll()
	assert client.connection_state() == .connected
	C.zrc_lock()
	data := client.owner.get()
	assert !data.state[0].heartbeats[0].timer_active
	C.zrc_unlock()
	client.set_state(State{ kind: .reconnecting })
	client.force_heartbeat_timeout(0)
	assert client.connection_state() == .disconnected
	assert client.owner.get().state.len == 0
	client.drop()
	app.drop()
	assert C.zrt_released(100) == 1 && C.zrt_released(1) == 1
}

fn test_external_trait_defaults_forwarded_commands_and_handler_lifetime() {
	C.zrt_reset()
	mut remote := fixture_connection(RemoteConnectionOptions{ host_name: 'h' })
	assert !remote.shares_network_interface()
	args := ['a']
	env := {
		'X': 'Y'
	}
	assert remote.tcp_proxy_commands(SocketAddress{ host: '::1', port: 12, ipv6: true }, 9, none, &args)!.len == 0
	remote.build_stdio_command(RemoteCommand{ encoded: [u8(1)] }) or { assert err.msg() == 'stdio commands are not supported by this remote connection' }
	command := remote.build_command('run', &args, &env, '/tmp', PortForward{ local_port: 1, host: 'host', remote_port: 2 }, .yes)!
	assert command.program == 'run' && command.args == args && command.env == env
	remote.drop()
	assert C.zrt_released(100) == 1
	mut host := fixture_host()
	outgoing, mut messages := channel(0)
	mut incoming, receiver := channel(0)
	mut client := channel_client(receiver, outgoing, host.clone(), 'handlers', true)
	mut hello := take_message(&messages)
	hello.drop()
	incoming.send(Envelope{ id: 4, kind: .message, type_name: 'Unhandled' })!
	client.read_messages()!
	mut rejected := take_message(&messages)
	assert rejected.kind == .rpc_error
	assert rejected.error_message == 'no handler registered for Unhandled'
	rejected.drop()
	incoming.send(Envelope{ id: 5, kind: .message, type_name: 'Handled', resources: [tracked(20)] })!
	client.read_messages()!
	assert C.zrt_released(20) == 0
	client.drop()
	assert C.zrt_released(20) == 0
	host.poll_detached()
	assert C.zrt_released(20) == 1
	incoming.drop()
	messages.drop()
	host.drop()
	assert C.zrt_released(1) == 1
}

fn send_activity(client &RemoteClient) ! {
	C.zrc_lock()
	defer { C.zrc_unlock() }
	data := client.owner.get()
	operation := data.state[0].multiplex[0].owner.get()
	context := unsafe { &FixtureOperation(operation.resource.resource().pointer) }
	context.request.senders[1].send(Envelope{})!
}

fn test_heartbeat_timeout_recovery_five_misses_and_broad_connection_access() {
	C.zrt_reset()
	mut app := application(fixture_host())
	mut client := connected_fixture(&app)
	C.zrt_set_mode(1)
	C.zrt_time(5000)
	app.poll()
	C.zrt_time(10000)
	app.poll()
	assert client.connection_state() == .heartbeat_missed
	assert client.owner.get().state[0].missed_heartbeats == 1
	assert client.connection() == none
	assert client.shell() or { '' } == '/bin/bash'
	send_activity(&client)!
	app.poll()
	assert client.connection_state() == .connected
	for missed in 1 .. 6 {
		C.zrt_time(u64(10000 + missed * 10000 - 5000))
		app.poll()
		C.zrt_time(u64(10000 + missed * 10000))
		app.poll()
		if missed < 5 {
			assert client.connection_state() == .heartbeat_missed
			assert client.owner.get().state[0].missed_heartbeats == missed
		} else {
			assert client.connection_state() == .reconnecting
		}
	}
	C.zrt_set_mode(0)
	for _ in 0 .. 10 { app.poll() }
	assert client.connection_state() == .connected
	assert C.zrt_event_count(int(EventKind.reconnected)) == 1
	client.drop()
	app.drop()
	assert C.zrt_released(100) == 1 && C.zrt_released(101) == 1 && C.zrt_released(1) == 1
}

fn test_rpc_remote_started_wrong_type_errors_and_dead_request_consumers() {
	C.zrt_reset()
	mut client, mut server, mut outgoing := pair()
	mut hello := take_message(&outgoing)
	hello.drop()
	mut started := client.wait_for_remote_started()
	assert started.poll().status == .pending
	server.send(Envelope{ id: 7, kind: .remote_started })!
	client.read_messages()!
	assert started.poll().status == .ready
	mut ack := take_message(&outgoing)
	assert ack.responding_to == ?u32(7)
	ack.drop()
	started.drop()
	mut request := client.request(Envelope{ kind: .message, type_name: 'RequestA', expected_response_type: 'ResponseA' }, .message)
	mut sent := take_message(&outgoing)
	id := sent.id
	sent.drop()
	server.send(Envelope{ id: 8, responding_to: id, kind: .message, type_name: 'ResponseB' })!
	client.read_messages()!
	mut bad := request.poll(0)
	assert bad.failure == 'received a response of the wrong type'
	bad.drop()
	request.drop()
	mut stream := client.request_stream(envelope(.message, 'Stream'))
	mut stream_request := take_message(&outgoing)
	stream_id := stream_request.id
	stream_request.drop()
	server.send(Envelope{ id: 9, responding_to: stream_id, kind: .rpc_error, error_message: 'denied', resources: [tracked(25)] })!
	client.read_messages()!
	mut failure := stream.poll()
	assert failure.failure == 'denied' && failure.request_type == 'Stream'
	failure.drop()
	assert C.zrt_released(25) == 1
	assert client.pending_streams() == 0
	stream.drop()
	mut dead := client.request(envelope(.message, 'Abandoned'), .ack)
	mut abandoned := take_message(&outgoing)
	abandoned_id := abandoned.id
	abandoned.drop()
	dead.drop()
	server.send(Envelope{ id: 10, responding_to: abandoned_id, kind: .ack, resources: [tracked(26)] })!
	server.send(Envelope{ id: 11, kind: .remote_started })!
	client.read_messages()!
	assert C.zrt_released(26) == 1
	mut next_ack := take_message(&outgoing)
	assert next_ack.responding_to == ?u32(11)
	next_ack.drop()
	client.drop()
	server.drop()
	outgoing.drop()
}
