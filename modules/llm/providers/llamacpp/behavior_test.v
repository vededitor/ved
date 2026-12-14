module llamacpp

import sync.arc

#include "@VMODROOT/modules/llm/providers/llamacpp/lifetime_counters.h"

fn C.zed_v_llamacpp_count_reset()
fn C.zed_v_llamacpp_count_release(int)
fn C.zed_v_llamacpp_count_get(int) int

fn release_service(resource &ServiceResource) {
	assert resource.fixture.len > 0
	unsafe { C.zed_v_llamacpp_count_release(0) }
}

fn release_native(resource &NativeResource) {
	assert resource.fixture.len > 0
	unsafe { C.zed_v_llamacpp_count_release(1) }
}

fn release_completion(resource &CompletionResource) {
	assert resource.fixture.len > 0
	unsafe { C.zed_v_llamacpp_count_release(2) }
}

struct DropPayload implements Owned, Drop {
	text string
}

@[markused]
fn (mut payload DropPayload) drop() {
	assert payload.text == 'payload'
	unsafe { C.zed_v_llamacpp_count_release(3) }
	unsafe { payload.text.free() }
}

fn fixture_clock() u64 { return 0 }

fn fixture_reconnect_clock() u64 { return 5001 }

fn fixture_log(_ &string) {}

fn fixture_initial_key(url &string, env &string) !ApiKeyState {
	assert *env == api_key_env_var_name
	return ApiKeyState{ url: url.clone() }
}

fn fixture_change_key(_ &CredentialsProvider, key ApiKeyState, url &string) !ApiKeyState {
	return ApiKeyState{ url: url.clone(), key: copy_option((&key).key), from_env: key.from_env }
}

fn fixture_key(_ &CredentialsProvider, state ApiKeyState, request NativeRequest) !KeyOperation {
	current := &state
	input := &request
	new_state := ApiKeyState{
		url:      input.api_url.clone()
		key:      if input.kind == .key_store {
			copy_option(input.key_value)
		} else {
			copy_option(current.key)
		}
		from_env: current.from_env
	}
	return KeyOperation{
		state:     new_state.clone()
		operation: native_operation(NativeResource{
			fixture: if current.from_env && input.kind == .key_store {
				'key-error'.to_owned()
			} else {
				'key'.to_owned()
			}
			poll:    fixture_poll
			release: release_native
		})
	}
}

fn fixture_begin(client &HttpClient, request NativeRequest) !Operation {
	input := &request
	if input.kind == .props {
		if model := copy_option(input.model) {
			assert !model.starts_with('unloaded')
		}
	}
	name := if model := copy_option(input.model) { model.clone() } else { 'single'.to_owned() }
	return native_operation(NativeResource{ fixture: '${input.kind}:${client.owner.get().fixture}:${name}', poll: fixture_poll, release: release_native })
}

fn fixture_poll(resource &NativeResource, index int) NativePoll {
	if resource.fixture.starts_with('models:') {
		if resource.fixture.contains('pending') && index == 0 {
			return NativePoll{ status: .pending }
		}
		if resource.fixture.contains('refused') {
			return NativePoll{ status: .ready, failure: Failure{ message: 'connection failed', connection_refused_in_chain: true } }
		}
		if resource.fixture.contains('router6') {
			mut entries := []ModelEntry{}
			for i in 0 .. 6 {
				entries << ModelEntry{ id: 'loaded${i}', router: true, loaded: true }
			}
			entries << ModelEntry{ id: 'unloaded.gguf'.to_owned(), router: true, meta: ModelMeta{ n_ctx_train: 1000 }, images_hint: true }
			return NativePoll{ status: .ready, entries: entries }
		}
		if resource.fixture.contains('router') {
			return NativePoll{
				status:  .ready
				entries: [
					ModelEntry{ id: 'loaded.gguf'.to_owned(), router: true, loaded: true },
					ModelEntry{ id: 'unloaded.gguf'.to_owned(), router: true, loading: true, meta: ModelMeta{ n_ctx: 2000 } },
				]
			}
		}
		return NativePoll{ status: .ready, entries: [ModelEntry{ id: '/path/model.gguf'.to_owned(), loaded: true, images_hint: true }] }
	}
	if resource.fixture.starts_with('props:') {
		if resource.fixture.contains('router6') && index == 0 {
			return NativePoll{ status: .pending }
		}
		if resource.fixture.contains('probe-error') {
			return NativePoll{ status: .ready, failure: Failure{ message: 'props unavailable' } }
		}
		return NativePoll{ status: .ready, props: Props{ context_length: 8192, tools: true, thinking: true } }
	}
	if resource.fixture.starts_with('events:') {
		if index == 0 {
			return NativePoll{ status: .ready, event: ModelEvent{ model: 'unloaded.gguf'.to_owned(), load_progress: 'Loading weights 42%'.to_owned() } }
		}
		if index == 1 { return NativePoll{ status: .pending } }
		if index == 2 {
			return NativePoll{ status: .ready, event: ModelEvent{ model: 'unloaded.gguf'.to_owned(), changes_model_state: true } }
		}
		return NativePoll{ status: .done }
	}
	if resource.fixture == 'key-error' {
		return NativePoll{ status: .ready, failure: Failure{ message: 'env key cannot be stored' } }
	}
	return NativePoll{ status: .ready }
}

fn fixture_limiter(_ &string) !RateLimiter {
	return rate_limiter(ServiceResource{ fixture: 'limiter'.to_owned(), release: release_service })
}

fn fixture_completion(client &HttpClient, limiter &RateLimiter, native NativeRequest, request ChatCompletionRequest) !CompletionStream {
	assert native.api_url.len > 0 && request.stream && request.include_usage
	return completion_stream(CompletionResource{ fixture: request.model.clone(), poll: fixture_completion_poll, release: release_completion }, client.clone(), limiter.clone())
}

fn fixture_completion_poll(resource &CompletionResource, index int) CompletionPoll {
	assert resource.fixture.len > 0
	return if index == 0 {
		CompletionPoll{ status: .ready, event: CompletionEvent{ payload_json: 'mapped'.to_owned() } }
	} else {
		CompletionPoll{ status: .done }
	}
}

fn fixture_patch(patch SettingsPatch) ! {
	if patch.kind == .api_url {
		assert patch.api_url != none
	} else {
		if maximum := patch.context_window {
			assert maximum == 0 || maximum == 8192 || maximum == 16384
		}
	}
}

fn fixture_url(url &string) ! {
	assert *url in [download_url, models_url, api_url_default, 'http://remote:8081']
}

fn fixture_host() Host {
	return Host{ initial_key_state: fixture_initial_key, change_key_url: fixture_change_key, begin: fixture_begin, key_operation: fixture_key, limiter_for_model: fixture_limiter, open_completion: fixture_completion, update_settings: fixture_patch, open_url: fixture_url, monotonic_ms: fixture_clock, log: fixture_log }
}

fn fixture_provider(mode string) !Provider {
	host := fixture_host()
	return new_provider(http_client(ServiceResource{ fixture: mode, release: release_service }), credentials_provider(ServiceResource{ fixture: 'credentials'.to_owned(), release: release_service }), Settings{ api_url: api_url_default, auto_discover: true }, false, &host)!
}

fn test_model_refinement_overrides_and_names() {
	entry := ModelEntry{ id: 'C:\\models\\test.gguf'.to_owned(), meta: ModelMeta{ n_ctx: 0, n_ctx_train: 5000 }, images_hint: true }
	model := model_from_entry(&entry, none)
	assert model.max_tokens == 0 && model.supports_tools && model.supports_images && !model.supports_thinking
	loaded := ModelEntry{ id: 'loaded', loaded: true }
	assert !model_from_entry(&loaded, none).supports_tools
	props := Props{ context_length: 42, thinking: true }
	assert model_from_entry(&entry, &props).max_tokens == 42
	assert display_name_for(&entry.id) == 'test' && telemetry_id_for(&entry.id) == 'llama.cpp/test'
	rows := [model]
	effective := compute_effective_models(&rows, &Settings{
		auto_discover:    true
		context_window:   100
		available_models: [
			AvailableModel{ name: entry.id.clone(), display_name: 'Custom', max_tokens: 200, supports_tools: false },
			AvailableModel{ name: 'new', max_tokens: 300, supports_images: true },
		]
	})
	assert effective[entry.id].max_tokens == 100 && effective[entry.id].display_name == ?string('Custom') && !effective[entry.id].supports_tools
	assert effective['new'].max_tokens == 100 && effective['new'].supports_images && !effective['new'].supports_tools
}

fn test_request_reasoning_roles_tools_and_images() {
	model := 'model'
	request := LanguageModelRequest{
		messages:    [
			RequestMessage{
				role:    .assistant
				content: [
					RequestContent{ kind: .thinking, text: 'a'.to_owned() },
					RequestContent{ kind: .text, text: 'hello'.to_owned() },
					RequestContent{ kind: .thinking, text: 'b'.to_owned() },
					RequestContent{ kind: .tool_use, tool_id: 'call'.to_owned(), tool_name: 'read'.to_owned(), input_compact_json: '{"path":"x"}'.to_owned() },
					RequestContent{ kind: .text, text: 'world'.to_owned() },
				]
			},
			RequestMessage{ role: .user, content: [RequestContent{ kind: .tool_result, tool_id: 'call'.to_owned(), tool_result: [ToolResultPart{ kind: .image, image: Image{ base64_url: 'data:image/png;base64,A' } }] }] },
			RequestMessage{ role: .assistant, content: [RequestContent{ kind: .thinking, text: 'discarded'.to_owned() }] },
		]
		tools:       [RequestTool{ name: 'read', description: 'Read', input_schema_json: '{}' }]
		tool_choice: .any
	}
	result := build_llama_cpp_request(&model, false, LiveCapabilities{ supports_tools: true, supports_thinking: true }, request)!
	assert result.messages.len == 2
	assert result.messages[0].reasoning == ['ab']
	assert result.messages[0].content.len == 2
	assert result.messages[0].tool_calls.len == 1 && result.messages[0].tool_calls[0].arguments == '{"path":"x"}'
	assert result.messages[1].role == .tool && result.messages[1].content.len == 0
	assert result.tool_choice == ?WireToolChoice(.required) && result.max_tokens == none && result.stop == none && result.temperature == none
}

fn test_request_output_limits_and_empty_assistant_content() {
	model := 'model'
	result := build_llama_cpp_request(&model, true, LiveCapabilities{}, LanguageModelRequest{
		messages:          [RequestMessage{
			role:    .assistant
			content: [
				RequestContent{ kind: .tool_use, tool_name: 'call', input_serialization_error: true },
				RequestContent{ kind: .text, text: 'after' },
			]
		}]
		tool_choice:       .none
		max_output_tokens: 2147483647
		stop:              ['end']
		temperature:       f32(0.2)
	})!
	assert result.messages.len == 2 && !result.messages[0].content_present && result.messages[1].content_present
	assert result.messages[0].tool_calls[0].arguments == '' && result.tool_choice == none && result.max_tokens == ?i32(2147483647)
	for request in [LanguageModelRequest{ max_output_tokens: 2147483648 },
		LanguageModelRequest{ tools: [RequestTool{ input_kind: .custom }] },
		LanguageModelRequest{ messages: [RequestMessage{ content: [RequestContent{ kind: .tool_use, input_is_json: false }] }] }] {
		if _ := build_llama_cpp_request(&model, false, LiveCapabilities{}, request.clone()) {
			assert false
		}
	}
}

fn test_single_model_discovery_and_live_capability_updates() {
	host := fixture_host()
	provider := fixture_provider('single')!
	provider.poll(&host)
	models := provider.provided_models()
	assert models.len == 1 && models[0].name == 'model' && models[0].max_token_count == 8192 && models[0].supports_tools && models[0].supports_images && models[0].supports_thinking
	assert provider.default_model() == none && provider.default_fast_model() == none && provider.is_authenticated()
	assert provider.id() == 'llama.cpp' && provider.icon() == 'AiLlamaCpp'
	provider.settings_changed(Settings{ api_url: api_url_default, auto_discover: true, context_window: 20000 }, false, &host)
	updated := provider.provided_models()
	assert updated[0].max_token_count == 20000
	_, caps := provider.config(&models[0])!
	assert caps.max_tokens == 20000
	mut stream := provider.stream_completion(&models[0], LanguageModelRequest{}, &host)!
	assert stream.poll().event.payload_json == 'mapped' && stream.poll().status == .done
}

fn test_router_probes_are_bounded_and_unloaded_models_not_probed() {
	host := fixture_host()
	provider := fixture_provider('router6')!
	provider.poll(&host)
	assert probe_count(&provider) == 5
	for _ in 0 .. 4 { provider.poll(&host) }
	models := provider.provided_models()
	assert models.len == 7
	for model in models {
		if model.id == 'unloaded.gguf' {
			assert model.max_token_count == 1000 && model.supports_tools && !model.supports_thinking
		}
	}
}

fn probe_count(provider &Provider) int {
	mut guard := read_recover(&provider.state)
	defer { guard.drop() }
	state := guard.get()
	return if state.fetch_jobs.len > 0 { state.fetch_jobs[0].probes.len } else { 0 }
}

fn test_model_events_progress_reconnect_and_ai_disable() {
	host := fixture_host()
	provider := fixture_provider('router')!
	provider.poll(&host)
	models := provider.provided_models()
	assert models.any(it.name.contains('Loading weights 42%'))
	provider.poll(&host)
	provider.poll(&host)
	assert !provider.provided_models().any(it.name.contains('Loading weights'))
	reconnected := Host{ ...host, monotonic_ms: fixture_reconnect_clock }
	provider.poll(&reconnected)
	assert provider.provided_models().any(it.name.contains('Loading weights 42%'))
	provider.settings_changed(Settings{ api_url: api_url_default, auto_discover: true }, true, &host)
	assert event_count(&provider) == 0 && probe_count(&provider) == 0
}

fn event_count(provider &Provider) int {
	mut guard := read_recover(&provider.state)
	defer { guard.drop() }
	return guard.get().model_events.len
}

fn start_fetch(provider &Provider, host &Host) Task {
	mut guard := write_recover(&provider.state)
	defer { guard.drop() }
	mut state := unsafe { guard.get() }
	return state.start_fetch_models(host)
}

fn test_replaced_fetch_resolves_oneshot_and_auth_errors() {
	host := fixture_host()
	provider := fixture_provider('pending')!
	first := start_fetch(&provider, &host)
	second := start_fetch(&provider, &host)
	assert !first.poll().pending && first.poll().failure.len == 0
	assert second.poll().pending
	provider.poll(&host)
	provider.poll(&host)
	assert !second.poll().pending && second.poll().failure.len == 0
	refused := fixture_provider('refused')!
	auth := refused.authenticate(&host)
	for _ in 0 .. 4 { refused.poll(&host) }
	assert !auth.poll().pending && auth.poll().failure[0].kind == .connection_refused
}

fn configure_key(provider &Provider, key ApiKeyState) {
	mut guard := write_recover(&provider.state)
	defer { guard.drop() }
	mut state := unsafe { guard.get() }
	state.api_key_state = key
}

fn test_lazy_configuration_view_branches_and_actions() {
	host := fixture_host()
	provider := fixture_provider('single')!
	subpage := provider.settings_view()
	provider.settings_changed(Settings{ api_url: 'http://remote:8081', auto_discover: true, context_window: 8192 }, false, &host)
	mut view := subpage.open()
	assert view.api_url_text == 'http://remote:8081' && view.context_window_text == '8192'
	configure_key(&provider, ApiKeyState{ url: 'http://remote:8081', key: 'env-key', from_env: true })
	key := view.render_api_key_editor()
	assert key.children[0].disabled && key.children[0].tooltip.contains('unset the LLAMACPP_API_KEY')
	assert view.render_api_url_editor().children[1].action == .reset_api_url
	assert view.render_context_window_editor().children[1].action == .reset_context_window
	view.context_window_text = '\u2003+16384\u2003'
	view.save_context_window(&host)!
	view.context_window_text = ''
	view.save_context_window(&host)!
	view.reset_context_window(&host)!
	view.reset_api_url(&host)!
	view.api_url_text = 'http://remote:8081'
	view.invoke(.confirm_api_url, &host)!
	view.invoke(.open_download, &host)!
	view.invoke(.open_models, &host)!
	assert view.render().children.len == 7
}

fn scoped_payload() {
	cell := shared_cell(DropPayload{ text: 'payload'.to_owned() })
	retained := cell.clone()
	mut guard := read_recover(&retained)
	defer { guard.drop() }
	assert guard.get().text == 'payload'
}

fn scoped_provider() ! {
	host := fixture_host()
	provider := fixture_provider('single')!
	provider.poll(&host)
	models := provider.provided_models()
	mut stream := provider.stream_completion(&models[0], LanguageModelRequest{}, &host)!
	assert stream.poll().status == .ready
}

fn scoped_sdk_key() {
	original := ApiKeyState{ url: 'http://localhost'.to_owned(), native: [arc.new(ServiceResource{ fixture: 'key-sdk'.to_owned(), release: release_service })] }
	cloned := original.clone()
	assert cloned.native[0].get().fixture == 'key-sdk'
}

fn test_exact_resource_release_after_shared_scopes() {
	unsafe { C.zed_v_llamacpp_count_reset() }
	scoped_payload()
	assert unsafe { C.zed_v_llamacpp_count_get(3) } == 1
	scoped_provider()!
	assert unsafe { C.zed_v_llamacpp_count_get(0) } == 3
	assert unsafe { C.zed_v_llamacpp_count_get(1) } == 2
	assert unsafe { C.zed_v_llamacpp_count_get(2) } == 1
	scoped_sdk_key()
	assert unsafe { C.zed_v_llamacpp_count_get(0) } == 4
}

struct Counter {
mut:
	value int
}

fn increment_counter(cell SharedCell[Counter]) {
	for _ in 0 .. 100 {
		mut guard := write_recover(&cell)
		defer { guard.drop() }
		mut value := unsafe { guard.get() }
		value.value++
	}
}

fn test_shared_lock_excludes_concurrent_updates() {
	cell := shared_cell(Counter{})
	first := spawn increment_counter(cell.clone())
	second := spawn increment_counter(cell.clone())
	first.wait()
	second.wait()
	mut guard := read_recover(&cell)
	defer { guard.drop() }
	assert guard.get().value == 200
}

fn test_missing_dependencies_are_explicit() {
	host := Host{}
	if _ := new_provider(http_client(ServiceResource{}), credentials_provider(ServiceResource{}), Settings{}, false, &host) {
		assert false
	} else {
		assert err.msg().contains('initializer is unavailable')
	}
}
