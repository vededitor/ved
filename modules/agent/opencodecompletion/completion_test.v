// vtest vflags: -ownership
module opencodecompletion

import sync.arc

struct TestServices { protocol ApiProtocol; expected_thinking bool; expected_limit ?u64 }
fn (_ &TestServices) normalize_reasoning_effort(value &string) ?ReasoningEffort {
	return if *value == 'high' { ReasoningEffort.high } else { none }
}
fn (service &TestServices) convert(request LanguageModelRequest, options ConversionOptions) !WireRequest {
	assert options.protocol == service.protocol
	assert options.model_id == if service.protocol == .open_ai_chat { 'deepseek-model' } else { 'model' }
	assert request.messages[0].content == 'Hi'
	match service.protocol {
		.anthropic {
			assert options.default_temperature == ?f32(1)
			assert options.max_output_tokens == ?u64(8192)
			assert options.cache_mode == .automatic && !options.allows_per_message_effort
			assert options.mode == if service.expected_thinking { ModelMode.adaptive_thinking } else { ModelMode.default_mode }
		}
		.open_ai_chat {
			assert options.supports_parallel_tool_calls && !options.supports_prompt_cache_key
			assert options.max_tokens_parameter == .max_completion_tokens
			assert options.reasoning_effort == if service.expected_thinking { ?ReasoningEffort(.high) } else { none }
		}
		.open_ai_responses { assert options.supports_none_reasoning_effort && options.default_reasoning_effort == none }
		.google {
			assert request.max_output_tokens == service.expected_limit
			assert options.mode == if service.expected_thinking { ModelMode.thinking } else { ModelMode.default_mode }
			assert options.budget_tokens == none
		}
	}
	return WireRequest{model: options.model_id.clone(), thinking: if service.protocol == .anthropic { Thinking{mode: options.mode, block_binding: 'rejected-beta'} } else { none },
		messages: [WireMessage{role: .assistant, content: 'tool call'}]}
}
fn (service &TestServices) stream(client &HttpClient, config TransportConfig, request WireRequest) !RawStream {
	assert client.id == 9
	assert config.protocol == service.protocol && config.api_key == 'key'
	assert config.custom_headers[0].name == 'x-custom' && config.custom_headers[0].value == 'value'
	assert config.api_url == if service.protocol in [.open_ai_chat, .open_ai_responses] { 'https://opencode.ai/zen/go/v1' } else { 'https://opencode.ai/zen/go' }
	if service.protocol == .anthropic {
		thinking := request.thinking or { panic('thinking') }
		if service.expected_thinking { assert thinking.block_binding == none }
		else { assert thinking.block_binding == ?string('rejected-beta') }
	}
	if service.protocol == .open_ai_chat { assert request.messages[0].reasoning_content == ?string('') }
	return new_raw_stream(arc.new(StreamResource{id: 22, poll: fn (_ u64) !EventPoll { return EventPoll{events: [CompletionEvent{kind: 'text', text: 'Hello'}]} }, release: fn (_ u64) {}}))
}
fn (service &TestServices) map_stream(raw RawStream, config MapperConfig) !CompletionStream {
	mut owner := raw
	defer { owner.drop() }
	assert config.kind == match service.protocol { .anthropic { MapperKind.anthropic } .open_ai_chat { MapperKind.chat_completion } .open_ai_responses { MapperKind.open_ai_response } .google { MapperKind.google } }
	if service.protocol in [.anthropic, .open_ai_responses] { assert config.provider_id == 'opencode-go' }
	if service.protocol == .anthropic { assert config.provider_name == 'OpenCode Go' }
	return new_completion_stream(owner.shared_resource())
}

fn test_all_protocol_dispatch_and_lazy_streams() {
	client := HttpClient{id: 9}
	url := 'https://opencode.ai/zen/go///'; key := 'key'
	headers := [Header{name: 'x-custom', value: 'value'}]
	for protocol in [ApiProtocol.anthropic, .open_ai_chat, .open_ai_responses, .google] {
		for thinking in [false, true] {
			model := DiscoveredModel{model: Model{id: if protocol == .open_ai_chat { 'deepseek-model' } else { 'model' }, protocol: protocol,
				max_output_tokens: if protocol == .anthropic { none } else { u64(100) }, interleaved_reasoning: true,
				supported_reasoning_effort_levels: [ReasoningEffort.none, .high]}, supports_thinking: true}
			config := new_config(&model, &url, &key, 'opencode-go', 'OpenCode Go', &headers)
			request := LanguageModelRequest{thinking_allowed: thinking, thinking_effort: 'high', max_output_tokens: 500, messages: [RequestMessage{role: .user, content: 'Hi'}]}
			services := CompletionServices(TestServices{protocol: protocol, expected_thinking: thinking, expected_limit: 100})
			mut stream := stream_completion(&client, config, request, &services) or { panic(err) }
			poll := stream.poll() or { panic(err) }
			assert poll.events[0].text == 'Hello'
			stream.drop()
		}
	}
}

fn test_google_does_not_introduce_a_request_limit() {
	client := HttpClient{id: 9}; url := 'https://opencode.ai/zen/go'; key := 'key'; headers := [Header{name: 'x-custom', value: 'value'}]
	model := DiscoveredModel{model: Model{id: 'model', protocol: .google, max_output_tokens: 100}}
	config := new_config(&model, &url, &key, 'opencode-go', 'OpenCode Go', &headers)
	services := CompletionServices(TestServices{protocol: .google})
	mut stream := stream_completion(&client, config, LanguageModelRequest{messages: [RequestMessage{role: .user, content: 'Hi'}]}, &services) or { panic(err) }
	stream.drop()
}

fn test_deepseek_only_updates_missing_assistant_reasoning() {
	mut request := WireRequest{model: 'deepseek-chat', messages: [WireMessage{role: .user}, WireMessage{role: .assistant}, WireMessage{role: .assistant, reasoning_content: 'existing'}]}
	prepare_deepseek_reasoning_content(mut request, false)
	assert request.messages[1].reasoning_content == none
	prepare_deepseek_reasoning_content(mut request, true)
	assert request.messages[0].reasoning_content == none
	assert request.messages[1].reasoning_content == ?string('')
	assert request.messages[2].reasoning_content == ?string('existing')
	mut other := WireRequest{model: 'other', messages: [WireMessage{role: .assistant}]}
	prepare_deepseek_reasoning_content(mut other, true)
	assert other.messages[0].reasoning_content == none
}

fn test_missing_adapter_preserves_provider_error() {
	client := HttpClient{}; url := 'https://opencode.ai'; key := 'key'; headers := []Header{}
	model := DiscoveredModel{model: Model{id: 'model'}}
	config := new_config(&model, &url, &key, 'opencode-go', 'OpenCode Go', &headers)
	services := CompletionServices(MissingServices{})
	if _ := stream_completion(&client, config, LanguageModelRequest{}, &services) { assert false }
	else { assert err is CompletionError; assert err.msg().contains('not attached') }
}
