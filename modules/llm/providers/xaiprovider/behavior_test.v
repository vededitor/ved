// vtest vflags: -ownership
module xaiprovider

struct FakeRuntime {}
fn (host &FakeRuntime) load_api_key(url &string) !LoadedKey { return LoadedKey{key: 'loaded-key'} }
fn (host &FakeRuntime) store_api_key(url &string, key ?string) ! {}
fn (host &FakeRuntime) convert(request ChatRequest) !ChatRequest { return request }
fn (host &FakeRuntime) stream(request ChatRequest, url &string, key &string, headers &[]Header, limiter_id &string) ![]ResponseEvent {
	assert request.model == *limiter_id
	assert request.max_tokens_parameter == 'MaxCompletionTokens'
	assert request.reasoning_effort == ?ReasoningEffort(.high)
	assert *key == 'test-key'
	assert *url == default_api_url
	return [ResponseEvent{text: request.request.text}]
}
fn (host &FakeRuntime) map_events(events []ResponseEvent) !Completion {
	mut output := []string{}
	for event in events { output << event.text.clone() }
	return Completion{events: output}
}
fn test_reasoning_effort_matrix_and_defaults() {
	for kind in [ModelKind.grok43, .grok45, .grok46, .grok47, .other] {
		model := Model{kind: kind}
		on := Request{thinking_allowed: true, thinking_effort: 'high'}
		off := Request{}
		selected := reasoning_effort_for_request(&on, &model)
		if kind == .other { assert selected == none; continue }
		assert selected == ?ReasoningEffort(.high)
		assert reasoning_effort_for_request(&off, &model) == if kind == .grok43 { ?ReasoningEffort(.none) } else { ?ReasoningEffort(none) }
		levels := supported_thinking_effort_levels(&model)
		assert levels.len == if kind in [.grok46, .grok47] { 4 } else { 3 }
		fallback := Request{thinking_allowed: true, thinking_effort: 'unsupported'}
		assert reasoning_effort_for_request(&fallback, &model) == default_thinking_reasoning_effort(&model)
	}
}
fn test_custom_models_override_and_sort_by_id() {
	settings := XAiSettings{available_models: [AvailableModel{name: 'b', display_name: 'Override', max_tokens: 321}, AvailableModel{name: 'a', max_tokens: 123}]}
	provider := new_provider(UnavailableRuntime{}, settings, [Model{id: 'b', kind: .grok43}, Model{id: 'z', kind: .other}], 'b', 'z')
	models := provider.x_ai_models()
	assert models.len == 3
	assert models[0].id == 'a' && models[1].id == 'b' && models[2].id == 'z'
	assert models[1].kind == .custom && models[1].display_name == 'Override'
	assert (provider.default_model() or { panic('missing') }).name == 'Override'
	assert provider.provided_models().len == 3
}
fn test_owned_completion_and_credential_state() {
	mut provider := new_provider(FakeRuntime{}, XAiSettings{}, [Model{kind: .grok43, id: 'grok', display_name: 'Grok'}], 'grok', 'grok')
	provider.set_api_key('test-key').run() or { panic(err) }
	assert provider.is_authenticated()
	model := provider.default_model() or { panic('missing') }
	request := Request{text: 'hello', thinking_allowed: true, thinking_effort: 'high'}
	task := provider.stream_completion(&model, request)
	completion := task.run() or { panic(err) }
	assert completion.events == ['hello']
	provider.set_api_key(none).run() or { panic(err) }
	assert !provider.is_authenticated()
	provider.authenticate().run() or { panic(err) }
	assert provider.is_authenticated()
	provider.handle_settings_change(XAiSettings{api_url: 'https://other.test'}).run() or { panic(err) }
	assert (provider.settings_view() or { panic('missing') }).has_key
}

fn test_default_registry_and_stale_credential_task() {
 mut provider := new_default_provider(FakeRuntime{}, XAiSettings{})
 assert provider.provided_models().len == 6
 assert (provider.default_model() or { panic('missing default') }).id == 'grok-4.7'
 assert (provider.default_fast_model() or { panic('missing fast') }).id == 'grok-4.3'
 old := provider.set_api_key('old')
 provider.handle_settings_change(XAiSettings{api_url: 'https://new.test'}).run() or { panic(err) }
 if _ := old.run() { assert false, 'stale credentials applied to new API URL' }
 assert provider.is_authenticated()
}
