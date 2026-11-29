// SPDX-License-Identifier: GPL-3.0-or-later
module acpv1

import json2

fn cfg_test_json(text string) json2.Any { return decode_protocol(text) or { panic(err) } }

fn cfg_test_options() json2.Any {
	return cfg_test_json('[{"id":"enabled","name":"Enabled","type":"boolean","currentValue":false,"_meta":{"nested":[1,true,null]}}]')
}

fn cfg_test_state(mut c AcpConnection) u64 {
	state := c.config_state(none, cfg_test_options()) or { panic(err) }
	return state.config_id or { panic('missing config cell') }
}

fn test_config_defaults_initial_options_are_sorted_and_typed() {
	defaults := AcpConnectionDefaults.new(none, {
		'model': AgentConfigOptionValue{ value_id: 'large' }
		'fast':  AgentConfigOptionValue{ kind: .boolean, boolean: true }
	})
	actual := json2.Any(defaults.initial_config_options())
	expected := cfg_test_json('[{"configId":"fast","type":"boolean","value":true},{"configId":"model","value":"large"}]')
	assert cfg_same_value(actual, expected)
	assert defaults.config_option('fast') or { panic('missing fast') }.boolean
}

fn test_config_settings_observation_preserves_absent_store_and_refreshes_existing_store() {
	mut defaults := AcpConnectionDefaults.new('initial', {
		'enabled': AgentConfigOptionValue{ kind: .boolean, boolean: true }
	})
	assert !defaults.observe_settings('agent', &SettingsSnapshot{}).active
	assert defaults.mode() or { '' } == 'initial'
	subscription := defaults.observe_settings('agent', &SettingsSnapshot{
		available: true
		agents:    {
			'agent': AgentDefaultSettings{ mode: 'configured' }
		}
	})
	assert subscription.active
	assert defaults.mode() or { '' } == 'configured'
	assert defaults.initial_config_options().len == 0
	defaults.refresh_from_settings('agent', &SettingsSnapshot{ available: true })
	assert defaults.mode() == none
}

fn test_config_options_override_legacy_modes_even_when_empty() {
	mut c := AcpConnection{}
	modes := cfg_test_json('{"currentModeId":"old","availableModes":[{"id":"old","name":"Old"}]}')
	state := c.config_state(modes, cfg_test_json('[]')) or { panic(err) }
	assert state.mode_id == none
	id := state.config_id or { panic('missing empty config cell') }
	assert c.config_cell(id) or { panic('missing cell') }.options.len == 0
}

fn test_config_conversion_preserves_group_and_option_metadata() {
	input := cfg_test_json('[{"id":"model","name":"Model","type":"select","currentValue":"x","options":[{"group":"provider","name":"Provider","options":[{"value":"x","name":"X","description":"","_meta":{"m":[1,null]}}],"_meta":{}}],"description":"","category":"_custom","_meta":{"a":{"b":false}}}]')
	converted := parse_config_options(input) or { panic(err) }
	expected := cfg_test_json('[{"configId":"model","name":"Model","type":"select","currentValue":"x","options":[{"groupId":"provider","name":"Provider","options":[{"value":"x","name":"X","description":"","_meta":{"m":[1,null]}}],"_meta":{}}],"description":"","category":"_custom","_meta":{"a":{"b":false}}}]')
	assert cfg_same_value(json2.Any(cfg_clone_options(converted)), expected)
	assert cfg_field_string((cfg_array(input) or { panic(err) })[0], 'id') or { '' } == 'model'
}

fn test_config_conversion_rejects_unsupported_kind_without_disclosing_payload() {
	input := cfg_test_json('[{"id":"secret","name":"Secret","type":"_custom","currentValue":"private-secret"}]')
	parse_config_options(input) or {
		assert !err.msg().contains('private-secret')
		return
	}
	assert false
}

fn test_config_conversion_rejects_mixed_group_shapes() {
	input := cfg_test_json('[{"id":"m","name":"M","type":"select","currentValue":"x","options":[{"value":"x","name":"X"},{"group":"g","name":"G","options":[]}]}]')
	parse_config_options(input) or { return }
	assert false
}

fn test_config_set_waits_for_response_and_notifies_shared_watchers() {
	mut c := AcpConnection{}
	id := cfg_test_state(mut c)
	options := AcpSessionConfigOptions{ session_id: 's', cell_id: id }
	watch := options.watch(c) or { panic('missing watch') }
	task := options.set_config_option('enabled', cfg_test_json('{"type":"boolean","value":true}'), mut c) or { panic(err) }
	assert !c.config_operation_result(task) or { panic(err) }.ready
	assert !watch.changed(c)
	request := c.rpc.request(task) or { panic('missing request') }
	assert cfg_same_value(request.params, cfg_test_json('{"sessionId":"s","configId":"enabled","type":"boolean","value":true}'))
	c.rpc.complete_request(task, RpcReply{ value: cfg_test_json('{"configOptions":[{"id":"enabled","name":"Enabled","type":"boolean","currentValue":true}]}') }) or { panic(err) }
	c.progress_config_operations()
	assert c.config_operation_result(task) or { panic(err) }.ready
	assert watch.changed(c)
	assert cfg_same_value(options.config_options(c)[0], cfg_test_json('{"configId":"enabled","name":"Enabled","type":"boolean","currentValue":true}'))
}

fn test_config_failed_response_does_not_replace_cell() {
	mut c := AcpConnection{}
	id := cfg_test_state(mut c)
	options := AcpSessionConfigOptions{ session_id: 's', cell_id: id }
	task := options.set_config_option('enabled', cfg_test_json('{"type":"boolean","value":true}'), mut c) or { panic(err) }
	c.rpc.complete_request(task, RpcReply{ value: cfg_test_json('{"configOptions":[{"id":"enabled","name":"Enabled","type":"_unknown","currentValue":true}]}') }) or { panic(err) }
	c.progress_config_operations()
	assert c.config_cell(id) or { panic('cell') }.revision == 0
	c.config_operation_result(task) or { return }
	assert false
}

fn test_config_read_only_rejects_mutation_before_wire_request() {
	mut c := AcpConnection{}
	id := cfg_test_state(mut c)
	options := AcpSessionConfigOptions{ session_id: 'child', cell_id: id, read_only: true }
	options.set_config_option('enabled', cfg_test_json('{"type":"boolean","value":true}'), mut c) or {
		assert c.rpc.take_outgoing().len == 0
		return
	}
	assert false
}

fn test_config_mode_is_optimistic_and_rolls_back_on_failure() {
	mut c := AcpConnection{}
	state := c.config_state(cfg_test_json('{"currentModeId":"old","availableModes":[{"id":"old","name":"Old","description":"","_meta":{"nested":[null]}}]}'), none) or { panic(err) }
	id := state.mode_id or { panic('mode cell') }
	modes := AcpSessionModes{ session_id: 's', cell_id: id }
	task := modes.set_mode('opaque/手動', mut c) or { panic(err) }
	assert modes.current_mode(c) or { '' } == 'opaque/手動'
	c.rpc.complete_request(task, RpcReply{ failure: RpcFailure{ code: -32603, message: 'rejected', data: cfg_test_json('{"detail":[null,18446744073709551615]}') } }) or { panic(err) }
	c.progress_config_operations()
	assert modes.current_mode(c) or { '' } == 'old'
	failure := c.config_operation_failure(task) or { panic('missing raw failure') }
	assert failure.code == -32603
	data := failure.data or { panic('missing error data') }
	assert cfg_same_value(data, cfg_test_json('{"detail":[null,18446744073709551615]}'))
	assert cfg_same_value(modes.all_modes(c)[0], cfg_test_json('{"value":"old","name":"Old","description":"","_meta":{"nested":[null]}}'))
}

fn test_config_defaults_retry_deferred_value_after_dependency_changes() {
	mut c := AcpConnection{
		defaults: AcpConnectionDefaults.new(none, {
			'effort': AgentConfigOptionValue{ value_id: 'ultra' }
			'model':  AgentConfigOptionValue{ value_id: 'new' }
		})
	}
	state := c.config_state(none, cfg_test_json('[{"id":"effort","name":"Effort","type":"select","currentValue":"medium","options":[{"value":"medium","name":"Medium"}]},{"id":"model","name":"Model","type":"select","currentValue":"old","options":[{"value":"old","name":"Old"},{"value":"new","name":"New"}]}]')) or { panic(err) }
	id := state.config_id or { panic('cell') }
	task := c.apply_default_config_options('s', id) or { panic(err) }
	first := c.default_operation(task) or { panic('task') }.waiting or { panic('first request') }
	assert cfg_field_string(c.rpc.request(first) or { panic('request') }.params, 'configId') or { '' } == 'model'
	c.rpc.complete_request(first, RpcReply{ value: cfg_test_json('{"configOptions":[{"id":"effort","name":"Effort","type":"select","currentValue":"medium","options":[{"value":"medium","name":"Medium"},{"value":"ultra","name":"Ultra"}]},{"id":"model","name":"Model","type":"select","currentValue":"new","options":[{"value":"old","name":"Old"},{"value":"new","name":"New"}]}]}') }) or { panic(err) }
	c.progress_config_operations()
	c.progress_default_operations()
	second := c.default_operation(task) or { panic('task') }.waiting or { panic('second request') }
	assert first != second
	assert cfg_field_string(c.rpc.request(second) or { panic('request') }.params, 'configId') or { '' } == 'effort'
	c.rpc.complete_request(second, RpcReply{ value: cfg_test_json('{"configOptions":[{"id":"effort","name":"Effort","type":"select","currentValue":"ultra","options":[{"value":"medium","name":"Medium"},{"value":"ultra","name":"Ultra"}]},{"id":"model","name":"Model","type":"select","currentValue":"new","options":[{"value":"old","name":"Old"},{"value":"new","name":"New"}]}]}') }) or { panic(err) }
	c.progress_config_operations()
	c.progress_default_operations()
	assert c.default_operation_done(task)
	assert c.default_operation(task) or { panic('task') }.attempts.len == 3
}

fn test_config_defaults_do_not_repeat_failed_attempt_in_same_state() {
	mut c := AcpConnection{
		defaults: AcpConnectionDefaults.new(none, {
			'enabled': AgentConfigOptionValue{ kind: .boolean, boolean: true }
		})
	}
	id := cfg_test_state(mut c)
	task := c.apply_default_config_options('s', id) or { panic(err) }
	request := c.default_operation(task) or { panic('task') }.waiting or { panic('request') }
	c.rpc.complete_request(request, RpcReply{ failure: RpcFailure{ code: -32603, message: 'rejected' } }) or { panic(err) }
	c.progress_config_operations()
	c.progress_default_operations()
	assert c.default_operation_done(task)
	assert c.default_operation(task) or { panic('task') }.attempts.len == 1
	assert c.rpc.take_outgoing().len == 1
}

fn test_config_default_drop_cancels_and_ignores_late_response() {
	mut c := AcpConnection{
		defaults: AcpConnectionDefaults.new(none, {
			'enabled': AgentConfigOptionValue{ kind: .boolean, boolean: true }
		})
	}
	id := cfg_test_state(mut c)
	task := c.apply_default_config_options('s', id) or { panic(err) }
	request := c.default_operation(task) or { panic('task') }.waiting or { panic('request') }
	c.cancel_default_operation(task)
	assert c.rpc.request(request) or { panic('request') }.cancelled
	c.rpc.complete_request(request, RpcReply{ value: cfg_test_json('{"configOptions":[]}') }) or { panic(err) }
	c.progress_config_operations()
	assert c.config_cell(id) or { panic('cell') }.options.len == 1
	assert c.config_cell(id) or { panic('cell') }.revision == 0
}

fn test_config_session_list_parses_dates_directories_and_preserves_metadata() {
	mut c := AcpConnection{}
	list := AcpSessionList.new()
	task := list.list_sessions(&AgentSessionListRequest{ cwd: '/work', cursor: '' }, mut c) or { panic(err) }
	assert !c.list_operation_result(task) or { panic(err) }.ready
	c.rpc.complete_request(task, RpcReply{ value: cfg_test_json('{"sessions":[{"sessionId":"a","cwd":"/work","additionalDirectories":["/other","/work"],"title":"","updatedAt":"2025-02-01T03:04:05+03:00","_meta":{"n":[null,1]}},{"sessionId":"b","cwd":"/b","updatedAt":"invalid"}],"nextCursor":"","_meta":{}}') }) or { panic(err) }
	c.progress_list_operations()
	result := c.list_operation_result(task) or { panic(err) }
	assert result.ready
	assert result.response.sessions[0].work_dirs == ['/work', '/other']
	assert result.response.sessions[0].title or { 'missing' } == ''
	assert result.response.sessions[0].updated_at or { '' } == '2025-02-01T00:04:05.000000000Z'
	assert result.response.sessions[1].updated_at == none
	assert result.response.sessions[0].created_at == none
	assert result.response.next_cursor or { 'missing' } == ''
}

fn test_config_delete_missing_session_refreshes_but_other_error_does_not() {
	mut c := AcpConnection{ capabilities: AgentCapabilities{ session_delete: true } }
	list := AcpSessionList.new()
	first := list.delete_session('gone', mut c) or { panic(err) }
	c.rpc.complete_request(first, RpcReply{ failure: RpcFailure{ code: -32002, message: 'not found' } }) or { panic(err) }
	c.progress_list_operations()
	assert c.list_operation_result(first) or { panic(err) }.ready
	watch := list.watch() or { panic('watch') }
	assert watch.receive(mut c) or { panic('refresh') }.kind == .refresh
	second := list.delete_session('denied', mut c) or { panic(err) }
	c.rpc.complete_request(second, RpcReply{ failure: RpcFailure{ code: -32603, message: 'denied' } }) or { panic(err) }
	c.progress_list_operations()
	assert watch.receive(mut c) == none
	c.list_operation_result(second) or { return }
	assert false
}

fn test_config_delete_rejects_subagent_before_dispatch() {
	mut c := AcpConnection{
		capabilities: AgentCapabilities{ session_delete: true }
		sessions:     {
			'child': AcpSession{ subagent_root: 'root' }
		}
	}
	list := AcpSessionList.new()
	list.delete_session('child', mut c) or {
		assert err.msg() == 'Cannot delete a subagent session'
		assert c.rpc.take_outgoing().len == 0
		return
	}
	assert false
}

fn test_config_session_list_receivers_share_queue_and_payload_is_owned() {
	mut c := AcpConnection{}
	list := AcpSessionList.new()
	first := list.watch() or { panic('watch') }
	second := list.watch() or { panic('watch') }
	list.send_info_update('s', cfg_test_json('{"title":"New","_meta":{"x":[null]}}'), mut c)
	list.notify_refresh(mut c)
	assert first.receive(mut c) or { panic('info') }.kind == .session_info
	assert second.receive(mut c) or { panic('refresh') }.kind == .refresh
	assert first.receive(mut c) == none
}

fn test_config_session_directory_projection_retains_order_and_capability() {
	with_extra := session_directories_from_work_dirs(['/primary', '/b', '/a'], true) or { panic(err) }
	without_extra := session_directories_from_work_dirs(['/primary', '/b'], false) or { panic(err) }
	assert with_extra.additional_directories == ['/b', '/a']
	assert without_extra.additional_directories.len == 0
	assert cfg_same_value(with_extra.into_load_session_request('s', []json2.Any{}), cfg_test_json('{"sessionId":"s","cwd":"/primary","additionalDirectories":["/b","/a"],"mcpServers":[]}'))
	session_directories_from_work_dirs([]string{}, true) or {
		assert err.msg() == 'Working directory cannot be empty'
		return
	}
	assert false
}

fn test_config_mcp_adapter_converts_custom_extension_and_http() {
	c := AcpConnection{
		project_mcp: {
			u64(7): [
				McpConfiguration{
					name: 'custom'
					path: '/tool'
					args: ['x']
					env:  {
						'TOKEN': 'value'
					}
				},
				McpConfiguration{ name: 'extension', kind: .extension, path: '/extension' },
				McpConfiguration{
					name:    'remote'
					kind:    .http
					url:     'https://example.test/mcp'
					headers: {
						'Authorization': 'opaque'
					}
				},
			]
		}
	}
	servers := mcp_servers_for_project(7, c)
	assert servers.len == 3
	assert cfg_same_value(servers[0], cfg_test_json('{"name":"custom","command":"/tool","args":["x"],"env":[{"name":"TOKEN","value":"value"}]}'))
	assert cfg_field_string(servers[1], 'command') or { '' } == '/extension'
	assert cfg_same_value(servers[2], cfg_test_json('{"type":"http","name":"remote","url":"https://example.test/mcp","headers":[{"name":"Authorization","value":"opaque"}]}'))
	assert mcp_servers_for_project(7, c).len == 3
	assert mcp_servers_for_project(99, c).len == 0
}

fn test_config_conflicting_defaults_stop_when_option_state_repeats() {
	mut c := AcpConnection{
		defaults: AcpConnectionDefaults.new(none, {
			'a': AgentConfigOptionValue{ kind: .boolean, boolean: true }
			'b': AgentConfigOptionValue{ kind: .boolean, boolean: true }
		})
	}
	state := c.config_state(none, cfg_test_json('[{"id":"a","name":"A","type":"boolean","currentValue":false},{"id":"b","name":"B","type":"boolean","currentValue":false}]')) or { panic(err) }
	id := state.config_id or { panic('cell') }
	task := c.apply_default_config_options('s', id) or { panic(err) }
	for response in [
		'{"configOptions":[{"id":"a","name":"A","type":"boolean","currentValue":true},{"id":"b","name":"B","type":"boolean","currentValue":false}]}',
		'{"configOptions":[{"id":"a","name":"A","type":"boolean","currentValue":false},{"id":"b","name":"B","type":"boolean","currentValue":true}]}',
		'{"configOptions":[{"id":"a","name":"A","type":"boolean","currentValue":true},{"id":"b","name":"B","type":"boolean","currentValue":false}]}',
	] {
		operation := c.default_operation(task) or { panic('task') }
		request_id := operation.waiting or { panic('request') }
		c.rpc.complete_request(request_id, RpcReply{ value: cfg_test_json(response) }) or { panic(err) }
		c.progress_config_operations()
		c.progress_default_operations()
	}
	assert c.default_operation_done(task)
	assert c.default_operation(task) or { panic('task') }.attempts.len == 3
	assert c.rpc.take_outgoing().len == 3
}

fn test_config_facades_share_canonical_state_but_return_independent_snapshots() {
	mut c := AcpConnection{}
	id := cfg_test_state(mut c)
	first := AcpSessionConfigOptions{ session_id: 's', cell_id: id }
	second := AcpSessionConfigOptions{ session_id: 's', cell_id: id }
	mut snapshot := first.config_options(c)
	mut value := snapshot[0]
	if mut value is map[string]json2.Any {
		value['name'] = 'Changed by snapshot owner'
	}
	assert cfg_field_string(second.config_options(c)[0], 'name') or { '' } == 'Enabled'
	c.replace_config_options(id, parse_config_options(cfg_test_json('[{"id":"enabled","name":"Updated","type":"boolean","currentValue":true}]')) or { panic(err) }) or { panic(err) }
	assert cfg_field_string(first.config_options(c)[0], 'name') or { '' } == 'Updated'
	assert cfg_field_string(second.config_options(c)[0], 'name') or { '' } == 'Updated'
}
