// vtest vflags: -ownership -enable-globals -gc none -no-skip-unused
module ollamaprovider

import sync.arc

__global released_resources int
__global live_shows int
__global peak_shows int
fn release_test_resource(_ u64) { released_resources++ }
fn release_show(_ u64) { live_shows--; released_resources++ }

struct Fixture {
mut:
	next_id u64 = 10
	configured OllamaSettings = OllamaSettings{ auto_discover: true }
	operations map[u64]OperationInput
	jobs []Task
	observers []WeakState
	notifications []u64
	wakes int
	hold bool
	fail_list bool
	opened []string
}
fn (mut f Fixture) start_operation(_ &Resource, _ &Resource, input OperationInput) arc.Arc[Resource] {
	f.next_id++
	id := f.next_id
	show := input.kind == .show_model
	f.operations[id] = input
	if show {
		live_shows++
		if live_shows > peak_shows { peak_shows = live_shows }
		return resource(id, release_show)
	}
	return resource(id, release_test_resource)
}
fn (mut f Fixture) poll_operation(operation &Resource) OperationResult {
	if f.hold { return OperationResult{ state: .pending } }
	kind := f.operations[operation.id].kind
	match kind {
		.list_models {
			if f.fail_list { return OperationResult{ state: .failed, error_message: 'offline' } }
			return OperationResult{ state: .ready, model_names: ['z', 'a', 'text-embed-v1', 'b', 'c', 'd', 'e', 'broken', 'f'] }
		}
		.show_model {
			if f.operations[operation.id].model_name == 'broken' { return OperationResult{ state: .failed, error_message: 'missing metadata' } }
			return OperationResult{ state: .ready, model: Model{ max_tokens: 4096, supports_tools: true } }
		}
		.load_key { return OperationResult{ state: .ready, key: 'secret'.to_owned() } }
		.store_key { return OperationResult{ state: .ready, key: if text := f.operations[operation.id].api_key { ?string(text.clone()) } else { none } } }
		.stream_chat { return OperationResult{ state: .ready, stream_finished: true, delta: ChatResponseDelta{ message: ChatMessage{ role: .assistant, content: 'reply' }, done: true } } }
	}
}
fn (mut f Fixture) register_wake(_ &Resource) { f.wakes++ }
fn (mut f Fixture) schedule(task Task) arc.Arc[Resource] { f.jobs << task; f.next_id++; return resource(f.next_id, release_test_resource) }
fn (mut f Fixture) detach(task Task) { f.jobs << task }
fn (mut f Fixture) notify(id u64) { f.notifications << id }
fn (mut f Fixture) settings() OllamaSettings { return f.configured.clone() }
fn (mut f Fixture) write_settings(value OllamaSettings) { f.configured = value }
fn (mut f Fixture) new_state_id() u64 { f.next_id++; return f.next_id }
fn (mut f Fixture) observe_settings(state WeakState, _ OllamaSettings) { f.observers << state }
fn (mut f Fixture) observe_configuration_state(state WeakState) arc.Arc[Resource] { f.observers << state; f.next_id++; return resource(f.next_id, release_test_resource) }
fn (mut f Fixture) acquire_stream_permit(_ &string) arc.Arc[Resource] { f.next_id++; return resource(f.next_id, release_test_resource) }
fn (mut f Fixture) open_url(url &string) { f.opened << url.clone() }

fn fixture_provider(mut fixture Fixture) OllamaLanguageModelProvider {
	return new_provider(resource(1, release_test_resource), resource(2, release_test_resource), mut fixture)
}

fn test_model_merge_preserves_capability_metadata_and_applies_context_precedence() {
	mut models := map[string]Model{}
	models['a'] = Model{ name: 'a', max_tokens: 10, thinking: Thinking{ values: [ThinkingValue{ enabled: true }] } }
	configured := [AvailableModel{ name: 'a', display_name: 'A', max_tokens: 100, supports_tools: true }, AvailableModel{ name: 'b', max_tokens: 200 }]
	merge_settings_into_models(mut models, &configured, none)
	assert models['a'].max_tokens == 100
	assert models['a'].thinking != none
	assert models['b'].max_tokens == 200
	models['a'].max_tokens = 300
	merge_settings_into_models(mut models, &configured, u64(300))
	assert models['a'].max_tokens == 300
	assert models['b'].max_tokens == 200
}

fn test_thinking_metadata_filters_none_but_passes_explicit_none_request() {
	model := Model{ supports_thinking: true, thinking: Thinking{
		values: [ThinkingValue{ is_level: true, level: 'none' }, ThinkingValue{ is_level: true, level: 'high' }, ThinkingValue{}]
		default_value: ThinkingValue{ is_level: true, level: 'high' }
	} }
	assert ollama_supports_thinking(&model)
	assert ollama_supports_disabling_thinking(&model)
	levels := ollama_effort_levels(&model)
	assert levels.len == 1 && levels[0].name == 'High' && levels[0].is_default
	request := LanguageModelRequest{ thinking_allowed: true, thinking_effort: 'none' }
	selected := ollama_thinking_value(&model, &request) or { panic('missing think') }
	assert selected.is_level && selected.level == 'none'
	unknown := LanguageModelRequest{ thinking_allowed: true, thinking_effort: 'unknown' }
	fallback := ollama_thinking_value(&model, &unknown) or { panic('missing fallback') }
	assert fallback.level == 'high'
	disabled := Model{ supports_thinking: true, thinking: Thinking{ values: [ThinkingValue{ is_level: true, level: 'none' }] } }
	assert !ollama_supports_thinking(&disabled)
}

fn test_request_conversion_tool_order_images_defaults_and_owned_request() {
	model := Model{ name: 'vision', max_tokens: 8192, supports_vision: true, supports_tools: true }
	request := LanguageModelRequest{ messages: [RequestMessage{ role: .user, content: [
		Content{ kind: .text, text: 'question' }, Content{ kind: .image, image_source: 'image' },
		Content{ kind: .tool_result, tool_name: 'search', text: 'answer', result_images: ['result-image'] },
	] }, RequestMessage{ role: .assistant, content: [Content{ kind: .text, text: 'a' }, Content{ kind: .thinking, text: 'reason' }, Content{ kind: .text, text: 'b' }] }] }
	wire := to_ollama_request(&model, request) or { panic(err) }
	assert wire.messages.len == 3
	assert wire.messages[0].role == .tool && wire.messages[0].images == ['result-image']
	assert wire.messages[1].role == .user && wire.messages[1].images == ['image']
	assert wire.messages[2].content == 'ab'
	assert wire.messages[2].thinking or { '' } == 'reason'
	assert wire.options.stop == none
	assert wire.options.temperature == 1.0
	assert wire.options.num_ctx == 8192
}

fn test_request_rejects_custom_tools_and_overflow_and_omits_unsupported_images() {
	model := Model{ name: 'plain' }
	if _ := to_ollama_request(&model, LanguageModelRequest{ tools: [RequestTool{ custom: true }] }) { assert false } else { assert err.msg() == 'Ollama does not support custom tools' }
	if _ := to_ollama_request(&model, LanguageModelRequest{ max_output_tokens: u64(9223372036854775808) }) { assert false } else { assert err.msg().contains('isize') }
	wire := to_ollama_request(&model, LanguageModelRequest{ messages: [RequestMessage{ content: [Content{ kind: .image, image_source: 'x' }] }], stop: ['END'] }) or { panic(err) }
	assert wire.messages[0].images.len == 0
	assert wire.options.stop or { []string{} } == ['END']
}

fn test_stream_mapper_thinking_first_tool_only_and_stop_reset() {
	mut mapper := EventMapper{}
	mut first := []CompletionEvent{}
	map_to_language_model_completion_events(mut mapper, ChatResponseDelta{ message: ChatMessage{ role: .assistant, thinking: 'reason', content: 'ignored', tool_calls: [ToolCall{ id: '1', name: 'f', arguments: JsonValue{ json: '{"x":1}' } }, ToolCall{ id: '2' }] } }, mut first)
	assert first.len == 2 && first[0].kind == .thinking && first[1].kind == .tool_use
	assert first[1].tool.id == '1' && first[1].raw_input == '{"x":1}'
	mut last := []CompletionEvent{}
	map_to_language_model_completion_events(mut mapper, ChatResponseDelta{ done: true, message: ChatMessage{ role: .assistant }, prompt_eval_count: 5, eval_count: 7 }, mut last)
	assert last.len == 2 && last[0].input_tokens == 5 && last[0].output_tokens == 7
	assert last[1].stop_reason == .tool_use && !mapper.used_tools
	mut next := []CompletionEvent{}
	map_to_language_model_completion_events(mut mapper, ChatResponseDelta{ done: true, message: ChatMessage{ role: .assistant } }, mut next)
	assert next[1].stop_reason == .end_turn
}

fn test_discovery_uses_five_concurrent_capability_operations_and_sorts_disabled_models() {
	live_shows = 0
	peak_shows = 0
	mut host := Fixture{}
	provider := fixture_provider(mut host)
	mut task := fetch_models(&provider.state, mut host)
	assert task.poll(mut host) == .pending
	assert live_shows == 5
	assert task.poll(mut host) == .pending
	assert task.poll(mut host) == .ready
	assert peak_shows == 5 && live_shows == 0
	mut guard := provider.state.read()
	assert guard.get().fetched_models.len == 8
	assert guard.get().fetched_models[0].name == 'a'
	assert guard.get().fetched_models[2].name == 'broken'
	assert guard.get().fetched_models[2].disabled.contains('missing metadata')
	guard.drop()
	assert provider.is_authenticated()
}

fn test_pending_discovery_registers_wakes_and_errors_do_not_discard_existing_models() {
	mut host := Fixture{ hold: true }
	provider := fixture_provider(mut host)
	mut task := fetch_models(&provider.state, mut host)
	assert task.poll(mut host) == .pending && host.wakes == 1
	host.hold = false
	host.fail_list = true
	assert task.poll(mut host) == .failed
	mut guard := provider.state.read()
	assert guard.get().last_fetch_models_error or { '' } == 'offline'
	guard.drop()
}

fn test_authentication_restarts_discovery_and_configuration_updates() {
	mut host := Fixture{}
	provider := fixture_provider(mut host)
	mut auth := provider.authenticate(mut host)
	assert auth.poll(mut host) == .ready
	assert host.jobs.len == 1
	mut guard := provider.state.read()
	assert guard.get().api_key or { '' } == 'secret'
	guard.drop()
	configured := host.configured.clone()
	mut view := new_configuration_view(provider.state.clone(), &configured, mut host)
	view.context_window_editor = ' 4096 '
	view.save_context_window(mut host)
	assert host.configured.context_window or { 0 } == 4096
	view.context_window_editor = 'invalid'
	view.save_context_window(mut host)
	assert host.configured.context_window or { 0 } == 4096
	view.context_window_editor = ''
	view.save_context_window(mut host)
	assert host.configured.context_window == none
	view.api_url_editor = ' https://example.test '
	view.save_api_url(mut host)
	assert host.configured.api_url == 'https://example.test'
	view.reset_api_url(mut host)
	assert host.configured.api_url == ollama_api_url
	tree := view.render(&host.configured)
	assert tree.children[0].text == 'Ollama'
}

fn test_arc_state_weak_expiry_and_native_final_release() {
	start := released_resources
	mut host := Fixture{}
	weak := make_expired_weak(mut host)
	assert weak.upgrade() == none
	assert released_resources >= start + 2
}

fn make_expired_weak(mut host Fixture) WeakState {
	provider := fixture_provider(mut host)
	weak := provider.state.downgrade()
	mut alive := weak.upgrade() or { panic('live state disappeared') }
	alive.drop()
	return weak
}

fn test_pending_task_drop_releases_operation_and_captured_owners_once() {
	mut host := Fixture{ hold: true }
	mut provider := fixture_provider(mut host)
	start := released_resources
	{
		mut task := fetch_models(&provider.state, mut host)
		assert task.poll(mut host) == .pending
		assert provider.http_client.strong_count() == 3
	}
	assert released_resources == start + 1
	assert provider.http_client.strong_count() == 2
	provider.drop()
	assert released_resources == start + 3
}

fn test_pending_capabilities_cancel_all_five_and_completion_stream_drops_permit() {
	live_shows = 0
	mut host := Fixture{ configured: OllamaSettings{ available_models: [AvailableModel{ name: 'local', max_tokens: 4096 }] } }
	mut provider := fixture_provider(mut host)
	{
		mut task := fetch_models(&provider.state, mut host)
		assert task.poll(mut host) == .pending
		assert live_shows == 5
	}
	assert live_shows == 0
	start := released_resources
	model := LanguageModel{ id: 'local' }
	{
		stream := provider.stream_completion(&model, LanguageModelRequest{}, mut host) or { panic(err) }
		assert stream.operation.strong_count() == 1
		assert provider.http_client.strong_count() == 3
	}
	assert released_resources == start + 2
	assert provider.http_client.strong_count() == 2
	provider.drop()
	assert released_resources == start + 4
}
