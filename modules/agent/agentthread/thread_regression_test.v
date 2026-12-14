module agentthread

import os

fn regression_model() LanguageModel {
	return LanguageModel{ provider: 'test', id: 'model', name: 'Model', telemetry_id: 'test-model', supports_images: true, supports_thinking: true, supported_speeds: ['fast'], max_tokens: 200000, max_input_tokens: 200000, max_total_tokens: 200000, max_output_tokens: 20000 }
}

fn regression_context() ThreadRuntime {
	model := regression_model()
	return ThreadRuntime{
		settings:                    AgentSettings{
			auto_generate_thread_titles: false
			profiles:                    {
				'write':   Profile{
					id:                 'write'
					unmodified_default: true
					tools:              {
						'read':      true
						'terminal':  true
						'long tool': true
					}
				}
				'ask':     Profile{ id: 'ask', unmodified_default: true }
				'minimal': Profile{ id: 'minimal', unmodified_default: true }
			}
		}
		project:                     ProjectState{ id: 7, context_id: 8, user_store_id: 9, action_log_id: 10, context_server_registry_id: 11, templates_id: 12, snapshot_ready: true }
		models:                      [model.clone()]
		default_model:               model.clone()
		authenticated_default_model: model
		prompt_dependencies:         RenderedPromptDependencies{ rendered: 'system' }
		tool_dependencies:           JsonToolDependencies{}
		now_ms:                      1234
		local_date:                  '2026-01-02'
	}
}

fn regression_user(id string, text string) Message {
	return Message{ kind: .user, user: UserMessage{ id: id, content: [UserMessageContent{ kind: .text, text: text }] } }
}

fn regression_agent(text string) Message {
	return Message{ kind: .agent, agent: AgentMessage{ content: [AgentMessageContent{ kind: .text, text: text }] } }
}

fn test_provider_names_ascii_sanitization_and_limit() {
	assert provider_compatible_tool_name('é😀 /A-9_b') == '____A-9_b'
	assert provider_compatible_tool_name('') == 'tool'
	assert provider_compatible_tool_name('x'.repeat(80)).len == 64
	assert provider_compatible_tool_name('é'.repeat(70)) == '_'.repeat(64)
}

fn test_message_request_context_order_and_legacy_rule_closing_tag() {
	message := UserMessage{
		id:      'u'
		content: [
			UserMessageContent{ kind: .mention, uri: MentionUri{ kind: .rule, uri: 'rule://id', link: '[r](rule://id)' }, text: 'obey' },
			UserMessageContent{ kind: .mention, uri: MentionUri{ kind: .file, abs_path: '/x/a.rs', link: '[f](file:///x/a.rs)' }, text: 'fn f() {}' },
			UserMessageContent{ kind: .mention, uri: MentionUri{ kind: .skill, name: 'skill', source: 'project', link: '[s](skill://s)' }, text: 'instructions' },
		]
	}
	request := message.to_request()
	assert request.content.len == 8
	assert request.content[0].text == '[r](rule://id)'
	assert request.content[3].text.starts_with('<context>')
	assert request.content[4].text.starts_with('<files>')
	assert request.content[5].text.contains('</user_rules>')
	assert request.content[6].text.contains('Skill: skill (project)')
	assert request.content.last().text == '</context>'
}

fn test_codeblock_tag_uses_one_based_range() {
	assert codeblock_tag('/x/file.rs', LineRange{ start: 3, end: 7 }) == 'rs /x/file.rs:4-8'
	assert codeblock_tag('Untitled', LineRange{ start: 0, end: 0 }) == 'Untitled:1'
}

fn test_agent_request_filters_unfinished_tools_and_fills_empty_result() {
	message := AgentMessage{
		content:      [
			AgentMessageContent{ kind: .tool_use, tool_use: ToolUse{ id: 'complete', name: 'read' } },
			AgentMessageContent{ kind: .tool_use, tool_use: ToolUse{ id: 'unfinished', name: 'read' } },
		]
		tool_results: [ToolResult{ tool_use_id: 'complete', tool_name: 'read', content: [ToolResultPart{ kind: .text }] }]
	}
	requests := message.to_request()
	assert requests.len == 2
	assert requests[0].content.len == 1
	assert requests[0].content[0].tool_use.id == 'complete'
	assert requests[1].content[0].tool_result.content[0].text == '<Tool returned an empty string>'
}

fn test_markdown_preserves_thinking_redaction_and_debug_output() {
	message := AgentMessage{
		content:      [
			AgentMessageContent{ kind: .thinking, text: 'reason' },
			AgentMessageContent{ kind: .redacted_thinking, text: 'encrypted' },
		]
		tool_results: [ToolResult{ tool_use_id: 'x', tool_name: 'read', is_error: true, content: [ToolResultPart{ kind: .text, text: 'failed' }], output_json: '{"id":18446744073709551615}' }]
	}
	text := message.to_markdown()
	assert text.contains('<think>reason</think>')
	assert text.contains('<redacted_thinking />')
	assert text.contains('**ERROR:**')
	assert text.contains('18446744073709551615')
}

fn test_compaction_history_keeps_recent_user_context_and_excludes_old_agent() {
	messages := [regression_user('u1', 'old user'), regression_agent('old answer'),
		Message{ kind: .compaction, compaction: CompactionInfo{ summary: 'summary' } },
		regression_user('u2', 'new prompt')]
	mut requests := []RequestMessage{}
	extend_request_history_until(messages, mut requests, messages.len)
	assert requests.len == 3
	assert requests[0].content[0].text == 'old user'
	assert requests[1].content[0].text.ends_with('summary')
	assert requests[2].content[0].text == 'new prompt'
}

fn test_native_compaction_does_not_retain_pre_compaction_user_messages() {
	messages := [regression_user('u', 'old'),
		Message{ kind: .compaction, compaction: CompactionInfo{ kind: .provider_native, provider: 'p', items: ['{}'] } },
		regression_agent('new')]
	mut requests := []RequestMessage{}
	extend_request_history_until(messages, mut requests, messages.len)
	assert requests.len == 1
	assert requests[0].content[0].text == 'new'
}

fn test_utf8_budget_never_splits_multibyte_character() {
	mut budget := ByteBudget{ value: 4 }
	assert take_text_within_byte_budget('a😀b', mut budget) or { panic('missing text') } == 'a'
	assert budget.value == 0
	request := RequestMessage{
		content: [RequestContent{ kind: .text, text: 'abc' },
			RequestContent{ kind: .image, image: ModelImage{ source: '123456789', byte_count: 9 } },
			RequestContent{ kind: .text, text: 'later' }]
	}
	truncated := truncate_user_message_to_byte_budget(&request, 10) or { panic('missing request') }
	assert truncated.content.len == 1
}

fn test_retained_user_budget_uses_newest_messages_and_partial_oldest() {
	messages := [regression_user('u1', 'a'.repeat(50000)), regression_user('u2', 'b'.repeat(50000))]
	retained := retained_user_request_messages_before(messages, messages.len)
	assert retained.len == 2
	assert retained[0].content[0].text.len == 30000
	assert retained[1].content[0].text.len == 50000
}

fn test_compaction_capacity_and_threshold_boundaries() {
	assert compaction_input_capacity(100, 120, 30) == 90
	assert compaction_input_capacity(100, none, 30) == 100
	assert compaction_input_capacity(100, 20, 30) == 0
	assert auto_compact_threshold_token_count(AutoCompactThreshold{ percentage: 0.333 }, 10) == 4
	assert auto_compact_threshold_token_count(AutoCompactThreshold{ kind: .tokens_remaining, tokens: 20 }, 100) == 81
	assert auto_compact_threshold_token_count(AutoCompactThreshold{ kind: .tokens_used, tokens: 123 }, 100) == 123
}

fn test_context_usage_rebuild_respects_last_compaction() {
	messages := [regression_user('u1', 'old'),
		Message{ kind: .compaction, compaction: CompactionInfo{ summary: 'summary' } },
		regression_user('u2', 'new')]
	assert context_usage_from_history(messages, {
		'u1': TokenUsage{ input_tokens: 42 }
	}) == none
	usage := context_usage_from_history(messages, {
		'u1': TokenUsage{ input_tokens: 42 }
		'u2': TokenUsage{ input_tokens: 17 }
	}) or { panic('missing usage') }
	assert usage.input_tokens == 17
}

fn test_subagent_partial_output_keeps_last_three_nonempty_text_messages() {
	messages := [regression_user('before', 'before'), regression_agent('ignore'),
		regression_user('current', 'current'), regression_agent('one'), regression_agent('two'),
		regression_agent('three')]
	pending := AgentMessage{
		content: [
			AgentMessageContent{ kind: .thinking, text: 'hidden' },
			AgentMessageContent{ kind: .text, text: 'four' },
		]
	}
	assert subagent_partial_output_from_messages(messages, pending) == 'two\n\nthree\n\nfour'
	huge := AgentMessage{ content: [AgentMessageContent{ kind: .text, text: 'é'.repeat(5000) }] }
	assert subagent_partial_output_from_messages([regression_user('u', 'u')], huge).runes().len == 4096
}

fn test_retry_strategy_counts_and_provider_delay() {
	error_value := CompletionError{ kind: .provider_rejection, transient: true, retry_after_ms: 987 }
	strategy := retry_strategy_for(&error_value) or { panic('missing retry') }
	assert strategy.delay_after(&error_value, 0) == none
	assert strategy.delay_after(&error_value, 1) or { 0 } == 987
	assert strategy.delay_after(&error_value, 5) == none
	assert retry_strategy_for(&CompletionError{ kind: .no_api_key }) == none
	assert retry_strategy_for(&CompletionError{ kind: .provider_rejection, transient: false }) == none
	assert (retry_strategy_for(&CompletionError{ kind: .http_send }) or { panic('missing') }).max_attempts() == 3
}

fn test_compaction_cancellation_event_precedes_stop() {
	mut cx := regression_context()
	stream := new_thread_event_stream(mut cx)
	stream.send_context_compaction('compaction', .in_progress, mut cx)
	stream.send_canceled(mut cx)
	events := stream.take_events(mut cx)
	assert events.len == 3
	assert events[1].kind == .context_compaction_update
	assert events[1].compaction_status or { CompactionStatus.in_progress } == .canceled
	assert events[2].kind == .stop
	assert events[2].stop_reason == .cancelled
	stream.resolve_tool_call_authorization('0:call', SelectedPermissionOutcome{ option_id: 'allow_always', kind: .allow_always, params: ['git status'] }, mut cx)
	resolved := stream.take_events(mut cx)
	outcome := resolved[0].outcome or { panic('missing structured outcome') }
	assert outcome.option_id == 'allow_always'
	assert outcome.params or { []string{} } == ['git status']
}

fn test_sandbox_terminal_directory_identity_survives_reads_and_recreation() {
	mut cx := regression_context()
	mut session := new_thread(regression_model(), mut cx)
	first := session.sandboxed_terminal_temp_dir(mut cx) or { panic(err) }
	assert session.sandboxed_terminal_temp_dir(mut cx) or { panic(err) } == first
	os.rmdir(first.clone()) or { panic(err) }
	assert session.sandboxed_terminal_temp_dir(mut cx) or { panic(err) } == first
	assert os.is_dir(first.clone())
	os.rmdir(first) or { panic(err) }
}

fn test_new_and_subagent_constructor_inherit_all_mutable_settings() {
	mut cx := regression_context()
	mut parent := new_thread(regression_model(), mut cx)
	parent.speed_value = 'fast'
	parent.thinking_enabled_value = true
	parent.thinking_effort_value = 'high'
	parent.summarization_model_value = regression_model()
	parent.profile_id = 'ask'
	parent.profile_downgraded_for_restricted_workspace = true
	child := new_subagent(&parent, none, mut cx)
	assert child.depth() == 1
	assert child.parent_thread_id() or { '' } == parent.thread_id
	assert child.speed() or { '' } == 'fast'
	assert child.thinking_enabled()
	assert child.thinking_effort() or { '' } == 'high'
	assert child.summarization_model() != none
	assert child.profile() == 'ask'
	assert child.profile_was_downgraded()
	assert child.project() == parent.project()
	assert child.action_log() != parent.action_log()
	assert child.sandbox_grants_id != parent.sandbox_grants_id
}

fn test_restricted_profile_downgrades_only_unmodified_defaults() {
	mut cx := regression_context()
	cx.project.restricted = true
	first := new_thread(regression_model(), mut cx)
	assert first.profile() == 'minimal'
	assert first.profile_was_downgraded()
	cx.settings.profiles['minimal'] = Profile{ id: 'minimal', unmodified_default: false }
	second := new_thread(regression_model(), mut cx)
	assert second.profile() == 'write'
}

fn test_explicit_reselect_clears_profile_warning_without_other_change() {
	mut cx := regression_context()
	mut session := new_thread(regression_model(), mut cx)
	session.profile_downgraded_for_restricted_workspace = true
	session.set_profile('write', mut cx)
	assert !session.profile_was_downgraded()
}

fn test_per_field_usage_maxima_count_each_request_once() {
	mut cx := regression_context()
	mut session := new_thread(regression_model(), mut cx)
	session.upsert_user_message('u', [user_message_content_from_str('prompt')], mut cx)
	session.update_token_usage(TokenUsage{ input_tokens: 10, output_tokens: 4, cache_read_input_tokens: 20 }, mut cx)
	session.update_token_usage(TokenUsage{ input_tokens: 9, output_tokens: 7, cache_read_input_tokens: 18 }, mut cx)
	assert session.cumulative_token_usage() == TokenUsage{ input_tokens: 10, output_tokens: 7, cache_read_input_tokens: 20 }
	session.current_request_token_usage = TokenUsage{}
	session.update_token_usage(TokenUsage{ input_tokens: 3, output_tokens: 2 }, mut cx)
	assert session.cumulative_token_usage().input_tokens == 13
	assert session.cumulative_token_usage().output_tokens == 9
}

fn test_token_overflow_updates_usage_without_inflating_cumulative() {
	mut cx := regression_context()
	mut session := new_thread(regression_model(), mut cx)
	session.upsert_user_message('u', [user_message_content_from_str('prompt')], mut cx)
	session.mark_token_limit_exceeded(300000, mut cx)
	assert (session.latest_token_usage() or { panic('missing') }).input_tokens == 300000
	assert session.cumulative_token_usage().input_tokens == 0
}

fn test_streaming_save_revision_detects_replaced_history() {
	mut cx := regression_context()
	mut session := new_thread(regression_model(), mut cx)
	session.upsert_user_message('u', [user_message_content_from_str('one')], mut cx)
	before := session.streaming_save_key(&cx)
	session.upsert_user_message('u', [user_message_content_from_str('two')], mut cx)
	after := session.streaming_save_key(&cx)
	assert before.message_count == after.message_count
	assert after.retained_history_revision == before.retained_history_revision + 1
}

fn test_save_waits_for_initial_snapshot_and_freezes_other_fields() {
	mut cx := regression_context()
	cx.project.snapshot_ready = false
	mut session := new_thread(regression_model(), mut cx)
	session.set_title('before', mut cx)
	task := session.to_db(mut cx)
	assert !task.done
	session.set_title('after', mut cx)
	session.complete_project_telemetry_snapshot(session.initial_snapshot_task, ['snapshot'], mut cx) or { panic(err) }
	saved := session.poll_save(task.id, &cx) or { panic(err) }
	assert saved.done
	assert saved.snapshot.title == 'before'
	assert (saved.snapshot.initial_project_snapshot or { panic('missing') }).timestamp == cx.now_ms
}

fn test_restore_preserves_unresolved_model_and_grants_identity() {
	mut cx := regression_context()
	db := DbThread{ title: 'saved', model: DbLanguageModel{ provider: 'offline', model: 'm' }, profile: 'ask', subagent_context: SubagentContext{ parent_thread_id: 'parent', depth: 1, outcomes: [SubagentOutcome{ entry_count: 4, stop_reason: .end_turn }] }, sandbox_grants: SandboxGrantSnapshot{ fallback_granted: true }, thinking_enabled: true }
	session := thread_from_db('saved-id', &db, mut cx)
	assert session.thread_model().state == .unresolved
	assert session.model() == none
	assert session.profile() == 'ask'
	assert session.subagent_outcomes().len == 1
	assert (cx.permissions.grant_snapshot(session.sandbox_grants_id) or { panic(err) }).fallback_granted
	first_default := thread_from_db('default-one', &DbThread{}, mut cx)
	second_default := thread_from_db('default-two', &DbThread{}, mut cx)
	assert (first_default.model() or { panic('missing first default') }).id == 'model'
	assert (second_default.model() or { panic('missing second default') }).id == 'model'
}

fn test_save_defaults_patches_compose_and_subagent_writes_are_suppressed() {
	mut cx := regression_context()
	mut session := new_thread(regression_model(), mut cx)
	session.thread_only = true
	session.profile_id = 'ask'
	session.thinking_enabled_value = true
	session.save_as_defaults(mut cx)
	mut current := cx.settings.clone()
	mut count := 0
	for effect in cx.take_effects() {
		if patch := effect.settings_patch {
			apply_settings_patch(mut current, &patch)
			count++
		}
	}
	assert count == 3
	assert current.default_profile == 'ask'
	assert (current.default_model or { panic('missing') }).enable_thinking
	child := new_subagent(&session, none, mut cx)
	child.save_default_model(mut cx)
	assert !cx.take_effects().any(it.settings_patch != none)
}

fn test_enabled_tools_restriction_terminal_alias_and_server_collisions() {
	mut cx := regression_context()
	mut session := new_thread(regression_model(), mut cx)
	session.add_tool(ToolSpec{ name: 'terminal', allow_in_restricted_mode: false })
	session.add_tool(ToolSpec{ name: 'sandboxed_terminal', allow_in_restricted_mode: false })
	session.add_tool(ToolSpec{ name: 'read', allow_in_restricted_mode: true })
	cx.project.sandbox_enabled = true
	mut profile := cx.settings.profiles['write'].clone()
	profile.enable_all_context_servers = true
	cx.settings.profiles['write'] = profile
	cx.tools = [ToolSpec{ name: 'read', context_server: 'OneServer' },
		ToolSpec{ name: 'read', context_server: 'TwoServer' }]
	tools := session.enabled_tools(&cx)
	assert tools.map(it.name) == ['one_server_read', 'read', 'terminal', 'two_server_read']
	assert tools[2].registered_name == 'sandboxed_terminal'
	cx.project.restricted = true
	restricted := session.enabled_tools(&cx)
	assert !restricted.any(it.name == 'terminal')
}

fn test_request_temperature_override_and_thinking_effort_capability() {
	mut cx := regression_context()
	cx.settings.temperature_overrides = [ModelTemperature{ provider: 'test', model: 'model', temperature: 0.25 }]
	mut model := regression_model()
	model.default_temperature = 0.9
	model.disabling_thinking_by_effort = {
		'required': false
	}
	mut session := new_thread(model, mut cx)
	session.thinking_effort_value = 'required'
	request := session.build_completion_request(.user_prompt, &cx) or { panic(err) }
	assert request.temperature or { 0 } == 0.25
	assert request.thinking_enabled
}

fn test_native_unicode_trim_matches_rust_white_space() {
	assert unicode_trim('\u0085\u00a0\u2003summary\u202f\u3000') == 'summary'
	assert unicode_trim('\u200btext\u200b') == '\u200btext\u200b'
}

fn test_threshold_preserves_full_u64_counts_and_rust_saturating_float_cast() {
	assert auto_compact_threshold_token_count(AutoCompactThreshold{ kind: .tokens_used, tokens: u64(18446744073709551615) }, 1) == ~u64(0)
	assert auto_compact_threshold_token_count(AutoCompactThreshold{ percentage: 1 }, ~u64(0)) == ~u64(0)
	assert auto_compact_threshold_token_count(AutoCompactThreshold{}, 100) == 90
}
