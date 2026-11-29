// SPDX-License-Identifier: GPL-3.0-or-later
module acpv1

import json2

fn ht_json(text string) json2.Any { return decode_protocol(text) or { panic(err) } }

fn ht_connection() AcpConnection {
	mut c := AcpConnection{
		id:                       'handler-test'
		accepts_subagent_updates: true
		handlers:                 HandlerRuntime{ enabled: true }
	}
	tid := c.new_thread('s', 7, ['/project'], none, none)
	c.retain_thread(tid) or { panic(err) }
	c.register_session('s', tid, none, none, none, none)
	return c
}

fn ht_dispatch(mut c AcpConnection, id u64, method string, params json2.Any) {
	c.rpc.receive_incoming(RpcIncoming{ kind: .request, id: id, method: method, params: params }) or { panic(err) }
	incoming := c.rpc.take_incoming() or { panic('Missing incoming request') }
	c.dispatch_client_message(incoming)
	if !c.client_foreground_blocked() { c.rpc.finish_incoming() }
}

fn ht_notify(mut c AcpConnection, params json2.Any) {
	c.rpc.receive_incoming(RpcIncoming{ kind: .notification, method: 'session/update', params: params }) or { panic(err) }
	incoming := c.rpc.take_incoming() or { panic('Missing incoming notification') }
	c.dispatch_client_message(incoming)
	if !c.client_foreground_blocked() { c.rpc.finish_incoming() }
}

fn ht_progress(mut c AcpConnection) {
	c.progress_client_handlers()
	if !c.client_foreground_blocked() { c.rpc.finish_incoming() }
}

fn ht_reply(mut c AcpConnection, id u64, value json2.Any) {
	c.handlers.complete_request(HandlerReply{ request_id: id, value: value }) or { panic(err) }
	ht_progress(mut c)
}

fn test_permission_option_conversion_preserves_metadata_and_rejects_extensions() {
	for kind in ['allow_once', 'allow_always', 'reject_once', 'reject_always'] {
		option := json2.Any({
			'optionId': json2.Any('p')
			'name':     json2.Any('Choice')
			'kind':     json2.Any(kind.clone())
			'_meta':    ht_json('{"nested":[null,false,0,""]}')
		})
		converted := permission_option_from_v1(option) or { panic(err) }
		assert h_text(&converted, 'kind') or { '' } == kind
		meta := h_field(&converted, '_meta') or { panic('Missing metadata') }
		assert json2.encode(meta) == '{"nested":[null,false,0,""]}'
	}
	if _ := permission_option_from_v1(ht_json('{"optionId":"p","name":"Bad","kind":"other"}')) {
		assert false
	} else {
		assert err.msg() == 'unsupported permission option kind'
	}
}

fn test_permission_outcome_followup_interrupt_becomes_cancelled() {
	for kind in ['cancelled', 'interrupted_by_follow_up'] {
		value := permission_outcome_to_v1(json2.Any({
			'outcome': json2.Any(kind)
		})) or { panic(err) }
		assert h_text(&value, 'outcome') or { '' } == 'cancelled'
	}
	value := permission_outcome_to_v1(ht_json('{"outcome":"selected","optionId":"allow"}')) or { panic(err) }
	assert h_text(&value, 'optionId') or { '' } == 'allow'
}

fn test_terminal_status_range_and_negative_platform_bits() {
	negative := terminal_exit_status_to_v1(TerminalExitStatusV2{ exit_code: i64(-1073741819), signal: 'SIG', meta: ht_json('{"x":null}') })
	assert negative.exit_code or { u32(0) } == u32(3221225477)
	assert negative.signal or { '' } == 'SIG'
	assert terminal_exit_status_to_v1(TerminalExitStatusV2{ exit_code: i64(-2147483648) }).exit_code or { u32(0) } == u32(2147483648)
	assert terminal_exit_status_to_v1(TerminalExitStatusV2{ exit_code: i64(2147483648) }).exit_code == none
	assert terminal_exit_status_to_v1(TerminalExitStatusV2{ exit_code: i64(-2147483649) }).exit_code == none
	assert terminal_exit_status_to_v1(TerminalExitStatusV2{}).exit_code == none
}

fn test_terminal_cwd_distinguishes_explicit_empty_root_and_child() {
	root := ThreadState{ work_dirs: ['/root'] }
	child := ThreadState{ parent_session_id: 's', work_dirs: ['/child', '/other'] }
	assert terminal_cwd(&root, none) == none
	assert terminal_cwd(&child, none) or { '' } == '/child'
	assert terminal_cwd(&child, '') or { 'missing' } == ''
	assert terminal_cwd(&child, '/explicit') or { '' } == '/explicit'
	assert terminal_cwd(&ThreadState{ parent_session_id: 's' }, none) == none
}

fn test_missing_adapter_returns_error_without_fake_success() {
	mut c := ht_connection()
	c.handlers.enabled = false
	ht_dispatch(mut c, 1, 'fs/write_text_file', ht_json('{"sessionId":"s","path":"a","content":"x"}'))
	assert c.handlers.take_request() == none
	responses := c.rpc.take_outgoing()
	assert responses.len == 1
	assert responses[0].kind == .error_response
	failure := responses[0].failure or { panic('Missing error') }
	assert failure.message.contains('adapter unavailable')
	assert (c.thread_snapshot(1) or { panic('Missing thread') }).strong_refs == 1
}

fn test_write_waits_for_real_completion_and_ignores_request_cancellation() {
	mut c := ht_connection()
	ht_dispatch(mut c, 1, 'fs/write_text_file', ht_json('{"sessionId":"s","path":"a","content":"hello"}'))
	request := c.handlers.take_request() or { panic('Missing write') }
	assert request.operation == .write_text_file
	assert h_text(&request.params, 'content') or { '' } == 'hello'
	assert c.rpc.take_outgoing().len == 0
	assert (c.thread_snapshot(1) or { panic('Missing thread') }).strong_refs == 1
	c.rpc.cancel_incoming(1)
	ht_progress(mut c)
	assert c.rpc.take_outgoing().len == 0
	ht_reply(mut c, request.id, h_empty())
	responses := c.rpc.take_outgoing()
	assert responses.len == 1 && responses[0].kind == .response
	assert (c.thread_snapshot(1) or { panic('Missing thread') }).strong_refs == 1
}

fn test_read_cancellation_drops_native_wait_without_retaining_thread() {
	mut c := ht_connection()
	ht_dispatch(mut c, 2, 'fs/read_text_file', ht_json('{"sessionId":"s","path":"a","line":0,"limit":0}'))
	request := c.handlers.take_request() or { panic('Missing read') }
	assert request.operation == .read_text_file
	assert h_field(&request.params, 'line') != none
	assert h_field(&request.params, 'limit') != none
	c.rpc.cancel_incoming(2)
	ht_progress(mut c)
	assert c.handlers.take_cancellation() or { u64(0) } == request.id
	responses := c.rpc.take_outgoing()
	assert responses.len == 1 && responses[0].kind == .error_response
	assert (responses[0].failure or { panic('Missing error') }).code == -32800
	assert (c.thread_snapshot(1) or { panic('Missing thread') }).strong_refs == 1
	if _ := c.handlers.complete_request(HandlerReply{ request_id: request.id, value: json2.Any('late') }) {
		assert false
	}
}

fn test_permission_flow_awaits_authorization_and_selected_outcome() {
	mut c := ht_connection()
	ht_dispatch(mut c, 3, 'session/request_permission', ht_json('{"sessionId":"s","toolCall":{"toolCallId":"t"},"options":[{"optionId":"yes","name":"Yes","kind":"allow_once"}]}'))
	begin := c.handlers.take_request() or { panic('Missing permission') }
	assert begin.operation == .authorize_permission
	ht_reply(mut c, begin.id, ht_json('{"requestId":99,"taskId":44}'))
	wait := c.handlers.take_request() or { panic('Missing authorization wait') }
	assert wait.operation == .wait_permission
	assert c.rpc.take_outgoing().len == 0
	ht_reply(mut c, wait.id, ht_json('{"outcome":"selected","optionId":"yes"}'))
	responses := c.rpc.take_outgoing()
	assert responses.len == 1
	outcome := h_field(&responses[0].params, 'outcome') or { panic('Missing outcome') }
	assert h_text(&outcome, 'optionId') or { '' } == 'yes'
}

fn test_permission_cancellation_cancels_original_authorization_id() {
	mut c := ht_connection()
	ht_dispatch(mut c, 4, 'session/request_permission', ht_json('{"sessionId":"s","toolCall":{},"options":[]}'))
	begin := c.handlers.take_request() or { panic('Missing permission') }
	ht_reply(mut c, begin.id, ht_json('{"requestId":900,"taskId":44}'))
	wait := c.handlers.take_request() or { panic('Missing wait') }
	c.rpc.cancel_incoming(4)
	ht_progress(mut c)
	assert c.handlers.take_cancellation() or { u64(0) } == wait.id
	cleanup := c.handlers.take_request() or { panic('Missing permission cleanup') }
	assert cleanup.operation == .cancel_permission
	pid := h_field(&cleanup.params, 'requestId') or { panic('Missing requestId') }
	assert h_u64(&pid) or { u64(0) } == 900
	assert c.rpc.take_outgoing().len == 0
	ht_reply(mut c, cleanup.id, h_empty())
	responses := c.rpc.take_outgoing()
	assert responses.len == 1
	assert (responses[0].failure or { panic('Missing cancellation') }).code == -32800
}

fn test_invalid_permission_option_and_unknown_session_never_reach_adapter() {
	mut c := ht_connection()
	ht_dispatch(mut c, 5, 'session/request_permission', ht_json('{"sessionId":"s","toolCall":{},"options":[{"optionId":"x","name":"X","kind":"unknown"}]}'))
	assert c.handlers.take_request() == none
	first := c.rpc.take_outgoing()
	assert (first[0].failure or { panic('Missing error') }).code == -32602
	ht_dispatch(mut c, 6, 'terminal/kill', ht_json('{"sessionId":"absent","terminalId":"t"}'))
	assert c.handlers.take_request() == none
	second := c.rpc.take_outgoing()
	assert second[0].kind == .error_response
	failure := second[0].failure or { panic('Missing session-not-found failure') }
	assert failure.code == -32002
	data := failure.data or { panic('Missing session-not-found data') }
	assert h_text(&data, 'sessionId') or { '' } == 'absent'
}

fn test_elicitation_converts_both_sides_and_preserves_metadata() {
	mut c := ht_connection()
	ht_dispatch(mut c, 7, 'elicitation/create', ht_json('{"mode":"form","message":"Name?","_meta":{"a":null}}'))
	request := c.handlers.take_request() or { panic('Missing elicitation conversion') }
	assert request.operation == .convert_elicitation_request
	ht_reply(mut c, request.id, ht_json('{"mode":"form","message":"Name?","_meta":{"a":null}}'))
	handle := c.handlers.take_request() or { panic('Missing elicitation handler') }
	assert handle.operation == .handle_elicitation
	flag := h_field(&handle.params, 'isV2') or { panic('Missing version') }
	assert !(h_bool(&flag) or { true })
	ht_reply(mut c, handle.id, ht_json('{"action":"accept","content":{"name":"A"}}'))
	convert := c.handlers.take_request() or { panic('Missing response conversion') }
	assert convert.operation == .convert_elicitation_response
	ht_reply(mut c, convert.id, ht_json('{"action":"accept","content":{"name":"A"}}'))
	response := c.rpc.take_outgoing()
	assert h_text(&response[0].params, 'action') or { '' } == 'accept'
}

fn test_notification_registers_display_terminal_before_forwarding_and_gate_release() {
	mut c := ht_connection()
	ht_notify(mut c, ht_json('{"sessionId":"s","update":{"sessionUpdate":"tool_call","title":"Run","_meta":{"terminal_info":{"terminal_id":"t","cwd":"/tmp"}}}}'))
	pre := c.handlers.take_request() or { panic('Missing display terminal') }
	assert pre.operation == .create_display_terminal
	assert c.client_foreground_blocked()
	barrier := c.rpc.drain_foreground() or { panic(err) }
	assert !c.rpc.drain_complete(barrier)
	ht_reply(mut c, pre.id, h_empty())
	forward := c.handlers.take_request() or { panic('Missing update forwarding') }
	assert forward.operation == .forward_session_update
	assert !c.rpc.drain_complete(barrier)
	ht_reply(mut c, forward.id, h_empty())
	assert !c.client_foreground_blocked()
	assert c.rpc.drain_complete(barrier)
}

fn test_notification_forward_failure_still_streams_output_and_exit_in_order() {
	mut c := ht_connection()
	ht_notify(mut c, ht_json('{"sessionId":"s","update":{"sessionUpdate":"tool_call_update","_meta":{"terminal_output":{"terminal_id":"t","data":"héllo"},"terminal_exit":{"terminal_id":"t","exit_code":4294967297,"signal":"TERM"}}}}'))
	forward := c.handlers.take_request() or { panic('Missing forward') }
	c.handlers.complete_request(HandlerReply{ request_id: forward.id, failure: h_error('thread rejected update') }) or { panic(err) }
	ht_progress(mut c)
	output := c.handlers.take_request() or { panic('Missing output') }
	assert output.operation == .terminal_output_event
	assert h_text(&output.params, 'data') or { '' } == 'héllo'
	assert output.byte_data == 'héllo'.bytes()
	ht_reply(mut c, output.id, h_empty())
	exit := c.handlers.take_request() or { panic('Missing exit') }
	assert exit.operation == .terminal_exit_event
	status := h_field(&exit.params, 'status') or { panic('Missing exit status') }
	code := h_field(&status, 'exitCode') or { panic('Missing code') }
	assert h_u64(&code) or { u64(0) } == 1
	ht_reply(mut c, exit.id, h_empty())
	assert !c.client_foreground_blocked()
	assert c.logs == ['thread rejected update']
}

fn test_replay_strips_subagent_state_and_capabilities_without_mutating_input() {
	mut c := ht_connection()
	mut parent := c.session_snapshot('s') or { panic('Missing parent') }
	parent.replay = SessionReplay{}
	c.sessions['s'] = parent.clone()
	ht_notify(mut c, ht_json('{"sessionId":"s","update":{"sessionUpdate":"subagent_update","sessionId":"child","state":null,"capabilities":{"prompt":true}}}'))
	convert := c.handlers.take_request() or { panic('Missing convert') }
	assert h_field(&convert.params, 'state') != none
	ht_reply(mut c, convert.id, clone_protocol(&convert.params))
	apply := c.handlers.take_request() or { panic('Missing apply') }
	assert apply.operation == .apply_subagent_update
	assert h_field(&apply.params, 'state') == none
	assert h_field(&apply.params, 'capabilities') == none
	assert h_field(&convert.params, 'state') != none
	ht_reply(mut c, apply.id, h_empty())
	assert c.handlers.take_request() == none
	assert !c.client_foreground_blocked()
}

fn test_live_subagent_null_clears_state_but_omission_does_not() {
	mut c := ht_connection()
	child_id := c.new_thread('child', 7, ['/child'], none, 's')
	c.retain_thread(child_id) or { panic(err) }
	c.sessions['child'] = AcpSession{ thread_id: child_id, subagent_root: 's' }
	ht_notify(mut c, ht_json('{"sessionId":"s","update":{"sessionUpdate":"subagent_update","sessionId":"child","state":null}}'))
	convert := c.handlers.take_request() or { panic('Missing convert') }
	ht_reply(mut c, convert.id, clone_protocol(&convert.params))
	apply := c.handlers.take_request() or { panic('Missing apply') }
	c.handlers.complete_request(HandlerReply{ request_id: apply.id, thread_id: child_id }) or { panic(err) }
	ht_progress(mut c)
	clear := c.handlers.take_request() or { panic('Missing clear-state') }
	assert clear.operation == .clear_session_state && clear.thread_id == child_id
	ht_reply(mut c, clear.id, h_empty())
	assert (c.thread_snapshot(child_id) or { panic('Missing child') }).strong_refs == 1
	assert (c.thread_snapshot(1) or { panic('Missing parent') }).strong_refs == 1
}

fn test_child_replay_config_and_unadvertised_subagent_messages_are_ignored() {
	mut c := ht_connection()
	mut parent := c.session_snapshot('s') or { panic('Missing parent') }
	parent.replay = SessionReplay{}
	c.sessions['s'] = parent.clone()
	child_id := c.new_thread('child', 7, ['/child'], none, 's')
	c.retain_thread(child_id) or { panic(err) }
	c.config_cells[1] = ConfigOptions{ id: 1 }
	c.sessions['child'] = AcpSession{ thread_id: child_id, subagent_root: 's', config_id: u64(1) }
	ht_notify(mut c, ht_json('{"sessionId":"child","update":{"sessionUpdate":"config_option_update","configOptions":[]}}'))
	assert (c.config_cell(1) or { panic('Missing config') }).revision == 0
	assert c.handlers.take_request() == none
	c.accepts_subagent_updates = false
	ht_notify(mut c, ht_json('{"sessionId":"s","update":{"sessionUpdate":"session_message","content":"x"}}'))
	assert c.handlers.take_request() == none
	assert c.logs.len == 1
}

fn test_dead_thread_still_applies_config_and_session_info_metadata() {
	mut c := ht_connection()
	c.config_cells[1] = ConfigOptions{ id: 1 }
	mut session := c.session_snapshot('s') or { panic('Missing session') }
	session.config_id = u64(1)
	c.sessions['s'] = session.clone()
	mut state := c.thread_snapshot(1) or { panic('Missing thread') }
	state.alive = false
	c.threads[1] = state.clone()
	c.session_list_available = true
	ht_notify(mut c, ht_json('{"sessionId":"s","update":{"sessionUpdate":"config_option_update","configOptions":[{"id":"x","name":"X","type":"boolean","currentValue":false}]}}'))
	assert (c.config_cell(1) or { panic('Missing config') }).revision == 1
	ht_notify(mut c, ht_json('{"sessionId":"s","update":{"sessionUpdate":"session_info_update","title":null,"_meta":{"n":0}}}'))
	assert c.session_list_updates.len == 1
	assert c.handlers.take_request() == none
}

fn test_create_terminal_uses_child_cwd_and_separate_registration_completion() {
	mut c := ht_connection()
	mut state := c.thread_snapshot(1) or { panic('Missing thread') }
	state.parent_session_id = 'parent'
	state.work_dirs = ['/child']
	c.threads[1] = state.clone()
	ht_dispatch(mut c, 8, 'terminal/create', ht_json('{"sessionId":"s","command":"echo","args":["hello"],"env":[{"name":"A","value":"1"},{"name":"A","value":"2"}],"outputByteLimit":0}'))
	create := c.handlers.take_request() or { panic('Missing terminal creation') }
	assert create.operation == .create_terminal_entity
	assert h_text(&create.params, 'cwd') or { '' } == '/child'
	env := h_field(&create.params, 'env') or { panic('Missing env') }
	assert h_text(&env, 'A') or { '' } == '2'
	ht_reply(mut c, create.id, ht_json('{"nativeEntityId":77}'))
	register := c.handlers.take_request() or { panic('Missing terminal registration') }
	assert register.operation == .register_terminal_created
	assert h_text(&register.params, 'label') or { '' } == 'echo hello'
	assert (h_text(&register.params, 'terminalId') or { '' }).len == 36
	assert h_field(&register.params, 'outputByteLimit') != none
	assert c.rpc.take_outgoing().len == 0
	ht_reply(mut c, register.id, json2.Any('registered'))
	response := c.rpc.take_outgoing()
	assert h_text(&response[0].params, 'terminalId') or { '' } == 'registered'
}

fn test_terminal_output_and_wait_translate_exit_status_and_propagate_errors() {
	mut c := ht_connection()
	ht_dispatch(mut c, 9, 'terminal/output', ht_json('{"sessionId":"s","terminalId":"t"}'))
	output := c.handlers.take_request() or { panic('Missing output request') }
	ht_reply(mut c, output.id, ht_json('{"output":"text","truncated":false,"exitStatus":{"exitCode":-1,"_meta":{"x":null}}}'))
	response := c.rpc.take_outgoing()
	status := h_field(&response[0].params, 'exitStatus') or { panic('Missing status') }
	code := h_field(&status, 'exitCode') or { panic('Missing code') }
	assert h_u64(&code) or { u64(0) } == u64(4294967295)
	ht_dispatch(mut c, 10, 'terminal/wait_for_exit', ht_json('{"sessionId":"s","terminalId":"t"}'))
	wait := c.handlers.take_request() or { panic('Missing wait') }
	c.handlers.complete_request(HandlerReply{ request_id: wait.id, failure: RpcFailure{ code: -32002, message: 'No terminal' } }) or { panic(err) }
	ht_progress(mut c)
	failure := c.rpc.take_outgoing()
	assert (failure[0].failure or { panic('Missing failure') }).code == -32002
}

fn test_terminal_creation_releases_native_entity_when_weak_thread_dies() {
	mut c := ht_connection()
	ht_dispatch(mut c, 30, 'terminal/create', ht_json('{"sessionId":"s","command":"sleep","args":["1"]}'))
	create := c.handlers.take_request() or { panic('Missing create') }
	assert (c.thread_snapshot(1) or { panic('Missing thread') }).strong_refs == 1
	c.release_thread(1)
	assert !c.thread_alive(1)
	ht_reply(mut c, create.id, ht_json('{"nativeEntityId":99}'))
	dispose := c.handlers.take_request() or { panic('Missing native entity release') }
	assert dispose.operation == .release_created_terminal_entity
	assert h_field(&dispose.params, 'nativeEntityId') != none
	assert c.rpc.take_outgoing().len == 0
	ht_reply(mut c, dispose.id, h_empty())
	responses := c.rpc.take_outgoing()
	assert responses.len == 1 && responses[0].kind == .error_response
	assert (responses[0].failure or { panic('Missing error') }).message.contains('released')
	assert c.handlers.take_request() == none
}

fn test_permission_cancellation_after_thread_dies_skips_invalid_update() {
	mut c := ht_connection()
	ht_dispatch(mut c, 31, 'session/request_permission', ht_json('{"sessionId":"s","toolCall":{},"options":[]}'))
	begin := c.handlers.take_request() or { panic('Missing permission') }
	ht_reply(mut c, begin.id, ht_json('{"requestId":999}'))
	wait := c.handlers.take_request() or { panic('Missing wait') }
	c.release_thread(1)
	c.rpc.cancel_incoming(31)
	ht_progress(mut c)
	assert c.handlers.take_cancellation() or { u64(0) } == wait.id
	assert c.handlers.take_request() == none
	responses := c.rpc.take_outgoing()
	assert responses.len == 1
	assert (responses[0].failure or { panic('Missing error') }).code == -32800
	assert c.logs.len == 1 && c.logs[0].contains('released')
}

fn test_synchronous_terminal_kill_holds_foreground_gate_and_temporary_lease() {
	mut c := ht_connection()
	ht_dispatch(mut c, 32, 'terminal/kill', ht_json('{"sessionId":"s","terminalId":"t"}'))
	kill := c.handlers.take_request() or { panic('Missing kill') }
	assert c.client_foreground_blocked()
	assert (c.thread_snapshot(1) or { panic('Missing thread') }).strong_refs == 2
	c.release_thread(1)
	assert c.thread_alive(1)
	barrier := c.rpc.drain_foreground() or { panic(err) }
	assert !c.rpc.drain_complete(barrier)
	c.rpc.receive_incoming(RpcIncoming{ kind: .request, id: 33, method: 'terminal/output', params: ht_json('{"sessionId":"s","terminalId":"t"}') }) or { panic(err) }
	assert c.rpc.take_incoming() == none
	ht_reply(mut c, kill.id, h_empty())
	assert !c.client_foreground_blocked()
	assert !c.thread_alive(1)
	assert c.rpc.drain_complete(barrier)
	assert c.rpc.take_incoming() != none
}

fn test_handler_teardown_cancels_native_captures_and_releases_temporary_owners() {
	mut c := ht_connection()
	ht_dispatch(mut c, 40, 'fs/read_text_file', ht_json('{"sessionId":"s","path":"a"}'))
	read := c.handlers.take_request() or { panic('Missing read') }
	ht_dispatch(mut c, 41, 'terminal/kill', ht_json('{"sessionId":"s","terminalId":"t"}'))
	kill := c.handlers.take_request() or { panic('Missing kill') }
	assert c.client_foreground_blocked()
	c.release_thread(1)
	assert c.thread_alive(1)
	barrier := c.rpc.drain_foreground() or { panic(err) }
	assert !c.rpc.drain_complete(barrier)
	c.release_client_handlers()
	assert !c.thread_alive(1)
	assert !c.client_foreground_blocked()
	assert c.rpc.drain_complete(barrier)
	assert c.handlers.pending.len == 0 && !c.handlers.enabled
	assert c.handlers.take_cancellation() or { u64(0) } == read.id
	assert c.handlers.take_cancellation() or { u64(0) } == kill.id
	assert c.handlers.take_cancellation() == none
	if _ := c.handlers.complete_request(HandlerReply{ request_id: kill.id }) {
		assert false
	}
	if _ := c.rpc.respond(40, json2.Any('late')) {
		assert false
	}
	c.release_client_handlers()
	assert c.handlers.take_cancellation() == none
}

fn test_weak_identity_lookup_preserves_cancellation_and_conversion_order() {
	mut c := ht_connection()
	c.release_thread(1)
	assert !c.thread_alive(1)
	c.rpc.receive_incoming(RpcIncoming{
		kind:      .request
		id:        50
		method:    'fs/read_text_file'
		params:    ht_json('{"sessionId":"s","path":"a"}')
		cancelled: true
	}) or { panic(err) }
	incoming := c.rpc.take_incoming() or { panic('Missing cancelled request') }
	c.dispatch_client_message(incoming)
	c.rpc.finish_incoming()
	read := c.rpc.take_outgoing()
	assert (read[0].failure or { panic('Missing cancellation') }).code == -32800
	ht_dispatch(mut c, 51, 'session/request_permission', ht_json('{"sessionId":"s","toolCall":{},"options":[{"optionId":"x","name":"X","kind":"unknown"}]}'))
	permission := c.rpc.take_outgoing()
	assert (permission[0].failure or { panic('Missing conversion error') }).code == -32602
	assert c.handlers.take_request() == none
}
