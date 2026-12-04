// vtest vflags: -ownership
module anthropiccompletion

import sync.arc

fn fixture_capabilities(model &string) !ModelCapabilities {
	if *model == 'advanced' {
		return ModelCapabilities{ requires_adaptive_thinking: true, supports_system_updates: true, supports_per_message_effort: true, binds_thinking_blocks: true, rejects_custom_temperature: true, thinking_opt_out: .between_tools }
	}
	return ModelCapabilities{ thinking_opt_out: .disabled }
}

fn fixture_fix(text &string) !string {
	if *text == '{"a":' { return '{"a":null}' }
	return text.clone()
}

fn fixture_parse(text &string) !string {
	if *text in ['{"a":null}', '{"a":1}', '{}'] { return text.clone() }
	return error('fixture invalid JSON')
}

fn fixture_error(error &ProviderError, provider &string) CompletionError {
	return CompletionError{ kind: .provider, provider: provider.clone(), message: if error.is_api {
		'api: ' + error.message
	} else {
		'transport: ' + error.message
	} }
}

fn fixture_host() Host {
	return Host{ model_capabilities: fixture_capabilities, fix_streamed_json: fixture_fix, parse_json: fixture_parse, parse_tool_arguments: fixture_parse, map_error: fixture_error }
}

fn fixture_converted(content MessageContent) !ContentConversion {
	owner := 'anthropic'
	return to_anthropic_content(content, &owner)!
}

fn request_for(input LanguageModelRequest, model string, cache AnthropicPromptCacheMode) !Request {
	owner := 'anthropic'
	host := fixture_host()
	return into_anthropic(input, model, 0.7, 8192, ModelMode{}, none, true, cache, &owner, &host)!
}

fn test_compaction_state_owner_and_format_round_trip() {
	owner := 'anthropic'
	other := 'bedrock'
	state := provider_compaction_state_from_encrypted_content(owner.clone(), arc.new('opaque-encrypted'))
	payload := provider_compaction_encrypted_content(&state, &owner) or { panic(err) }
	assert encrypted_value(&payload) == 'opaque-encrypted'
	assert !(provider_compaction_encrypted_content(&state, &other) or { panic(err) }).present
	wrong := ProviderCompactionState{ provider_id: owner.clone(), format: 'unknown', payload: arc.new('opaque') }
	_ := provider_compaction_encrypted_content(&wrong, &owner) or {
		assert err.msg().contains('unsupported Anthropic compaction state format: unknown')
		return
	}
	assert false
}

fn test_content_conversion_and_cacheable_tail() {
	text := fixture_converted(MessageContent{ kind: .text, text: ' hello\u2003\n' }) or { panic(err) }
	assert text.content.text == ' hello'
	assert !(fixture_converted(MessageContent{ kind: .text, text: ' \n' }) or { panic(err) }).present
	assert !(fixture_converted(MessageContent{ kind: .thinking, text: 'hidden' }) or { panic(err) }).present
	thought := fixture_converted(MessageContent{ kind: .thinking, text: 'thought', signature: 'signed' }) or { panic(err) }
	assert thought.content.signature == 'signed'
	image := fixture_converted(MessageContent{ kind: .image, text: 'png' }) or { panic(err) }
	assert image.content.image_type == 'base64' && image.content.media_type == 'image/png'
	result := fixture_converted(MessageContent{ kind: .tool_result, id: 'call', parts: [ContentPart{ text: 'one' }] }) or { panic(err) }
	assert result.content.plain_result or { '' } == 'one'
	state := provider_compaction_state_from_encrypted_content('anthropic', arc.new('encrypted'))
	summary := fixture_converted(MessageContent{ kind: .compaction_summary, context: CompactedContext{ content: 'summary', provider_state: optional_provider_state(state) } }) or { panic(err) }
	assert summary.content.encrypted_content.present
	assert *summary.content.encrypted_content.values[0].get() == 'encrypted'
	foreign := provider_compaction_state_from_encrypted_content('other', arc.new('foreign'))
	replay := fixture_converted(MessageContent{ kind: .compaction_summary, context: CompactedContext{ content: 'summary', provider_state: optional_provider_state(foreign) } }) or { panic(err) }
	assert !replay.content.encrypted_content.present && replay.content.text == 'summary'
	mut blocks := [RequestContent{ kind: .text, text: 'text' },
		RequestContent{ kind: .redacted_thinking, text: 'redacted' }]
	mark_last_cacheable_content(mut blocks, CacheControl{})
	assert blocks[0].cache_control != none
	assert blocks[1].cache_control == none
	_ := fixture_converted(MessageContent{ kind: .tool_use, custom_input: true }) or {
		assert err.msg() == 'Anthropic does not support custom tool calls'
		return
	}
	assert false
}

fn test_request_roles_cache_and_output_limits() {
	input := LanguageModelRequest{ max_output_tokens: 2048, messages: [
		RequestMessage{ role: .system, content: [MessageContent{ text: 'system' }], cache: true },
		RequestMessage{ role: .user, content: [MessageContent{ text: 'hello ' }] },
		RequestMessage{ role: .user, content: [MessageContent{ text: 'world' }] },
	], tools: [RequestTool{ name: 'read', description: 'read file', use_input_streaming: true }], temperature: 0.2, speed: .ultrafast, compact_at_tokens: 10000 }
	automatic := request_for(input.clone(), 'standard', .automatic) or { panic(err) }
	assert automatic.max_tokens == 2048
	assert automatic.system or { '' } == 'system'
	assert (automatic.system_cache_control or { panic('cache') }).ttl_one_hour
	assert (automatic.tools[0].cache_control or { panic('tool cache') }).ttl_one_hour
	assert automatic.cache_control != none
	assert automatic.messages.len == 1 && automatic.messages[0].content.len == 2
	assert automatic.messages[0].content[0].text == 'hello'
	assert automatic.temperature or { 0.0 } == f32(0.2)
	assert automatic.speed or { Speed.fast } == .standard
	assert automatic.compact_at_tokens or { u64(0) } == 10000
	disabled := request_for(input, 'standard', .disabled) or { panic(err) }
	assert disabled.cache_control == none && disabled.system_cache_control == none && disabled.tools[0].cache_control == none
}

fn test_thinking_capabilities_and_system_effort_boundaries() {
	input := LanguageModelRequest{ thinking_effort: 'max', messages: [
		RequestMessage{ role: .user, content: [MessageContent{ text: 'hello' }] },
		RequestMessage{ role: .system, content: [MessageContent{ kind: .reasoning_effort, vendor: 'anthropic', effort: 'high' }] },
		RequestMessage{ role: .assistant, content: [MessageContent{ text: 'reply' }] },
		RequestMessage{ role: .system, content: [MessageContent{ kind: .reasoning_effort, vendor: 'anthropic', effort: 'low' },
			MessageContent{ text: 'new instruction' }] },
	] }
	request := request_for(input, 'advanced', .automatic) or { panic(err) }
	assert request.output_effort or { Effort.max } == .high
	assert request.messages.len == 3
	assert request.messages[2].role == .system
	assert request.messages[2].output_effort or { Effort.max } == .low
	assert request.temperature == none
	thinking := request.thinking or { panic('thinking') }
	assert thinking.kind == .adaptive && thinking.drop_block_on_prefix_mismatch
	disabled := request_for(LanguageModelRequest{ thinking_allowed: false }, 'advanced', .disabled) or { panic(err) }
	assert (disabled.thinking or { panic('opt out') }).kind == .between_tools
	owner := 'anthropic'
	host := fixture_host()
	enabled := into_anthropic(LanguageModelRequest{}, 'standard', 0.5, 2000, ModelMode{}, ThinkingTypes{ enabled_supported: true }, false, .disabled, &owner, &host) or { panic(err) }
	assert (enabled.thinking or { panic('enabled') }).budget_tokens or { u64(0) } == 4096
}

fn test_streamed_compaction_replaces_encryption_and_collects_usage() {
	mapper := new('Anthropic', 'anthropic', fixture_host())
	events := event_stream([
		WireEvent{ kind: .content_block_start, index: 0, block_kind: .compaction_summary, content: 'summary ', encrypted_content: 'old' },
		WireEvent{ kind: .content_block_delta, index: 0, delta_kind: .compaction, content: 'continued', encrypted_content: 'replacement' },
		WireEvent{ kind: .content_block_stop, index: 0 },
		WireEvent{ kind: .message_delta, usage: Usage{ input_tokens: 40, output_tokens: 5 } },
		WireEvent{ kind: .message_stop },
	])
	stream := mapper.map_stream(events)
	result := collect_compaction_result(stream, 'Anthropic') or { panic(err) }
	assert result.context.content == 'summary continued'
	assert result.context.provider_state.present
	assert *result.context.provider_state.states[0].payload.get() == 'replacement'
	assert result.usage == TokenUsage{ input_tokens: 40, output_tokens: 5 }
}

fn test_empty_and_malformed_compactions_and_eof() {
	mut mapper := new('Anthropic', 'anthropic', fixture_host())
	before := mapper.map_event(WireEvent{ kind: .content_block_delta, index: 2, delta_kind: .compaction, content: 'bad' })
	assert before[0].kind == .failure
	_ = mapper.map_event(WireEvent{ kind: .content_block_start, index: 2, block_kind: .compaction_summary })
	empty := mapper.map_event(WireEvent{ kind: .content_block_stop, index: 2 })
	assert empty[0].kind == .compaction_failed
	_ = mapper.map_event(WireEvent{ kind: .content_block_start, index: 3, block_kind: .compaction_summary, content: 'partial' })
	unfinished := mapper.map_event(WireEvent{ kind: .message_stop })
	assert unfinished[0].kind == .failure && mapper.compactions_by_index.len == 0
	for events in [[]WireEvent{}, [WireEvent{ kind: .message_stop }],
		[WireEvent{ kind: .content_block_start, block_kind: .compaction_summary },
			WireEvent{ kind: .content_block_stop }]] {
		stream := new('Anthropic', 'anthropic', fixture_host()).map_stream(event_stream(events.clone()))
		_ := collect_compaction_result(stream, 'Anthropic') or {
			assert err.msg().contains('stream ended unexpectedly') || err.msg().contains('abandoned compaction')
			continue
		}
		assert false
	}
}

fn test_tool_json_partial_and_final_and_parse_error() {
	mut mapper := new('Anthropic', 'anthropic', fixture_host())
	_ = mapper.map_event(WireEvent{ kind: .content_block_start, index: 0, block_kind: .tool_use, id: 'call', name: 'read' })
	partial := mapper.map_event(WireEvent{ kind: .content_block_delta, index: 0, delta_kind: .input_json, text: '{"a":' })
	assert partial[0].kind == .tool_use && !partial[0].is_input_complete
	assert partial[0].input == '{"a":null}' && partial[0].raw_input == '{"a":'
	_ = mapper.map_event(WireEvent{ kind: .content_block_delta, index: 0, delta_kind: .input_json, text: '1}' })
	complete := mapper.map_event(WireEvent{ kind: .content_block_stop, index: 0 })
	assert complete[0].is_input_complete && complete[0].input == '{"a":1}'
	assert mapper.tool_uses_by_index.len == 0
	_ = mapper.map_event(WireEvent{ kind: .content_block_start, index: 1, block_kind: .tool_use, id: 'bad' })
	_ = mapper.map_event(WireEvent{ kind: .content_block_delta, index: 1, delta_kind: .input_json, text: ' invalid ' })
	bad := mapper.map_event(WireEvent{ kind: .content_block_stop, index: 1 })
	assert bad[0].kind == .tool_use_json_parse_error && bad[0].raw_input == 'invalid'
}

fn test_usage_saturation_refusal_and_provider_errors() {
	mut usage := Usage{ input_tokens: 1, output_tokens: 2, cache_read_input_tokens: 4 }
	update_usage(mut usage, &Usage{ output_tokens: 9 })
	assert convert_usage(&usage) == TokenUsage{ input_tokens: 1, output_tokens: 9, cache_read_input_tokens: 4 }
	iterations := Usage{ input_tokens: 3, iterations: [
		UsageIteration{ input_tokens: u64(0xffffffffffffffff), output_tokens: 4 },
		UsageIteration{ input_tokens: 9, output_tokens: 7 },
	] }
	assert convert_usage(&iterations) == TokenUsage{ input_tokens: u64(0xffffffffffffffff), output_tokens: 11 }
	mut mapper := new('Anthropic', 'anthropic', fixture_host())
	started := mapper.map_event(WireEvent{ kind: .message_start, id: 'msg', usage: Usage{ input_tokens: 12 }, input_transformations: ['transformed'] })
	assert started.len == 3 && started[0].kind == .usage_update && started[1].kind == .start_message && started[2].kind == .input_transformations
	_ = mapper.map_event(WireEvent{ kind: .message_delta, stop_reason: 'refusal', stop_category: 'safety' })
	stop := mapper.map_event(WireEvent{ kind: .message_stop })
	assert stop[0].stop_reason.kind == .refusal && stop[0].stop_reason.categories == ['safety'] && stop[0].stop_reason.stage == none
	api := mapper.map_event(WireEvent{ kind: .error, error: ProviderError{ message: 'failed' } })
	assert api[0].error.message == 'api: failed'
	transport := mapper.map_event(WireEvent{ kind: .transport_error, error: ProviderError{ message: 'failed' } })
	assert transport[0].error.message == 'transport: failed'
}

fn encrypted_value(value &EncryptedContent) string {
	if value.present { return value.values[0].get().clone() }
	return ''
}

fn fixture_poll(_ &string, index int) !StreamPoll {
	return match index {
		0 { StreamPoll{ event: WireEvent{ kind: .content_block_start, block_kind: .text, text: 'first' } } }
		1 { return error('connection interrupted') }
		2 { StreamPoll{ event: WireEvent{ kind: .message_stop } } }
		else { StreamPoll{ done: true } }
	}
}

fn test_native_stream_owner_and_lazy_error_continuation() {
	mapper := new('Anthropic', 'anthropic', fixture_host())
	mut stream := mapper.map_stream(native_stream('fixture', fixture_poll))
	first := stream.next() or { panic('missing first') }
	assert first.kind == .text && first.text == 'first'
	failure := stream.next() or { panic('missing error') }
	assert failure.kind == .failure && failure.error.message == 'transport: connection interrupted'
	last := stream.next() or { panic('missing stop') }
	assert last.kind == .stop
	assert stream.next() == none
}
