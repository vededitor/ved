// SPDX-License-Identifier: GPL-3.0-or-later
module agentthread

// Explicit sibling fixtures: these answers stand in for SettingsStore,
// pattern_extraction and sandboxing. The production missing adapter errors.
struct PermissionFixture implements IClone {
	shell      bool           = true
	mode       PermissionMode = .confirm
	reason     string         = 'settings deny'
	pipeline   []string
	covered    bool
	persistent bool
	hosts      []string
	expect_mcp bool
}

fn (fixture &PermissionFixture) clone() PermissionFixture {
	return PermissionFixture{ shell: fixture.shell, mode: fixture.mode, reason: fixture.reason.clone(), pipeline: fixture.pipeline.clone(), covered: fixture.covered, persistent: fixture.persistent, hosts: fixture.hosts.clone(), expect_mcp: fixture.expect_mcp }
}

fn (fixture PermissionFixture) system_shell_supports_posix_chaining() !bool { return fixture.shell }

fn (fixture PermissionFixture) all_terminal_patterns(value string) ![]string {
	_ = value
	return fixture.pipeline.clone()
}

fn (_ PermissionFixture) extract_permission_pattern(kind PermissionPatternKind, value string) !ExtractedPermissionPattern {
	_ = kind
	if value == 'unmatched' { return ExtractedPermissionPattern{} }
	command := value.split(' ')[0]
	return ExtractedPermissionPattern{ pattern: '^${command}', display: command.clone() }
}

fn (fixture PermissionFixture) decide_permission(check PermissionCheck) !PermissionDecision {
	if fixture.expect_mcp {
		assert check.tool_name == 'server.tool'
		assert check.input_values == ['']
	}
	return PermissionDecision{ mode: fixture.mode, reason: fixture.reason.clone() }
}

fn (fixture PermissionFixture) sandbox_covered(request SandboxRequest, grants SandboxGrantSnapshot) !bool {
	_ = request
	_ = grants
	return fixture.covered
}

fn (_ PermissionFixture) effective_sandbox(request SandboxRequest, grants SandboxGrantSnapshot) !SandboxRequest {
	mut hosts := request.network_hosts.clone()
	mut paths := []SandboxWritePath{}
	for path in request.write_paths { paths << path.clone() }
	for prior in grants.requests {
		hosts << prior.network_hosts
		for path in prior.write_paths { paths << path.clone() }
	}
	return SandboxRequest{ network: .hosts, network_hosts: hosts, write_paths: paths, unsandboxed: grants.fallback_granted || grants.unsandboxed_granted || request.unsandboxed }
}

fn (fixture PermissionFixture) persistent_unsandboxed() !bool { return fixture.persistent }

fn (fixture PermissionFixture) sandbox_network_hosts() ![]string { return fixture.hosts.clone() }

fn (_ PermissionFixture) parse_permission_host(value string) !ParsedPermissionHost {
	if value == 'bad[' { return ParsedPermissionHost{} }
	return ParsedPermissionHost{ pattern: value }
}

fn (_ PermissionFixture) insert_permission_host(patterns []string, value string) ![]string {
	mut result := []string{}
	for pattern in patterns {
		if pattern == value { return patterns.clone() }
		if pattern.starts_with('*.') && value.ends_with(pattern[1..]) { return patterns.clone() }
		if value.starts_with('*.') && pattern.ends_with(value[1..]) { continue }
		result << pattern.clone()
	}
	result << value
	return result
}

fn permission_fixture_stream(mut runtime PermissionRuntime, fs bool, subagent bool) !ToolCallEventStream {
	cell := runtime.register_grants(SandboxGrantSnapshot{})
	runtime.register_weak_thread('owner', subagent)
	return new_tool_call_event_stream(mut runtime, PermissionStreamConfig{ tool_use_id: 'raw', tool_call_id: '4:raw', event_stream_id: 9, grants_id: cell, filesystem_available: fs, weak_thread_id: 'owner' })
}

fn test_permission_scope_labels_and_missing_adapter_is_not_allow() {
	missing := MissingPermissionDependencies{}
	symlink := symlink_target_permission_context('terminal', ['/escape'])
	options := symlink.build_permission_options(missing) or { panic(err) }
	assert options.kind == .flat && options.flat[0].name == 'Yes' && options.flat[1].name == 'No'
	skills := new_tool_permission_context('terminal', ['command']).for_agent_skills()
	choices := skills.build_permission_options(missing) or { panic(err) }
	assert choices.flat[0].name == 'Allow' && choices.flat[1].name == 'Deny'
	terminal := new_tool_permission_context('terminal', ['cargo build'])
	if _ := terminal.build_permission_options(missing) {
		assert false
	} else {
		assert err.msg().contains('missing ShellKind')
	}
}

fn test_terminal_pipeline_exposes_individually_selectable_patterns() {
	context := new_tool_permission_context('terminal', ['cargo build | sort'])
	options := context.build_permission_options(PermissionFixture{ pipeline: ['^cargo', '^sort'] }) or { panic(err) }
	assert options.kind == .dropdown_with_patterns
	assert options.patterns == ['^cargo', '^sort'] && options.choices.len == 2
	assert options.choices[0].allow.option_id == 'always_allow:terminal'
}

fn test_unsupported_shell_hides_always_options() {
	context := new_tool_permission_context('terminal', ['cargo build'])
	options := context.build_permission_options(PermissionFixture{ shell: false }) or { panic(err) }
	assert options.kind == .dropdown && options.choices.len == 1
	assert options.choices[0].allow.option_id == 'allow'
}

fn test_multiple_inputs_require_identical_patterns_and_keep_first_display() {
	context := new_tool_permission_context('write_file', ['same first', 'same second'])
	options := context.build_permission_options(PermissionFixture{}) or { panic(err) }
	assert options.choices.len == 3 && options.choices[1].sub_patterns == ['^same']
	other := new_tool_permission_context('write_file', ['same first', 'other second'])
	other_options := other.build_permission_options(PermissionFixture{}) or { panic(err) }
	assert other_options.choices.len == 2
	empty := new_tool_permission_context('unknown', [])
	empty_options := empty.build_permission_options(MissingPermissionDependencies{}) or { panic(err) }
	assert empty_options.choices.len == 2
}

fn test_auto_resolution_selects_once_kinds_and_rejects_missing_options() {
	options := PermissionOptions{
		kind: .flat
		flat: [
			PermissionOption{ option_id: 'retry', kind: .reject_always },
			PermissionOption{ option_id: 'once', kind: .allow_once },
		]
	}
	outcome := auto_resolve_permission_outcome(options, true) or { panic(err) }
	assert outcome.option_id == 'once'
	if _ := auto_resolve_permission_outcome(options, false) {
		assert false
	} else {
		assert err.msg() == 'permission prompt has no auto-resolution option'
	}
}

fn test_scoped_identity_cancellation_and_dropped_watch_sender() {
	mut runtime := PermissionRuntime{}
	stream := permission_fixture_stream(mut runtime, true, false) or { panic(err) }
	assert stream.tool_use_id(runtime) or { panic(err) } == 'raw'
	assert stream.tool_call_id(runtime) or { panic(err) } == '4:raw'
	cancel := stream.cancelled_by_user(runtime) or { panic(err) }
	assert !cancel.ready(runtime)
	runtime.drop_cancellation_sender(stream) or { panic(err) }
	assert !cancel.ready(runtime)
	other := permission_fixture_stream(mut runtime, true, false) or { panic(err) }
	runtime.set_cancelled(other, true) or { panic(err) }
	assert other.was_cancelled_by_user(runtime)
	assert !stream.was_cancelled_by_user(runtime)
}

fn test_already_allowed_and_denied_settings_never_prompt() {
	mut runtime := PermissionRuntime{}
	stream := permission_fixture_stream(mut runtime, true, false) or { panic(err) }
	context := new_tool_permission_context('custom', [])
	allowed := stream.authorize(mut runtime, 'run', context, PermissionFixture{ mode: .allow }) or { panic(err) }
	assert (runtime.poll(allowed) or { panic(err) }).done
	denied := stream.authorize(mut runtime, 'run', context, PermissionFixture{ mode: .deny }) or { panic(err) }
	assert (runtime.poll(denied) or { panic(err) }).failure or { '' } == 'settings deny'
	assert runtime.take_events().len == 0
}

fn test_mcp_gate_uses_tool_id_and_single_empty_input() {
	mut runtime := PermissionRuntime{}
	stream := permission_fixture_stream(mut runtime, true, false) or { panic(err) }
	task := stream.authorize_third_party_tool(mut runtime, 'MCP', 'server.tool', 'Read', PermissionFixture{ expect_mcp: true }) or { panic(err) }
	events := runtime.take_events()
	assert events.len == 1 && events[0].options.choices[0].allow.option_id == 'always_allow_mcp:server.tool'
	assert runtime.has_settings_subscription(task)
}

fn test_settings_change_auto_dismisses_same_prompt_and_releases_receiver() {
	mut runtime := PermissionRuntime{}
	stream := permission_fixture_stream(mut runtime, true, false) or { panic(err) }
	context := new_tool_permission_context('custom', [])
	task := stream.authorize(mut runtime, 'run', context, PermissionFixture{}) or { panic(err) }
	assert !((runtime.poll(task) or { panic(err) }).done)
	runtime.take_events()
	runtime.notify_settings_changed()
	runtime.advance(task, PermissionFixture{ mode: .allow }) or { panic(err) }
	assert (runtime.poll(task) or { panic(err) }).done
	assert !runtime.has_settings_subscription(task)
	events := runtime.take_events()
	assert events.len == 1 && events[0].kind == .resolve_authorization
	assert (events[0].outcome or { panic('outcome') }).option_id == 'allow'
	if _ := runtime.respond(task, SelectedPermissionOutcome{ option_id: 'deny' }) {
		assert false
	} else {
		assert err.msg().contains('closed')
	}
}

fn test_response_wins_settings_race_and_persists_denial() {
	mut runtime := PermissionRuntime{}
	stream := permission_fixture_stream(mut runtime, true, false) or { panic(err) }
	context := new_tool_permission_context('custom', [])
	task := stream.authorize(mut runtime, 'run', context, PermissionFixture{}) or { panic(err) }
	runtime.notify_settings_changed()
	runtime.respond(task, SelectedPermissionOutcome{ option_id: 'always_deny:custom', kind: .reject_always }) or { panic(err) }
	runtime.advance(task, PermissionFixture{ mode: .allow }) or { panic(err) }
	assert (runtime.poll(task) or { panic(err) }).failure or { '' } == 'Permission to run tool denied by user'
	effects := runtime.take_effects()
	assert effects.len == 1 && effects[0].settings[0].mode == .deny
	assert runtime.take_events().len == 1 // Original prompt; no synthetic resolution.
}

fn test_always_prompt_ignores_settings_changes() {
	mut runtime := PermissionRuntime{}
	stream := permission_fixture_stream(mut runtime, false, false) or { panic(err) }
	context := symlink_target_permission_context('terminal', ['/escape'])
	task := stream.authorize_always_prompt(mut runtime, 'escape', context, MissingPermissionDependencies{}) or { panic(err) }
	runtime.notify_settings_changed()
	runtime.advance(task, PermissionFixture{ mode: .allow }) or { panic(err) }
	assert !(runtime.poll(task) or { panic(err) }).done && !runtime.has_settings_subscription(task)
	runtime.respond(task, SelectedPermissionOutcome{ option_id: 'allow' }) or { panic(err) }
	runtime.advance(task, MissingPermissionDependencies{}) or { panic(err) }
	assert (runtime.poll(task) or { panic(err) }).done
}

fn test_follow_up_interrupt_precedes_permission_persistence() {
	mut runtime := PermissionRuntime{}
	stream := permission_fixture_stream(mut runtime, true, false) or { panic(err) }
	context := new_tool_permission_context('custom', [])
	task := stream.authorize(mut runtime, 'run', context, PermissionFixture{}) or { panic(err) }
	runtime.respond(task, SelectedPermissionOutcome{ option_id: follow_up_permission_denied_option_id }) or { panic(err) }
	runtime.advance(task, PermissionFixture{}) or { panic(err) }
	assert (runtime.poll(task) or { panic(err) }).failure or { '' } == tool_call_interrupted_by_follow_up_message
	assert runtime.take_effects().len == 0
}

fn test_closed_prompt_channel_errors_and_abandon_drops_subscription() {
	mut runtime := PermissionRuntime{}
	stream := permission_fixture_stream(mut runtime, true, false) or { panic(err) }
	context := new_tool_permission_context('custom', [])
	task := stream.authorize(mut runtime, 'run', context, PermissionFixture{}) or { panic(err) }
	runtime.close_response_channel(task) or { panic(err) }
	runtime.advance(task, PermissionFixture{}) or { panic(err) }
	assert (runtime.poll(task) or { panic(err) }).failure or { '' } == 'authorization channel closed'
	second := stream.authorize(mut runtime, 'run', context, PermissionFixture{}) or { panic(err) }
	runtime.abandon(second) or { panic(err) }
	assert !runtime.has_settings_subscription(second)
	assert (runtime.poll(second) or { panic(err) }).abandoned
}

fn test_dropped_event_receiver_logs_real_send_failure() {
	mut runtime := PermissionRuntime{}
	stream := permission_fixture_stream(mut runtime, true, false) or { panic(err) }
	runtime.close_event_sender(stream) or { panic(err) }
	task := stream.prompt_for_decision(mut runtime, none, none, []) or { panic(err) }
	assert (runtime.poll(task) or { panic(err) }).failure or { '' } == 'Failed to send tool call decision prompt: event channel closed'
	assert runtime.take_effects().len == 1 && runtime.take_events().len == 0
}

fn test_pattern_persistence_preserves_order_and_mcp_defaults() {
	mut runtime := PermissionRuntime{}
	stream := permission_fixture_stream(mut runtime, true, false) or { panic(err) }
	stream.persist_permission_outcome(mut runtime, SelectedPermissionOutcome{
		option_id: 'always_allow:terminal'
		params:    [
			'^cargo',
			'^git',
		]
	}) or { panic(err) }
	stream.persist_permission_outcome(mut runtime, SelectedPermissionOutcome{ option_id: 'always_allow_mcp:server.tool' }) or { panic(err) }
	effects := runtime.take_effects()
	assert effects.len == 2 && effects[0].settings.len == 2
	assert effects[0].settings[1].pattern == '^git' && effects[0].settings[0].kind == .tool_allow_pattern
	assert effects[1].settings[0].kind == .tool_default && effects[1].settings[0].tool == 'server.tool'
}

fn test_action_decision_preserves_optional_empty_title_and_arbitrary_id() {
	mut runtime := PermissionRuntime{}
	stream := permission_fixture_stream(mut runtime, true, false) or { panic(err) }
	task := stream.prompt_for_decision(mut runtime, '', '', [PermissionOption{ option_id: 'save' }]) or { panic(err) }
	events := runtime.take_events()
	assert events[0].action_choice && (events[0].update.title or { panic('title') }) == ''
	assert events[0].update.content or { panic('content') } == ['']
	runtime.respond(task, SelectedPermissionOutcome{ option_id: 'discard' }) or { panic(err) }
	runtime.advance(task, MissingPermissionDependencies{}) or { panic(err) }
	assert (runtime.poll(task) or { panic(err) }).option_id or { '' } == 'discard'
}

fn test_elicitation_transports_response_and_closed_channel_is_distinct() {
	mut runtime := PermissionRuntime{}
	stream := permission_fixture_stream(mut runtime, true, false) or { panic(err) }
	task := stream.request_elicitation(mut runtime, 'input', '{"type":"object"}') or { panic(err) }
	events := runtime.take_events()
	assert events[0].schema_json == '{"type":"object"}' && events[0].tool_call_id == '4:raw'
	runtime.respond_elicitation(task, '{"action":"accept","content":{"n":18446744073709551615}}') or { panic(err) }
	runtime.advance(task, MissingPermissionDependencies{}) or { panic(err) }
	assert (runtime.poll(task) or { panic(err) }).elicitation_json or { '' } == '{"action":"accept","content":{"n":18446744073709551615}}'
	other := stream.request_elicitation(mut runtime, 'input', '{}') or { panic(err) }
	runtime.close_response_channel(other) or { panic(err) }
	runtime.advance(other, MissingPermissionDependencies{}) or { panic(err) }
	assert (runtime.poll(other) or { panic(err) }).failure or { '' } == 'elicitation channel closed'
}

fn test_sandbox_precovered_request_does_not_prompt() {
	mut runtime := PermissionRuntime{}
	stream := permission_fixture_stream(mut runtime, true, false) or { panic(err) }
	task := stream.authorize_sandbox(mut runtime, SandboxRequest{}, 'reason', PermissionFixture{ covered: true }) or { panic(err) }
	assert (runtime.poll(task) or { panic(err) }).done && runtime.take_events().len == 0
}

fn test_sandbox_thread_grant_is_shared_and_retains_vetted_path() {
	mut runtime := PermissionRuntime{}
	stream := permission_fixture_stream(mut runtime, true, true) or { panic(err) }
	state := runtime.permission_stream(stream) or { panic(err) }
	sibling := new_tool_call_event_stream(mut runtime, PermissionStreamConfig{ tool_call_id: '4:other', grants_id: state.config.grants_id }) or { panic(err) }
	request := SandboxRequest{ unsandboxed: true, network: .hosts, network_hosts: ['example.com'], write_paths: [SandboxWritePath{ requested: '/link', resolved: '/safe/target' }] }
	task := stream.authorize_sandbox(mut runtime, request.clone(), 'needed', PermissionFixture{}) or { panic(err) }
	events := runtime.take_events()
	assert events[0].options.flat[1].name == 'Allow for this subagent'
	assert events[0].update.title == none && (events[0].update.details or { panic('details') }).command == none
	runtime.respond(task, SelectedPermissionOutcome{ option_id: 'allow_thread' }) or { panic(err) }
	runtime.advance(task, PermissionFixture{}) or { panic(err) }
	assert sibling.unsandboxed_granted_for_thread(runtime)
	grants := runtime.grant_snapshot(state.config.grants_id) or { panic(err) }
	assert grants.requests[0].write_paths[0].resolved == '/safe/target'
	assert runtime.take_effects()[0].kind == .notify_thread
	effective := sibling.effective_sandbox_request(runtime, SandboxRequest{}, PermissionFixture{}) or { panic(err) }
	assert effective.write_paths[0].resolved == '/safe/target' && effective.unsandboxed
}

fn test_dead_weak_thread_grant_does_not_resurrect_or_notify() {
	mut runtime := PermissionRuntime{}
	stream := permission_fixture_stream(mut runtime, true, true) or { panic(err) }
	runtime.drop_weak_thread('owner')
	assert !stream.is_subagent(runtime)
	stream.handle_sandbox_permission_outcome(mut runtime, SelectedPermissionOutcome{ option_id: 'allow_thread' }, SandboxRequest{}, PermissionFixture{}) or { panic(err) }
	assert runtime.take_effects().len == 0
}

fn test_sandbox_settings_change_auto_allows_and_releases_observer() {
	mut runtime := PermissionRuntime{}
	stream := permission_fixture_stream(mut runtime, true, false) or { panic(err) }
	task := stream.authorize_sandbox(mut runtime, SandboxRequest{ network: .any_host }, 'reason', PermissionFixture{}) or { panic(err) }
	runtime.take_events()
	runtime.notify_settings_changed()
	runtime.advance(task, PermissionFixture{ covered: true }) or { panic(err) }
	assert (runtime.poll(task) or { panic(err) }).done && !runtime.has_settings_subscription(task)
	assert runtime.take_events()[0].kind == .resolve_authorization
}

fn test_persistent_network_patterns_prune_subsumed_and_keep_unparsable() {
	mut runtime := PermissionRuntime{}
	stream := permission_fixture_stream(mut runtime, true, false) or { panic(err) }
	stream.persist_sandbox_always_permission(mut runtime, SandboxRequest{ network: .hosts, network_hosts: ['*.github.com'], allow_fs_write_all: true, unsandboxed: true, write_paths: [SandboxWritePath{ requested: '/link', resolved: '/canonical' }] }, PermissionFixture{
		hosts: [
			'api.github.com',
			'bad[',
		]
	}) or { panic(err) }
	effects := runtime.take_effects()
	assert effects.len == 1 && effects[0].settings.len == 4
	assert effects[0].settings[0].hosts == ['bad[', '*.github.com']
	assert effects[0].settings[3].path.requested == '/link' && effects[0].settings[3].path.resolved == '/canonical'
}

fn test_missing_filesystem_logs_sandbox_persistence_failure_without_denial() {
	mut runtime := PermissionRuntime{}
	stream := permission_fixture_stream(mut runtime, false, false) or { panic(err) }
	stream.handle_sandbox_permission_outcome(mut runtime, SelectedPermissionOutcome{ option_id: 'allow_always' }, SandboxRequest{}, MissingPermissionDependencies{}) or { panic(err) }
	effects := runtime.take_effects()
	assert effects.len == 1 && effects[0].kind == .log_error
	assert effects[0].message.contains('no filesystem available')
}

fn test_fallback_retry_keybinding_and_title_preservation() {
	mut runtime := PermissionRuntime{}
	stream := permission_fixture_stream(mut runtime, true, true) or { panic(err) }
	task := stream.authorize_sandbox_fallback(mut runtime, 'cargo test', 'bwrap failed', 'sandbox', 2) or { panic(err) }
	events := runtime.take_events()
	assert events[0].action_choice && events[0].options.flat[0].name == 'Retry (attempt 2)'
	assert events[0].options.flat[0].kind == .reject_always && events[0].options.flat[1].kind == .allow_once
	assert events[0].update.title == none
	assert (events[0].update.details or { panic('details') }).command or { '' } == 'cargo test'
	runtime.respond(task, SelectedPermissionOutcome{ option_id: 'retry' }) or { panic(err) }
	runtime.advance(task, MissingPermissionDependencies{}) or { panic(err) }
	assert (runtime.poll(task) or { panic(err) }).fallback_decision or { panic('decision') } == .retry
}

fn test_fallback_always_records_thread_grant_and_persists_setting() {
	mut runtime := PermissionRuntime{}
	stream := permission_fixture_stream(mut runtime, true, false) or { panic(err) }
	task := stream.authorize_sandbox_fallback(mut runtime, none, 'failure', none, 0) or { panic(err) }
	runtime.respond(task, SelectedPermissionOutcome{ option_id: 'allow_always' }) or { panic(err) }
	runtime.advance(task, MissingPermissionDependencies{}) or { panic(err) }
	assert stream.sandbox_fallback_granted_for_thread(runtime)
	assert stream.unsandboxed_access_granted(runtime, MissingPermissionDependencies{}) or { panic(err) }
	effects := runtime.take_effects()
	assert effects.len == 2 && effects[0].kind == .notify_thread && effects[1].settings[0].kind == .unsandboxed
	assert (runtime.poll(task) or { panic(err) }).fallback_decision or { panic('decision') } == .run_unsandboxed
}

fn test_unknown_permission_is_denied_and_persistent_unsandboxed_checked() {
	mut runtime := PermissionRuntime{}
	stream := permission_fixture_stream(mut runtime, true, false) or { panic(err) }
	if _ := stream.persist_permission_outcome(mut runtime, SelectedPermissionOutcome{ option_id: 'unknown' }) {
		assert false
	} else {
		assert err.msg() == 'Permission to run tool denied by user'
	}
	assert stream.unsandboxed_access_granted(runtime, PermissionFixture{ persistent: true }) or { panic(err) }
}

fn test_reopening_saved_thread_id_cannot_resurrect_old_weak_stream() {
	mut runtime := PermissionRuntime{}
	old := permission_fixture_stream(mut runtime, true, true) or { panic(err) }
	old.persist_thread_grants(mut runtime) or { panic(err) }
	runtime.drop_weak_thread('owner')
	runtime.register_weak_thread('owner', true)
	assert !old.is_subagent(runtime)
	old.persist_thread_grants(mut runtime) or { panic(err) }
	assert runtime.take_effects().len == 0
	fresh := permission_fixture_stream(mut runtime, true, true) or { panic(err) }
	assert fresh.is_subagent(runtime)
	fresh.persist_thread_grants(mut runtime) or { panic(err) }
	assert runtime.take_effects().len == 1
}

fn test_tool_update_fn_once_and_diff_use_scoped_identity() {
	mut runtime := PermissionRuntime{}
	stream := permission_fixture_stream(mut runtime, true, false) or { panic(err) }
	stream.update_fields(mut runtime, fn (original PermissionToolCallUpdate) PermissionToolCallUpdate {
		mut update := original.clone()
		assert update.id == '4:raw'
		update.title = 'progress'
		return update
	}) or { panic(err) }
	stream.update_diff(mut runtime, 42) or { panic(err) }
	events := runtime.take_events()
	assert events.len == 2 && (events[0].update.title or { '' }) == 'progress'
	assert events[1].tool_call_id == '4:raw' && events[1].diff_entity_id == 42
}
