// SPDX-License-Identifier: GPL-3.0-or-later
module cloudmodels

// BEGIN translated source comments L1007-L1007
// Stream a completion of the request from the listed model.
// END translated source comments
pub fn (provider &CloudModelProvider) stream_completion(model &LanguageModel, input LanguageModelRequest) !CompletionStream {
	lease := provider.config(model)!
	config := model_ref(&lease)
	provider.check_data_retention_consent(config)!
	mut request := input
	if request.max_output_tokens.present {
		request.max_output_tokens = some_number(if request.max_output_tokens.value < config.max_output_tokens {
			request.max_output_tokens.value
		} else {
			config.max_output_tokens
		})
	}
	thread_id := request.thread_id.clone()
	prompt_id := request.prompt_id.clone()
	name := provider_name(config.provider)
	converted := match config.provider {
		.anthropic {
			anthropic_request(&provider.host, config, request) or { return other_error(err.msg()) }
		}
		.open_ai {
			open_ai_request(&provider.host, config, request) or { return other_error(err.msg()) }
		}
		.google {
			google_request(&provider.host, config, request) or { return other_error(err.msg()) }
		}
		.x_ai { x_ai_request(&provider.host, config, request) or { return other_error(err.msg()) } }
	}
	body := CompletionBody{
		thread_id:        thread_id
		prompt_id:        prompt_id
		provider:         config.provider
		model:            converted.model.clone()
		provider_request: converted
	}
	return provider.start_stream(config, &name, body, true)
}

fn (provider &CloudModelProvider) start_stream(config &CloudModel, name &string, body CompletionBody, retain_stream_permit bool) !CompletionStream {
	core := provider.host.core.get()
	context := provider.host.auth_context()
	registry := provider.limiters.registry_id()!
	permit := core.api.acquire_limit(core.id, registry, &config.id, retain_stream_permit) or { return other_error(err.msg()) }
	// Failed setup must return the rate permit. Successful streams own it until
	// they are dropped, including when the consumer stops before end-of-stream.
	mut transferred := false
	defer { if !transferred { core.api.release_limit(core.id, registry, permit) } }
	encoded := serialize_provider_body(&provider.host, body) or {
		return CompletionError{ kind: .serialize_request, provider: name.clone(), detail: err.msg() }
	}
	result := perform_llm_completion(&provider.host, context, provider.app_version.clone(), encoded)!
	upstream_id := upstream_provider_id(config.provider)
	mapper := core.api.new_mapper(core.id, config.provider, name, &upstream_id) or { return other_error(err.msg()) }
	background := config.provider != .google
	core.api.select_executor(core.id, result.response.body.id, background) or {
		core.api.close_mapper(core.id, mapper)
		return other_error(err.msg())
	}
	lines := response_lines(result.response, result.includes_status_messages, event_codec(config.provider))
	transferred = true
	return map_cloud_completion_events(lines, name.clone(), provider.host.clone(), mapper, permit, background, provider.limiters.clone())
}

// BEGIN translated source comments L932-L933
// Count request input tokens for the listed model. Return an absent Number
// when its upstream provider cannot count them.
// END translated source comments
pub fn (provider &CloudModelProvider) count_input_tokens(model &LanguageModel, request LanguageModelRequest) !Number {
	lease := provider.config(model)!
	config := model_ref(&lease)
	provider.check_data_retention_consent(config)!
	converted := match config.provider {
		.anthropic {
			anthropic_request(&provider.host, config, request) or { return other_error(err.msg()) }
		}
		.open_ai {
			open_ai_request(&provider.host, config, request) or { return other_error(err.msg()) }
		}
		.google, .x_ai { return Number{} }
	}
	// Counting intentionally omits thread and prompt IDs and the status headers.
	body := serialize_provider_body(&provider.host, CompletionBody{ provider: config.provider, model: config.id.clone(), provider_request: converted }) or { return other_error(err.msg()) }
	core := provider.host.core.get()
	context := provider.host.auth_context()
	registry := provider.limiters.registry_id()!
	permit := core.api.acquire_limit(core.id, registry, &model.id, false) or { return other_error(err.msg()) }
	defer { core.api.release_limit(core.id, registry, permit) }
	result := perform_llm_request('/count_tokens', .omit, &provider.host, context, provider.app_version.clone(), body)!
	text := read_body(&result.response) or { return CompletionError{ kind: .api_read_response, detail: err.msg() } }
	count := core.api.decode_count(core.id, &text) or { return CompletionError{ kind: .deserialize_response, detail: err.msg() } }
	return some_number(count)
}

// BEGIN translated source comments L888-L888
// Compact the request conversation using the listed model.
// END translated source comments
pub fn (provider &CloudModelProvider) compact(model &LanguageModel, request LanguageModelRequest) !CompactionResult {
	lease := provider.config(model)!
	config := model_ref(&lease)
	provider.check_data_retention_consent(config)!
	if !supports_explicit_compaction(config) {
		return other_error('this cloud model does not support explicit compaction')
	}
	match config.provider {
		.open_ai { return provider.compact_open_ai(config, request) }
		.anthropic { return provider.compact_anthropic(config, request) }
		.google, .x_ai {
			// BEGIN translated source comments L919-L921
			// The explicit-compaction guard currently makes these provider branches
			// unreachable. A future provider mismatch returns the same unsupported error
			// instead of panicking.
			// END translated source comments
			// The capability guard currently rules these out; retain the graceful
			// unsupported error if provider configuration changes in the future.
			return other_error('this cloud model does not support explicit compaction')
		}
	}
}

pub fn (provider &CloudModelProvider) compact_anthropic(config &CloudModel, request LanguageModelRequest) !CompactionResult {
	thread_id := request.thread_id.clone()
	prompt_id := request.prompt_id.clone()
	converted := anthropic_request(&provider.host, config, request) or { return other_error(err.msg()) }
	core := provider.host.core.get()
	compact_request := core.api.into_compact_request(core.id, .anthropic, &converted) or { return other_error(err.msg()) }
	body := CompletionBody{
		thread_id:        thread_id
		prompt_id:        prompt_id
		provider:         .anthropic
		model:            compact_request.model.clone()
		provider_request: compact_request
	}
	// Anthropic uses /completions, then collects its compaction event stream.
	name := provider_name(.anthropic)
	mut stream := provider.start_stream(config, &name, body, false)!
	// The borrowed native collector may return early. Keep a lexical cleanup
	// guard so every result/error path closes the stream's owned resources.
	defer { stream.drop() }
	return core.api.collect_compaction(core.id, &stream, &name)
}

// BEGIN translated source comments L788-L789
// Explicit compaction uses OpenAI's dedicated compact operation through
// the cloud /completions/compact endpoint.
// END translated source comments
pub fn (provider &CloudModelProvider) compact_open_ai(config &CloudModel, request LanguageModelRequest) !CompactionResult {
	thread_id := request.thread_id.clone()
	prompt_id := request.prompt_id.clone()
	name := provider_name(config.provider)
	// Cloud proxies OpenAI's own infrastructure. The resulting compacted state
	// belongs to OpenAI and can be reused through a direct OpenAI connection.
	// BEGIN translated source comments L806-L808
	// Cloud proxies to OpenAI's infrastructure. The resulting compaction state
	// is owned by and interchangeable with OpenAI, rather than the cloud transport.
	// END translated source comments
	options := ConversionOptions{
		protocol:                       .open_ai_responses
		model:                          config.id.clone()
		provider_id:                    'openai'
		parallel_tool_calls:            config.supports_parallel_tool_calls
		supports_prompt_cache_key:      true
		supports_none_reasoning_effort: supports_none_reasoning(config)
	}
	core := provider.host.core.get()
	converted := core.api.convert_request(core.id, &request, &options) or { return other_error(err.msg()) }
	compact_request := core.api.into_compact_request(core.id, .open_ai, &converted) or { return other_error(err.msg()) }
	body := CompletionBody{
		thread_id:        thread_id
		prompt_id:        prompt_id
		provider:         config.provider
		model:            compact_request.model.clone()
		provider_request: compact_request
	}
	context := provider.host.auth_context()
	registry := provider.limiters.registry_id()!
	permit := core.api.acquire_limit(core.id, registry, &config.id, false) or { return other_error(err.msg()) }
	defer { core.api.release_limit(core.id, registry, permit) }
	encoded := serialize_provider_body(&provider.host, body) or {
		return CompletionError{ kind: .serialize_request, provider: name.clone(), detail: err.msg() }
	}
	result := perform_llm_compaction(&provider.host, context, provider.app_version.clone(), encoded)!
	mut lines := response_lines(result.response, result.includes_status_messages, .open_ai_compacted_response)
	// Native compaction may return after the first payload; close its body on
	// success, transport failure, failed status, and premature end alike.
	defer { lines.response.body.drop() }
	for {
		poll := wait_raw(mut lines)!
		if poll.kind == .done { break }
		if poll.failed { return poll.error.clone().into_completion_error(name.clone()) }
		if poll.event.kind == .event {
			upstream := 'openai'
			return core.api.decode_compaction(core.id, &poll.event.payload_json, &upstream) or { return other_error(err.msg()) }
		}
		status := &poll.event.status
		if status.kind == .stream_ended { break }
		if status.kind == .failed {
			return core.api.cloud_failure(core.id, &name, &status.code, &status.message, status.retry_after)
		}
	}
	return stream_ended_error(&name)
}

fn serialize_provider_body(host &Host, body CompletionBody) !CompletionBody {
	core := host.core.get()
	encoded := core.api.encode_provider_request(core.id, &body.provider_request)!
	return CompletionBody{
		thread_id:             body.thread_id.clone()
		prompt_id:             body.prompt_id.clone()
		provider:              body.provider
		model:                 body.model.clone()
		provider_request:      body.provider_request.clone()
		provider_request_json: encoded
	}
}

fn event_codec(provider Provider) ResponseCodec {
	return match provider {
		.anthropic { .anthropic_event }
		.open_ai { .open_ai_response_event }
		.google { .google_event }
		.x_ai { .chat_completion_event }
	}
}
