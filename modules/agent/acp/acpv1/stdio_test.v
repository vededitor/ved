// SPDX-License-Identifier: GPL-3.0-or-later
module acpv1

import json2

fn stdio_json(text string) json2.Any { return decode_protocol(text) or { panic(err) } }

fn stdio_spawn(mut host ProcessHost, published bool) StartupTask {
	mut task := connect(StdioOptions{ agent_id: 'test', installation_lease: 55 }, mut host) or { panic(err) }
	host.complete_spawn(task.spawn_id, ProcessSpawnReply{ process: SpawnedProcess{ child_id: 90, runtime_id: 91, stderr: 92, incoming: 93, outgoing: 94 } }) or { panic(err) }
	host.update_process(90, ProcessState{ connection_published: published }) or { panic(err) }
	task.progress(mut host)
	return task
}

fn stdio_ready(mut host ProcessHost) StartupTask {
	mut task := stdio_spawn(mut host, true)
	task.connection.rpc.complete_request(task.initialize_id, RpcReply{ value: stdio_json('{"protocolVersion":1,"agentCapabilities":{}}') }) or { panic(err) }
	task.progress(mut host)
	assert task.phase == .ready
	return task
}

fn stdio_release_count(host &ProcessHost) int {
	mut count := 0
	for request in host.requests {
		if request.kind == .release_child {
			count++
			assert request.installation_lease == 55
		}
	}
	return count
}

fn stdio_live_session(mut task StartupTask) u64 {
	id := task.connection.new_thread('live', 1, ['/work'], none, none)
	task.connection.retain_thread(id) or { panic(err) }
	task.connection.register_session('live', id, none, none, none, none)
	return id
}

fn test_stdio_initialize_error_waits_250ms_and_preserves_rpc_record() {
	mut host := ProcessHost{ enabled: true }
	mut task := stdio_spawn(mut host, true)
	task.connection.rpc.complete_request(task.initialize_id, RpcReply{ failure: RpcFailure{ code: -32000, message: 'Sign in', data: stdio_json('{"detail":{"retain":[null,7]}}') } }) or { panic(err) }
	task.progress(mut host)
	assert task.phase == .error_grace && task.failure == none
	assert stdio_release_count(&host) == 0
	host.set_monotonic_time(249) or { panic(err) }
	task.progress(mut host)
	assert task.phase == .error_grace
	host.set_monotonic_time(250) or { panic(err) }
	task.progress(mut host)
	assert task.phase == .failed
	assert (task.failure or { '' }) == 'Sign in'
	failure := task.rpc_failure or { panic('rpc failure') }
	assert failure.code == -32000 && failure.data != none
	assert stdio_release_count(&host) == 1
}

fn test_stdio_process_exit_within_grace_supersedes_initialization_error_after_drain() {
	mut host := ProcessHost{ enabled: true }
	mut task := stdio_spawn(mut host, true)
	task.connection.rpc.complete_request(task.initialize_id, RpcReply{ failure: RpcFailure{ code: -32603, message: 'initialize failed' } }) or { panic(err) }
	task.progress(mut host)
	host.set_monotonic_time(100) or { panic(err) }
	host.update_process(90, ProcessState{ process_exited: true, exit_code: 7, incoming_closed: true, trailing_stderr: 'partial' }) or { panic(err) }
	task.progress(mut host)
	assert task.phase == .exit_drain
	assert task.failure == none && stdio_release_count(&host) == 0
	host.set_monotonic_time(150) or { panic(err) }
	host.update_process(90, ProcessState{ process_exited: true, exit_code: 7, incoming_closed: true, stderr_closed: true, trailing_stderr: 'final stderr' }) or { panic(err) }
	task.progress(mut host)
	assert task.phase == .failed
	exited := task.exit_error or { panic('exit error') }
	assert (exited.exit_code or { -1 }) == 7
	assert (exited.stderr or { '' }) == 'final stderr'
	assert task.rpc_failure == none
	assert stdio_release_count(&host) == 1
}

fn test_stdio_process_exit_before_connection_waits_only_for_stderr() {
	mut host := ProcessHost{ enabled: true }
	mut task := stdio_spawn(mut host, false)
	host.update_process(90, ProcessState{ process_exited: true, exit_code: 3 }) or { panic(err) }
	task.progress(mut host)
	assert task.phase == .exit_drain
	assert task.initialize_id == 0
	host.update_process(90, ProcessState{ process_exited: true, exit_code: 3, stderr_closed: true, trailing_stderr: 'cannot start' }) or { panic(err) }
	task.progress(mut host)
	assert task.phase == .failed
	assert task.connection.runtime_handle.transport_drained == false
	assert (task.failure or { '' }).contains('cannot start')
}

fn test_stdio_process_exit_during_initialize_waits_for_incoming_and_stderr() {
	mut host := ProcessHost{ enabled: true }
	mut task := stdio_spawn(mut host, true)
	host.update_process(90, ProcessState{ process_exited: true, exit_signal: 9, stderr_closed: true, trailing_stderr: 'killed' }) or { panic(err) }
	task.progress(mut host)
	assert task.phase == .exit_drain
	host.set_monotonic_time(50) or { panic(err) }
	task.progress(mut host)
	assert task.phase == .exit_drain
	host.update_process(90, ProcessState{ process_exited: true, exit_signal: 9, incoming_closed: true, stderr_closed: true, trailing_stderr: 'killed' }) or { panic(err) }
	task.progress(mut host)
	assert task.phase == .failed
	assert ((task.exit_error or { panic('exit') }).exit_signal or { -1 }) == 9
}

fn test_stdio_exit_drain_timeout_uses_actual_partial_stderr_without_claiming_drain() {
	mut host := ProcessHost{ enabled: true }
	mut task := stdio_spawn(mut host, true)
	host.update_process(90, ProcessState{ process_exited: true, exit_code: 4, trailing_stderr: 'partial stderr' }) or { panic(err) }
	task.progress(mut host)
	host.set_monotonic_time(249) or { panic(err) }
	task.progress(mut host)
	assert task.phase == .exit_drain
	host.set_monotonic_time(250) or { panic(err) }
	task.progress(mut host)
	assert task.phase == .failed
	assert !task.connection.runtime_handle.transport_drained
	assert 'Timed out draining ACP output after agent exit' in task.connection.logs
	assert ((task.exit_error or { panic('exit') }).stderr or { '' }) == 'partial stderr'
}

fn test_stdio_connection_closed_without_handle_enters_error_grace() {
	mut host := ProcessHost{ enabled: true }
	mut task := stdio_spawn(mut host, false)
	host.update_process(90, ProcessState{ incoming_closed: true, stderr_closed: true }) or { panic(err) }
	task.progress(mut host)
	assert task.phase == .error_grace
	host.set_monotonic_time(250) or { panic(err) }
	task.progress(mut host)
	assert task.phase == .failed
	assert (task.failure or { '' }) == 'Failed to receive ACP connection handle'
	assert task.initialize_id == 0
}

fn test_stdio_closed_transport_rejects_pending_initialize() {
	mut host := ProcessHost{ enabled: true }
	mut task := stdio_spawn(mut host, true)
	host.update_process(90, ProcessState{ incoming_closed: true, stderr_closed: true }) or { panic(err) }
	task.progress(mut host)
	assert task.phase == .error_grace
	assert !task.connection.rpc.connected
	host.set_monotonic_time(250) or { panic(err) }
	task.progress(mut host)
	assert task.phase == .failed
	assert (task.failure or { '' }).contains('transport closed')
}

fn test_stdio_startup_wait_failure_is_not_an_exit_error() {
	mut host := ProcessHost{ enabled: true }
	mut task := stdio_spawn(mut host, true)
	host.update_process(90, ProcessState{ wait_failure: 'waitpid failed' }) or { panic(err) }
	task.progress(mut host)
	assert task.phase == .failed
	assert (task.failure or { '' }) == 'waitpid failed'
	assert task.exit_error == none
	assert stdio_release_count(&host) == 1
}

fn test_stdio_wait_failure_supersedes_pending_initialization_error_without_exit_record() {
	mut host := ProcessHost{ enabled: true }
	mut task := stdio_spawn(mut host, true)
	task.connection.rpc.complete_request(task.initialize_id, RpcReply{ failure: RpcFailure{ code: -32603, message: 'initialization failed' } }) or { panic(err) }
	task.progress(mut host)
	host.set_monotonic_time(100) or { panic(err) }
	host.update_process(90, ProcessState{ wait_failure: 'wait failed' }) or { panic(err) }
	task.progress(mut host)
	assert task.phase == .failed && task.exit_error == none && task.rpc_failure == none
	assert (task.failure or { '' }) == 'wait failed'
}

fn test_stdio_ready_response_wins_simultaneously_observable_process_exit() {
	mut host := ProcessHost{ enabled: true }
	mut task := stdio_spawn(mut host, true)
	task.connection.rpc.complete_request(task.initialize_id, RpcReply{ value: stdio_json('{"protocolVersion":1,"agentCapabilities":{}}') }) or { panic(err) }
	host.update_process(90, ProcessState{ process_exited: true, exit_code: 0 }) or { panic(err) }
	task.progress(mut host)
	assert task.phase == .ready
	assert task.connection.wait_handle != 0
}

fn test_stdio_pending_process_never_fabricates_startup_completion_or_timeout() {
	mut host := ProcessHost{ enabled: true }
	mut task := stdio_spawn(mut host, true)
	host.set_monotonic_time(100000) or { panic(err) }
	task.progress(mut host)
	assert task.phase == .initialize && task.failure == none
	assert stdio_release_count(&host) == 0
}

fn test_stdio_ready_watch_wait_failure_logs_without_emitting_exit() {
	mut host := ProcessHost{ enabled: true }
	mut task := stdio_ready(mut host)
	stdio_live_session(mut task)
	host.update_process(90, ProcessState{ wait_failure: 'OS wait failed' }) or { panic(err) }
	task.progress(mut host)
	task.progress(mut host)
	assert task.connection.load_error_events.len == 0
	assert task.connection.logs.filter(it == 'ACP process wait failed: OS wait failed').len == 1
	assert task.connection.wait_handle == 0
	assert stdio_release_count(&host) == 0
}

fn test_stdio_ready_exit_waits_for_foreground_handler_acknowledgement() {
	mut host := ProcessHost{ enabled: true }
	mut task := stdio_ready(mut host)
	id := stdio_live_session(mut task)
	task.connection.handlers.enabled = true
	task.connection.rpc.receive_incoming(RpcIncoming{ kind: .notification, method: 'session/update', params: stdio_json('{"sessionId":"live","update":{"sessionUpdate":"agent_message_chunk","content":{"type":"text","text":"last"}}}') }) or { panic(err) }
	task.connection.progress()
	request := task.connection.handlers.take_request() or { panic('native forwarding request') }
	assert task.connection.client_foreground_blocked()
	host.update_process(90, ProcessState{ process_exited: true, exit_code: 0, incoming_closed: true, stderr_closed: true, trailing_stderr: 'last stderr' }) or { panic(err) }
	task.progress(mut host)
	assert task.connection.load_error_events.len == 0
	assert !task.connection.runtime_handle.transport_drained
	task.connection.handlers.complete_request(HandlerReply{ request_id: request.id, value: stdio_json('{}') }) or { panic(err) }
	task.progress(mut host)
	task.progress(mut host)
	assert task.connection.load_error_events.len == 1
	assert task.connection.load_error_events[0].thread_id == id
	code := p_field(&task.connection.load_error_events[0].error, 'exitCode') or { json2.Any(-1) }
	assert (p_integer(&code) or { i64(-1) }) == 0
	assert task.connection.runtime_handle.transport_drained
}

fn test_stdio_ready_exit_timeout_emits_once_with_partial_stderr() {
	mut host := ProcessHost{ enabled: true }
	mut task := stdio_ready(mut host)
	stdio_live_session(mut task)
	host.update_process(90, ProcessState{ process_exited: true, exit_code: 5, trailing_stderr: 'partial' }) or { panic(err) }
	task.progress(mut host)
	assert task.connection.load_error_events.len == 0
	host.set_monotonic_time(250) or { panic(err) }
	task.progress(mut host)
	task.progress(mut host)
	assert task.connection.load_error_events.len == 1
	assert (p_string_field(&task.connection.load_error_events[0].error, 'stderr') or { '' }) == 'partial'
	assert !task.connection.runtime_handle.transport_drained
}

fn test_stdio_abandon_during_grace_releases_child_and_lease_once() {
	mut host := ProcessHost{ enabled: true }
	mut task := stdio_spawn(mut host, true)
	task.connection.rpc.complete_request(task.initialize_id, RpcReply{ failure: RpcFailure{ code: -32603, message: 'init' } }) or { panic(err) }
	task.progress(mut host)
	task.abandon(mut host)
	task.abandon(mut host)
	host.set_monotonic_time(1000) or { panic(err) }
	task.progress(mut host)
	assert task.phase == .abandoned
	assert stdio_release_count(&host) == 1
}

fn test_stdio_native_clock_and_process_status_reject_invalid_inputs() {
	mut host := ProcessHost{ enabled: true }
	mut task := stdio_spawn(mut host, true)
	host.set_monotonic_time(100) or { panic(err) }
	mut rejected_clock := false
	host.set_monotonic_time(99) or { rejected_clock = true }
	assert rejected_clock && host.now_ms == 100
	mut rejected_status := false
	host.update_process(90, ProcessState{ process_exited: true, wait_failure: 'impossible' }) or { rejected_status = true }
	assert rejected_status
	task.abandon(mut host)
}
