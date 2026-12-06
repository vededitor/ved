// vtest vflags: -ownership
module anthropiccompatible

struct FakeRuntime {}
fn (host &FakeRuntime) load_api_key(url &string) !LoadedKey { return LoadedKey{key: 'loaded'} }
fn (host &FakeRuntime) store_api_key(url &string, key ?string) ! {}
fn (host &FakeRuntime) request_id(model &Model, has_tools bool) string { return '${model.id}:${has_tools}' }
fn (host &FakeRuntime) beta_headers(model &Model) []string { return model.extra_beta_headers.clone() }
fn (host &FakeRuntime) convert(input ConversionInput) !WireRequest { return WireRequest{input: input, speed: 'fast'} }
fn (host &FakeRuntime) stream(request WireRequest, url &string, key &string, beta_headers []string, extra_headers &[]Header, limiter_id &string) ![]Event {
	assert request.speed == none
	assert request.input.cache_mode == .legacy
	assert request.input.request_id == '${*limiter_id}:true'
	assert *key == 'key'
	return [Event{text: request.input.request.text}]
}
fn (host &FakeRuntime) map_events(events []Event, provider_name &string, provider_id &string) !Completion {
	assert *provider_name == *provider_id
	mut output := []string{}
	for event in events { output << event.text.clone() }
	return Completion{events: output}
}
fn test_model_modes_defaults_and_effort_levels() {
	for kind in [ModeKind.default_mode, .thinking, .adaptive] {
		available := AvailableModel{name: 'claude', max_tokens: 1000000, mode: Mode{kind: kind, budget_tokens: 4096}}
		model := available_model_to_anthropic_model(&available)
		assert model.display_name == 'claude' && model.max_output_tokens == 4096 && model.default_temperature == 1
		assert model.supports_thinking == (kind != .default_mode)
		assert model.supports_adaptive_thinking == (kind == .adaptive)
		assert model.supported_effort_levels.len == if kind == .adaptive { 5 } else { 0 }
		assert !model.supports_speed && !model.supports_compaction
	}
}
fn test_model_order_capabilities_and_cache_configuration() {
	models := [AvailableModel{name: 'z', capabilities: Capabilities{tools: true, images: true, prompt_caching: true}, mode: Mode{kind: .adaptive}}, AvailableModel{name: 'a'}]
	provider := new_provider('custom', Settings{available_models: models}, UnavailableRuntime{})
	provided := provider.provided_models()
	assert provided[0].id == 'z' && provided[1].id == 'a'
	assert provided[0].supports_tools && provided[0].supports_streaming_tools
	assert !provided[1].tool_choice_auto && provided[1].tool_choice_none
	assert provided[0].effort_levels[2].is_default
	assert (provider.config(&provided[0]) or { panic(err) }).cache_mode == .legacy
	assert (provider.config(&provided[1]) or { panic(err) }).cache_mode == .disabled
	assert provider.default_fast_model() == none
}
fn test_completion_captures_configuration_and_clears_speed() {
	provider := new_provider('custom', Settings{url: 'https://example.test', available_models: [AvailableModel{name: 'model', capabilities: Capabilities{prompt_caching: true}}]}, FakeRuntime{})
	provider.set_api_key('key').run() or { panic(err) }
	model := provider.default_model() or { panic('missing') }
	task := provider.stream_completion(&model, Request{text: 'hello', tools: ['tool']})
	completion := task.run() or { panic(err) }
	assert completion.events == ['hello']
	provider.update_settings(Settings{url: 'https://new.test'})
	assert !provider.is_authenticated()
	if _ := provider.config(&model) { assert false }
	provider.authenticate().run() or { panic(err) }
	assert provider.is_authenticated()
}
