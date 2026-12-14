// SPDX-License-Identifier: GPL-3.0-or-later
module acpv1

import json2
import math

fn core_json(text string) json2.Any { return decode_protocol(text) or { panic(err) } }

fn test_protocol_decoder_preserves_full_integer_range_and_fractional_values() {
	value := core_json('{"maximum":18446744073709551615,"minimum":-9223372036854775808,"fraction":0.25,"text":"18446744073709551615"}')
	maximum := p_field(&value, 'maximum') or { panic('maximum') }
	minimum := p_field(&value, 'minimum') or { panic('minimum') }
	assert maximum is u64 && minimum is i64
	assert json2.encode(maximum) == '18446744073709551615'
	assert json2.encode(minimum) == '-9223372036854775808'
	assert p_string_field(&value, 'text') or { '' } == '18446744073709551615'
	assert p_field(&value, 'fraction') or { json2.Any(0) } == json2.Any(f64(0.25))
}

fn test_protocol_decoder_preserves_negative_zero_metadata() {
	value := core_json('-0')
	assert value is f64
	assert math.f64_bits(value) == u64(1) << 63
}

fn core_connection() AcpConnection {
	mut c := AcpConnection{ id: 'fixture', telemetry_id_value: 'fixture', accepts_subagent_updates: true }
	id := c.new_thread('s', 1, ['/work'], none, none)
	c.retain_thread(id) or { panic(err) }
	c.register_session('s', id, none, none, none, none)
	return c
}

fn test_ordered_reply_waits_for_prior_foreground_work_and_blocks_later_messages() {
	mut rpc := RpcRuntime{}
	id := ordered_response(mut rpc, 'session/load', core_json('{"sessionId":"s"}')) or { panic(err) }
	rpc.receive_incoming(RpcIncoming{ kind: .notification, method: 'before' }) or { panic(err) }
	rpc.complete_request(id, RpcReply{ value: core_json('{"loaded":true}') }) or { panic(err) }
	rpc.receive_incoming(RpcIncoming{ kind: .notification, method: 'after' }) or { panic(err) }
	assert rpc.poll_request(id) == none
	assert (rpc.take_incoming() or { panic('before') }).method == 'before'
	assert rpc.poll_request(id) == none
	rpc.finish_incoming()
	assert rpc.poll_request(id) != none
	assert rpc.take_incoming() == none
	drain := rpc.drain_foreground() or { panic(err) }
	assert rpc.drain_complete(drain)
	rpc.release_response(id)
	assert (rpc.take_incoming() or { panic('after') }).method == 'after'
	rpc.finish_incoming()
}

fn test_foreground_barrier_waits_for_synchronous_handler_completion() {
	mut rpc := RpcRuntime{}
	rpc.receive_incoming(RpcIncoming{ kind: .notification, method: 'work' }) or { panic(err) }
	rpc.take_incoming() or { panic('incoming') }
	id := rpc.drain_foreground() or { panic(err) }
	assert !rpc.drain_complete(id)
	rpc.finish_incoming()
	assert rpc.drain_complete(id)
}

fn test_cancel_keeps_late_response_available_and_deduplicates_cancellation() {
	mut rpc := RpcRuntime{}
	id := rpc.send_ordered_request('session/new', core_json('{}')) or { panic(err) }
	rpc.cancel_request(id)
	rpc.cancel_request(id)
	assert rpc.outgoing.len == 2
	assert rpc.outgoing[1].kind == .cancel
	rpc.complete_request(id, RpcReply{ value: core_json('{"sessionId":"late"}') }) or { panic(err) }
	reply := rpc.poll_request(id) or { panic('late response discarded') }
	assert p_string_field(&reply.value, 'sessionId') or { '' } == 'late'
}

fn test_rpc_snapshots_do_not_consume_nested_payload_or_failure() {
	mut rpc := RpcRuntime{}
	id := rpc.send_request('nested', core_json('{"data":[null,{"x":"kept"}]}')) or { panic(err) }
	first := rpc.request(id) or { panic('request') }
	_ = json2.encode(clone_protocol(&first.params))
	second := rpc.request(id) or { panic('request consumed') }
	assert cfg_same_value(&second.params, core_json('{"data":[null,{"x":"kept"}]}'))
	rpc.complete_request(id, RpcReply{ failure: RpcFailure{ code: -32000, message: 'Login', data: core_json('{"nested":[null,7]}') } }) or { panic(err) }
	for _ in 0 .. 3 {
		reply := rpc.poll_request(id) or { panic('reply') }
		failure := reply.failure or { panic('failure') }
		assert failure.code == -32000
		assert failure.data != none
	}
}

fn test_duplicate_reply_is_rejected() {
	mut rpc := RpcRuntime{}
	id := rpc.send_request('request', core_json('{}')) or { panic(err) }
	rpc.complete_request(id, RpcReply{}) or { panic(err) }
	rpc.complete_request(id, RpcReply{}) or { return }
	assert false
}

fn test_client_capabilities_and_v2_ingress_keep_v1_transport() {
	caps := client_capabilities_for_agent('cursor')
	meta := p_field(&caps, '_meta') or { panic('metadata') }
	assert p_has(&meta, parameterized_model_picker_meta_key)
	assert p_has(&caps, 'subagents') && p_has(&caps, 'plan')
	plain := client_capabilities_for_agent('different')
	plain_meta := p_field(&plain, '_meta') or { panic('metadata') }
	assert !p_has(&plain_meta, parameterized_model_picker_meta_key)
	c := AcpConnection{ runtime_handle: RuntimeHandle{ id: 17 } }
	builder := c.with_v2_client_ingress(client_builder('zed'))
	assert builder.transport_version == 1 && builder.v2_ingress
	assert builder.foreground_runtime_id == 17
	assert connect_client_future('zed', 19).builder.foreground_runtime_id == 19
	assert builder.request_handlers.len == 9 && builder.notification_handlers.len == 3
}

fn test_prompt_capability_flags_convert_to_objects_and_preserve_metadata() {
	c := AcpConnection{ capabilities: AgentCapabilities{ prompt: core_json('{"image":true,"audio":false,"embeddedContext":true,"_meta":{"x":null}}') } }
	actual := c.prompt_capabilities()
	assert cfg_same_value(&actual, core_json('{"image":{},"embeddedContext":{},"_meta":{"x":null}}'))
}

fn test_auth_method_conversion_preserves_empty_values_and_sorts_environment() {
	methods := auth_methods_from_v1([core_json('{"id":"terminal","type":"terminal","name":"","description":"","args":["auth",""],"env":{"Z":"z","A":""},"_meta":{"nested":[null]}}')]) or { panic(err) }
	assert cfg_same_value(&methods[0], core_json('{"type":"terminal","methodId":"terminal","name":"","description":"","args":["auth",""],"env":[{"name":"A","value":""},{"name":"Z","value":"z"}],"_meta":{"nested":[null]}}'))
}

fn test_unknown_auth_method_rejected_without_running_metadata_command() {
	auth_methods_from_v1([core_json('{"type":"_custom","id":"unknown","name":"x"}')]) or { return }
	assert false
}

fn test_meta_terminal_auth_defaults_and_malformed_metadata() {
	task := meta_terminal_auth_task('agent', 'login', core_json('{"_meta":{"terminal-auth":{"label":"Login","command":"agent"}}}')) or { panic('task') }
	assert task.id == 'external-agent-agent-login-login'
	assert task.args.len == 0 && task.env.len == 0
	assert meta_terminal_auth_task('a', 'm', core_json('{"_meta":{"terminal-auth":{"label":"L","command":"a","args":null}}}')) == none
}

fn test_terminal_auth_adapter_is_explicit_and_pending_until_completion() {
	mut c := AcpConnection{ id: 'agent', auth_methods_value: [core_json('{"type":"terminal","methodId":"login","name":"Login"}')], root_adapter: RootAdapter{ enabled: true } }
	task := c.terminal_auth_task('login') or { panic('task') }
	assert !(c.root_task(task) or { panic('result') }).done
	assert c.root_adapter.requests.len == 1
	id := c.root_adapter.requests[0].id
	c.root_adapter.complete(id, RpcReply{ value: core_json('{"command":"agent","args":["login"]}') }) or { panic(err) }
	c.progress_root_operations()
	assert (c.root_task(task) or { panic('result') }).done
}

fn test_authenticate_rejects_terminal_and_unknown_methods_before_publication() {
	mut c := AcpConnection{ auth_methods_value: [core_json('{"type":"terminal","methodId":"login","name":"Login"}')] }
	c.authenticate('login') or {
		assert c.rpc.outgoing.len == 0
		return
	}
	assert false
}

fn test_authentication_preserves_sdk_error_record() {
	mut c := AcpConnection{ auth_methods_value: [core_json('{"type":"agent","methodId":"login","name":"Login"}')] }
	task := c.authenticate('login') or { panic(err) }
	id := (c.root_operation(task.id) or { panic('operation') }).request_id
	c.rpc.complete_request(id, RpcReply{ failure: RpcFailure{ code: -32000, message: 'Sign in again', data: core_json('{"detail":{"retain":[null,7]}}') } }) or { panic(err) }
	c.progress_root_operations()
	result := c.root_task(task) or { panic('result') }
	failure := result.failure or { panic('error missing') }
	assert failure.code == -32000 && failure.message == 'Sign in again'
	assert failure.data != none
}

fn test_auth_notification_supersedes_pending_query_even_when_identical() {
	mut c := AcpConnection{ auth_status_enabled: true }
	c.refresh_auth_status()
	id := c.auth_request or { panic('query') }
	c.handle_auth_status_update(core_json('{"state":"unauthenticated","accounts":[]}'))
	c.handle_auth_status_update(core_json('{"state":"unauthenticated","accounts":[]}'))
	c.rpc.complete_request(id, RpcReply{ value: core_json('{"state":"authenticated"}') }) or { panic(err) }
	c.progress_root_operations()
	status := c.auth_status_value or { panic('status') }
	assert p_string_field(&status, 'state') or { '' } == 'unauthenticated'
	assert c.auth_status_revision == 2
}

fn test_failed_auth_probe_becomes_unknown_without_login_failure() {
	mut c := AcpConnection{ auth_status_enabled: true }
	c.refresh_auth_status()
	id := c.auth_request or { panic('query') }
	c.rpc.complete_request(id, RpcReply{ failure: RpcFailure{ code: -32601, message: 'unsupported' } }) or { panic(err) }
	c.progress_root_operations()
	status := c.auth_status_value or { panic('status') }
	assert p_string_field(&status, 'state') or { '' } == 'unknown'
	assert c.load_error_events.len == 0
}

fn test_prompt_conversion_rejects_unrepresentable_blocks_and_roles() {
	c := AcpConnection{}
	c.validate_prompt_content([core_json('{"type":"resource_link","name":"x","uri":"u","icons":[{"src":"i"}]}')]) or {
		c.validate_prompt_content([core_json('{"type":"text","text":"x","annotations":{"audience":["system"]}}')]) or { return }
	}
	assert false
}

fn test_prompt_conversion_preserves_metadata_and_drops_unrepresentable_size() {
	converted := content_to_v1(core_json('{"type":"resource_link","name":"x","uri":"u","icons":[],"size":18446744073709551615,"_meta":{"x":[null,true]}}')) or { panic(err) }
	assert !p_has(&converted, 'size') && !p_has(&converted, 'icons')
	assert p_has(&converted, '_meta')
}

fn test_prompt_cancel_suppresses_only_exact_legacy_abort_shape() {
	mut c := core_connection()
	task := c.prompt(core_json('{"sessionId":"s","prompt":[{"type":"text","text":"hello"}]}')) or { panic(err) }
	c.cancel('s') or { panic(err) }
	id := (c.root_operation(task.id) or { panic('operation') }).request_id
	c.rpc.complete_request(id, RpcReply{ failure: RpcFailure{ code: -32603, message: 'Internal error', data: core_json('{"details":"This operation was aborted"}') } }) or { panic(err) }
	c.progress_root_operations()
	result := c.root_task(task) or { panic('task') }
	assert result.done && result.failure == none
	assert p_string_field(&result.value, 'stopReason') or { '' } == 'cancelled'
	assert !(c.session_snapshot('s') or { panic('session') }).suppress_abort_err
}

fn test_prompt_abort_with_extra_error_field_remains_sdk_error() {
	mut c := core_connection()
	task := c.prompt(core_json('{"sessionId":"s","prompt":[]}')) or { panic(err) }
	c.cancel('s') or { panic(err) }
	id := (c.root_operation(task.id) or { panic('operation') }).request_id
	c.rpc.complete_request(id, RpcReply{ failure: RpcFailure{ code: -32603, message: 'original', data: core_json('{"details":"The user aborted a request","extra":null}') } }) or { panic(err) }
	c.progress_root_operations()
	result := c.root_task(task) or { panic('task') }
	failure := result.failure or { panic('error') }
	assert failure.message == 'original' && failure.data != none
}

fn test_stdio_requires_adapter_and_keeps_startup_pending() {
	mut missing := ProcessHost{}
	AcpConnection.stdio(StdioOptions{}, mut missing) or {
		mut host := ProcessHost{ enabled: true }
		mut task := connect(StdioOptions{ agent_id: 'a', command: AgentServerCommand{ path: 'agent' } }, mut host) or { panic(err) }
		task.progress(mut host)
		assert task.phase == .spawn && host.requests.len == 1
		return
	}
	assert false
}

fn core_start(mut host ProcessHost, options StdioOptions) StartupTask {
	mut task := connect(options, mut host) or { panic(err) }
	host.complete_spawn(task.spawn_id, ProcessSpawnReply{ process: SpawnedProcess{ child_id: 9, incoming: 10, outgoing: 11, stderr: 12, runtime_id: 13, elicitation_store_id: 14 } }) or { panic(err) }
	host.update_process(9, ProcessState{ connection_published: true }) or { panic(err) }
	task.progress(mut host)
	assert task.phase == .initialize
	return task
}

fn test_initialize_gemini_override_strips_acp_flags_and_negotiates_features() {
	mut host := ProcessHost{ enabled: true }
	mut task := core_start(mut host, StdioOptions{ agent_id: 'gemini', acp_beta: true, command: AgentServerCommand{ path: '/bin/gemini', args: [
		'--acp',
		'--project',
		'p',
		'--experimental-acp',
	], env: {
		'EMPTY': ''
	} }, default_mode: 'ask' })
	task.connection.rpc.complete_request(task.initialize_id, RpcReply{ value: core_json('{"protocolVersion":1,"agentCapabilities":{"loadSession":true,"sessionCapabilities":{"list":{},"close":{},"delete":{}},"auth":{"status":{},"logout":{}}},"agentInfo":{"name":"provided","version":""},"authMethods":[]}') }) or { panic(err) }
	task.progress(mut host)
	assert task.phase == .ready
	assert task.connection.telemetry_id() == 'provided' && task.connection.agent_version() == none
	assert task.connection.session_list_available && task.connection.auth_status_enabled
	method := task.connection.auth_methods()[0]
	auth := meta_terminal_auth_task('gemini', gemini_terminal_auth_method_id, method) or { panic('gemini auth') }
	assert auth.args == ['--project', 'p'] && auth.env['EMPTY'] == ''
	assert task.connection.defaults.mode() or { '' } == 'ask'
}

fn test_unsupported_protocol_releases_native_child_and_lease() {
	mut host := ProcessHost{ enabled: true }
	mut task := core_start(mut host, StdioOptions{ agent_id: 'a', installation_lease: 77 })
	task.connection.rpc.complete_request(task.initialize_id, RpcReply{ value: core_json('{"protocolVersion":0,"agentCapabilities":{}}') }) or { panic(err) }
	task.progress(mut host)
	assert task.phase == .failed && task.connection.child_handle == none
	assert host.released_children[9]
	mut released := 0
	for request in host.requests {
		if request.kind == .release_child {
			released++
			assert request.installation_lease == 77
		}
	}
	assert released == 1
}

fn test_abandoned_spawn_releases_child_that_arrives_later() {
	mut host := ProcessHost{ enabled: true }
	mut task := connect(StdioOptions{ agent_id: 'a', installation_lease: 21 }, mut host) or { panic(err) }
	task.abandon(mut host)
	host.complete_spawn(task.spawn_id, ProcessSpawnReply{ process: SpawnedProcess{ child_id: 9, runtime_id: 13 } }) or { panic(err) }
	task.progress(mut host)
	task.progress(mut host)
	mut released := 0
	for request in host.requests { if request.kind == .release_child { released++ } }
	assert released == 1
}

fn test_debug_subscription_preserves_history_and_new_message_snapshots() {
	mut c := AcpConnection{ debug_messages: [DebugMessage{ direction: 'incoming', content: core_json('{"x":[null]}') }] }
	mut subscription := c.subscribe_debug_messages()
	assert subscription.history.len == 1
	c.debug_messages << DebugMessage{ direction: 'outgoing', content: core_json('{}') }
	assert c.read_debug_messages(mut subscription).len == 1
	assert c.read_debug_messages(mut subscription).len == 0
	assert c.subscribe_debug_messages().history.len == 2
}

fn test_close_failure_is_logged_and_foreground_is_still_drained() {
	mut c := AcpConnection{}
	task := close_session_and_drain(mut c, 's', true) or { panic(err) }
	id := (c.root_operation(task.id) or { panic('operation') }).request_id
	c.rpc.complete_request(id, RpcReply{ failure: RpcFailure{ code: -32002, message: 'already closed' } }) or { panic(err) }
	c.progress_root_operations()
	result := c.root_task(task) or { panic('result') }
	assert result.done && result.failure == none
	assert c.logs == ['already closed']
}
