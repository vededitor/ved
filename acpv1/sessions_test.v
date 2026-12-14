// SPDX-License-Identifier: GPL-3.0-or-later
module acpv1

import json2

fn session_fixture() AcpConnection {
	return AcpConnection{
		id:                       'test-agent'
		capabilities:             AgentCapabilities{
			load_session:                   true
			session_resume:                 true
			session_close:                  true
			session_additional_directories: true
			session_options:                true
		}
		accepts_subagent_updates: true
	}
}

fn session_json(text string) json2.Any {
	return json2.decode[json2.Any](text) or { panic(err) }
}

fn session_operation_for_task(c &AcpConnection, task_id u64) SessionOperation {
	entry := c.session_task_record(task_id) or { panic('missing task') }
	return c.session_operation(entry.operation_id) or { panic('missing operation') }
}

fn session_tick(mut c AcpConnection) {
	for _ in 0 .. 4 { c.progress_session_operations() }
}

fn test_active_load_callers_share_thread_and_one_rpc() {
	mut c := session_fixture()
	first := c.load_session('shared', 1, ['/work'], 'Title') or { panic(err) }
	second := c.load_session('shared', 1, ['/different'], none) or { panic(err) }
	a := session_operation_for_task(&c, first.id)
	b := session_operation_for_task(&c, second.id)
	assert a.id == b.id
	assert a.thread_id == b.thread_id
	assert (c.thread_snapshot(a.thread_id) or { panic('thread') }).strong_refs == 2
	session_tick(mut c)
	request := session_operation_for_task(&c, first.id).request_id
	assert c.rpc.outgoing.len == 1
	c.rpc.complete_request(request, RpcReply{ value: session_json('{}') }) or { panic(err) }
	session_tick(mut c)
	assert (c.session_task(first.id) or { panic('task') }).status == .ready
	assert (c.session_task(second.id) or { panic('task') }).status == .ready
	assert !c.is_replaying('shared')
	assert 'shared' !in c.pending_sessions
	assert c.rpc.outgoing.len == 1
}

fn test_active_loaded_thread_is_reused_without_wire_rpc() {
	mut c := session_fixture()
	id := c.new_thread('live', 7, ['/work'], none, none)
	c.retain_thread(id) or { panic(err) }
	c.register_session('live', id, none, none, none, none)
	task := c.load_session('live', 8, ['/other'], none) or { panic(err) }
	result := c.session_task(task.id) or { panic('task') }
	assert result.status == .ready
	assert (result.thread_id or { u64(0) }) == id
	assert c.rpc.outgoing.len == 0
	assert (c.thread_snapshot(id) or { panic('thread') }).project_id == 7
}

fn test_load_abandoned_before_publication_has_no_wire_request() {
	mut c := session_fixture()
	task := c.load_session('never-started', 1, ['/work'], none) or { panic(err) }
	c.abandon_session_task(task.id)
	session_tick(mut c)
	assert c.rpc.outgoing.len == 0
	assert 'never-started' !in c.sessions
	assert 'never-started' !in c.pending_sessions
	assert (c.session_task(task.id) or { panic('task') }).status == .abandoned
}

fn test_load_response_applies_state_before_post_response_notifications() {
	mut c := session_fixture()
	task := c.load_session('ordered', 1, ['/work'], none) or { panic(err) }
	session_tick(mut c)
	request := session_operation_for_task(&c, task.id).request_id
	c.rpc.complete_request(request, RpcReply{ value: session_json('{"modes":{"currentModeId":"ask","availableModes":[{"id":"ask","name":"Ask"}]}}') }) or { panic(err) }
	c.rpc.receive_incoming(RpcIncoming{ kind: .notification, method: 'session/update', params: session_json('{"sessionId":"ordered","update":{"sessionUpdate":"current_mode_update","currentModeId":"after"}}') }) or { panic(err) }
	assert c.rpc.take_incoming() == none
	assert c.is_replaying('ordered')
	session_tick(mut c)
	assert !c.is_replaying('ordered')
	modes := c.session_modes('ordered') or { panic('modes') }
	assert (modes.current_mode(&c) or { '' }) == 'ask'
	assert c.rpc.take_incoming() != none
	c.rpc.finish_incoming()
}

fn test_load_error_drains_while_response_gate_is_held() {
	mut c := session_fixture()
	task := c.load_session('failed', 1, ['/work'], none) or { panic(err) }
	session_tick(mut c)
	request := session_operation_for_task(&c, task.id).request_id
	c.rpc.complete_request(request, RpcReply{ failure: RpcFailure{ code: -32603, message: 'failed replay' } }) or { panic(err) }
	c.rpc.receive_incoming(RpcIncoming{ kind: .notification, method: 'session/update', params: session_json('{}') }) or { panic(err) }
	c.progress_session_operations()
	operation := session_operation_for_task(&c, task.id)
	assert operation.phase == .waiting_failure_drain
	assert c.rpc.drain_complete(operation.drain_id)
	assert c.rpc.take_incoming() == none
	c.progress_session_operations()
	assert 'failed' !in c.sessions
	assert 'failed' !in c.pending_sessions
	assert (c.session_task(task.id) or { panic('task') }).status == .failed
	assert c.rpc.take_incoming() != none
	c.rpc.finish_incoming()
}

fn test_abandoned_load_closes_before_replacement_starts() {
	mut c := session_fixture()
	first := c.load_session('reuse', 1, ['/work'], none) or { panic(err) }
	session_tick(mut c)
	first_operation := session_operation_for_task(&c, first.id)
	c.abandon_session_task(first.id)
	replacement := c.load_session('reuse', 2, ['/new'], 'New') or { panic(err) }
	session_tick(mut c)
	assert c.rpc.outgoing.len == 1
	assert session_operation_for_task(&c, replacement.id).phase == .waiting_previous
	c.rpc.complete_request(first_operation.request_id, RpcReply{ value: session_json('{}') }) or { panic(err) }
	session_tick(mut c)
	closing := c.session_operation(first_operation.id) or { panic('old operation') }
	assert closing.phase == .waiting_close_reply
	assert c.rpc.outgoing.len == 2
	assert (c.rpc.request(closing.close_request_id) or { panic('close') }).method == 'session/close'
	c.rpc.complete_request(closing.close_request_id, RpcReply{ value: session_json('{}') }) or { panic(err) }
	session_tick(mut c)
	session_tick(mut c)
	new_operation := session_operation_for_task(&c, replacement.id)
	assert new_operation.thread_id != first_operation.thread_id
	assert new_operation.request_id != first_operation.request_id
	assert new_operation.phase == .waiting_reply
	assert new_operation.title? == 'New'
	assert (c.thread_snapshot(new_operation.thread_id) or { panic('new thread') }).project_id == 2
	assert c.rpc.outgoing.len == 3
}

fn test_dropped_live_thread_is_closed_before_reopen() {
	mut c := session_fixture()
	id := c.new_thread('reopen', 1, ['/work'], none, none)
	c.retain_thread(id) or { panic(err) }
	c.register_session('reopen', id, none, none, none, none)
	c.release_thread(id)
	task := c.resume_session('reopen', 1, ['/work'], none) or { panic(err) }
	assert session_operation_for_task(&c, task.id).phase == .waiting_previous
	session_tick(mut c)
	assert c.rpc.outgoing.len == 1
	assert c.rpc.outgoing[0].method == 'session/close'
}

fn test_stale_load_completion_does_not_overwrite_replacement() {
	mut c := session_fixture()
	task := c.load_session('race', 1, ['/old'], none) or { panic(err) }
	session_tick(mut c)
	old := session_operation_for_task(&c, task.id)
	replacement := c.new_thread('race', 2, ['/new'], none, none)
	c.retain_thread(replacement) or { panic(err) }
	c.register_session('race', replacement, none, none, none, none)
	c.rpc.complete_request(old.request_id, RpcReply{ value: session_json('{}') }) or { panic(err) }
	session_tick(mut c)
	assert (c.session_snapshot('race') or { panic('session') }).thread_id == replacement
	result := c.session_task(task.id) or { panic('task') }
	assert result.status == .failed
	assert (result.failure or { '' }).contains('closed or replaced')
}

fn test_abandoned_new_session_receives_late_success_and_closes_it() {
	mut c := session_fixture()
	task := c.new_session(1, ['/work']) or { panic(err) }
	session_tick(mut c)
	operation := session_operation_for_task(&c, task.id)
	c.abandon_session_task(task.id)
	assert (c.rpc.request(operation.request_id) or { panic('request') }).cancelled
	c.rpc.complete_request(operation.request_id, RpcReply{ value: session_json('{"sessionId":"late"}') }) or { panic(err) }
	session_tick(mut c)
	closing := c.session_operation(operation.id) or { panic('operation') }
	assert closing.phase == .waiting_close_reply
	assert (c.rpc.request(closing.close_request_id) or { panic('close') }).method == 'session/close'
	assert 'late' !in c.sessions
	c.rpc.complete_request(closing.close_request_id, RpcReply{ value: session_json('{}') }) or { panic(err) }
	session_tick(mut c)
	assert (c.session_operation(operation.id) or { panic('operation') }).phase == .done
}

fn test_new_session_invalid_config_closes_unregistered_agent_session() {
	mut c := session_fixture()
	task := c.new_session(1, ['/work']) or { panic(err) }
	session_tick(mut c)
	operation := session_operation_for_task(&c, task.id)
	c.rpc.complete_request(operation.request_id, RpcReply{ value: session_json('{"sessionId":"bad-config","configOptions":[{"id":"bad","name":"Bad","type":"future","currentValue":1}]}') }) or { panic(err) }
	session_tick(mut c)
	closing := c.session_operation(operation.id) or { panic('operation') }
	assert closing.phase == .waiting_close_reply
	assert 'bad-config' !in c.sessions
	c.rpc.complete_request(closing.close_request_id, RpcReply{ value: session_json('{}') }) or { panic(err) }
	session_tick(mut c)
	assert (c.session_task(task.id) or { panic('task') }).status == .failed
}

fn test_new_session_mode_is_optimistic_and_failure_restores_initial_mode() {
	mut c := session_fixture()
	c.defaults = AcpConnectionDefaults.new('code', map[string]AgentConfigOptionValue{})
	task := c.new_session(1, ['/work']) or { panic(err) }
	session_tick(mut c)
	request := session_operation_for_task(&c, task.id).request_id
	c.rpc.complete_request(request, RpcReply{ value: session_json('{"sessionId":"mode","modes":{"currentModeId":"ask","availableModes":[{"id":"ask","name":"Ask"},{"id":"code","name":"Code"}]}}') }) or { panic(err) }
	session_tick(mut c)
	modes := c.session_modes('mode') or { panic('modes') }
	assert (modes.current_mode(&c) or { '' }) == 'code'
	mut set_mode_id := u64(0)
	for id, value in (&c.rpc).requests {
		if value.method == 'session/set_mode' { set_mode_id = id }
	}
	assert set_mode_id != 0
	c.rpc.complete_request(set_mode_id, RpcReply{ failure: RpcFailure{ code: -32603, message: 'No' } }) or { panic(err) }
	c.progress_config_operations()
	assert (modes.current_mode(&c) or { '' }) == 'ask'
	assert (c.session_task(task.id) or { panic('task') }).status == .ready
}

fn test_initial_configuration_is_only_sent_with_beta_and_capability() {
	mut c := session_fixture()
	c.defaults = AcpConnectionDefaults.new(none, {
		'z': AgentConfigOptionValue{ kind: .boolean, boolean: false }
		'a': AgentConfigOptionValue{ kind: .value_id, value_id: 'model' }
	})
	first := c.new_session(1, ['/work']) or { panic(err) }
	session_tick(mut c)
	first_request := c.rpc.request(session_operation_for_task(&c, first.id).request_id) or { panic('request') }
	assert session_optional_json(first_request.params, 'configOptions') == none
	c.acp_beta = true
	second := c.new_session(1, ['/work']) or { panic(err) }
	session_tick(mut c)
	second_request := c.rpc.request(session_operation_for_task(&c, second.id).request_id) or { panic('request') }
	options := session_optional_json(second_request.params, 'configOptions') or { panic('config options') }
	values := cfg_array(options) or { panic(err) }
	assert values.len == 2
	assert (cfg_field_string(values[0], 'configId') or { '' }) == 'a'
	assert (cfg_field_string(values[1], 'configId') or { '' }) == 'z'
}

fn test_cancel_respects_parent_pending_and_sets_abort_suppression_only_on_success() {
	mut c := session_fixture()
	id := c.new_thread('child', 1, ['/work'], none, 'parent')
	c.retain_thread(id) or { panic(err) }
	c.sessions['child'] = AcpSession{ thread_id: id, subagent_root: 'parent' }
	c.pending_sessions['parent'] = PendingAcpSession{ thread_id: 99, operation_id: 99 }
	mut blocked := false
	c.cancel('child') or { blocked = err.msg() == 'Parent session is not active' }
	assert blocked
	assert c.rpc.outgoing.len == 0
	c.pending_sessions.delete('parent')
	c.cancel('child') or { panic(err) }
	assert (c.session_snapshot('child') or { panic('session') }).suppress_abort_err
	assert c.rpc.outgoing.len == 1
	c.rpc.connected = false
	mut session := c.session_snapshot('child') or { panic('session') }
	session.suppress_abort_err = false
	c.sessions['child'] = session
	c.cancel('child') or {}
	assert !(c.session_snapshot('child') or { panic('session') }).suppress_abort_err
}

fn test_parent_removal_disconnects_children_and_preserves_unrelated_sessions() {
	mut c := session_fixture()
	parent := c.new_thread('parent', 1, ['/work'], none, none)
	child := c.new_thread('child', 1, ['/work'], none, 'parent')
	other := c.new_thread('other', 1, ['/work'], none, none)
	for id in [parent, child, other] { c.retain_thread(id) or { panic(err) } }
	c.sessions['parent'] = AcpSession{ thread_id: parent }
	c.sessions['child'] = AcpSession{ thread_id: child, subagent_root: 'parent' }
	c.sessions['other'] = AcpSession{ thread_id: other }
	c.remove_session('parent', parent + 999)
	assert 'parent' in c.sessions
	c.remove_session('parent', parent)
	assert 'parent' !in c.sessions
	assert 'child' !in c.sessions
	assert 'other' in c.sessions
	assert (c.thread_snapshot(child) or { panic('child') }).connection_lost
	assert c.connection_lost_events == [child]
}

fn test_subagents_cannot_open_and_receive_read_only_configuration() {
	mut c := session_fixture()
	id := c.new_thread('child', 1, ['/work'], none, 'parent')
	c.retain_thread(id) or { panic(err) }
	state := c.config_state(none, session_json('[]')) or { panic(err) }
	c.sessions['child'] = AcpSession{ thread_id: id, subagent_root: 'parent', config_id: state.config_id }
	mut blocked := false
	c.load_session('child', 1, ['/work'], none) or { blocked = err.msg().contains('with their parent') }
	assert blocked
	options := c.session_config_options('child') or { panic('options') }
	assert options.read_only
	mut readonly := false
	options.set_config_option('x', session_json('{"type":"boolean","value":true}'), mut c) or { readonly = err.msg().contains('read-only') }
	assert readonly
	assert c.rpc.outgoing.len == 0
}

fn test_successful_new_session_transfers_thread_lease_and_closes_once() {
	mut c := session_fixture()
	task := c.new_session(1, ['/work']) or { panic(err) }
	session_tick(mut c)
	request := session_operation_for_task(&c, task.id).request_id
	c.rpc.complete_request(request, RpcReply{ value: session_json('{"sessionId":"owned"}') }) or { panic(err) }
	session_tick(mut c)
	id := c.take_session_thread(task.id) or { panic(err) }
	c.abandon_session_task(task.id)
	assert c.thread_alive(id)
	c.release_thread(id)
	c.release_thread(id)
	session_tick(mut c)
	mut closes := 0
	for _, value in (&c.rpc).requests { if value.method == 'session/close' { closes++ } }
	assert closes == 1
}

fn test_resume_does_not_mark_history_replay_and_unsupported_actions_do_not_publish() {
	mut c := session_fixture()
	task := c.resume_session('resume', 1, ['/work'], none) or { panic(err) }
	assert !c.is_replaying('resume')
	c.abandon_session_task(task.id)
	c.capabilities = AgentCapabilities{}
	mut load_blocked := false
	c.load_session('unsupported', 1, ['/work'], none) or { load_blocked = err.msg().contains('not supported') }
	mut resume_blocked := false
	c.resume_session('unsupported', 1, ['/work'], none) or { resume_blocked = err.msg().contains('not supported') }
	assert load_blocked && resume_blocked
	session_tick(mut c)
	assert c.rpc.outgoing.len == 0
}

fn test_session_wire_failure_preserves_full_sdk_authentication_record() {
	mut c := session_fixture()
	for kind in [SessionOperationKind.load, SessionOperationKind.resume,
		SessionOperationKind.new_session] {
		task := if kind == .new_session {
			c.new_session(1, ['/work']) or { panic(err) }
		} else {
			c.open_or_create_session('auth-${kind}', 1, ['/work'], none, kind == .load, kind) or { panic(err) }
		}
		session_tick(mut c)
		operation := session_operation_for_task(&c, task.id)
		data := decode_protocol('{"detail":{"retain":[null,18446744073709551615]},"description":"Sign in again"}') or { panic(err) }
		c.rpc.complete_request(operation.request_id, RpcReply{ failure: RpcFailure{ code: -32000, message: 'Authentication required', data: data } }) or { panic(err) }
		session_tick(mut c)
		result := c.session_task(task.id) or { panic('result') }
		assert result.status == .failed
		failure := result.rpc_failure or { panic('SDK failure') }
		assert failure.code == -32000
		assert failure.message == 'Authentication required'
		record := failure.data or { panic('SDK data') }
		assert (p_string_field(&record, 'description') or { '' }) == 'Sign in again'
		assert json2.encode(clone_protocol(&record)).contains('18446744073709551615')
	}
}
