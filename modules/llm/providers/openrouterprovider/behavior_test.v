// vtest vflags: -ownership
// SPDX-License-Identifier: GPL-3.0-or-later
module openrouterprovider

import modules.llm.providers.googlecompletion as content
import modules.llm.languagemodelcore as core
import modules.llm.providers.openaiclient as wire

struct Probe {
mut:
	key                ?string
	key_failure        bool
	models             []Model
	model_pending      bool
	model_failure      bool
	stream_failure     bool
	operations         []string
	request_count      int
	notifications      int
	scheduled          int
	futures_dropped    int
	tasks_dropped      int
	streams_dropped    int
	permits_released   int
	limiters_dropped   int
	registries_dropped int
}

fn record(probe &SharedCell[Probe], event string) {
	mut guard := write_recover(probe)
	mut data := unsafe { guard.get() }
	data.operations << event
	guard.drop()
}

struct TestServices {
	probe SharedCell[Probe]
}

struct Backend implements Drop {
	probe SharedCell[Probe]
}

fn (backend &Backend) snapshot() KeySnapshot {
	mut read := read_recover(&backend.probe)
	defer { read.drop() }
	return KeySnapshot{ has_key: read.get().key != none }
}

fn (backend &Backend) key(_ &string) ?string {
	mut read := read_recover(&backend.probe)
	defer { read.drop() }
	return clone_optional(read.get().key)
}

fn (backend &Backend) store(_ &string, key ?string) KeyFuture {
	record(&backend.probe, 'store')
	return TestKeyFuture{ probe: backend.probe.clone(), store: true, desired: key }
}

fn (backend &Backend) load_if_needed(_ &string) KeyFuture {
	record(&backend.probe, 'load')
	return TestKeyFuture{ probe: backend.probe.clone() }
}

fn (mut backend Backend) drop() { backend.probe.drop() }

struct TestKeyFuture implements Drop {
	probe   SharedCell[Probe]
	store   bool
	desired ?string
}

fn (mut future TestKeyFuture) poll() TaskOutcome {
	mut guard := write_recover(&future.probe)
	defer { guard.drop() }
	mut p := unsafe { guard.get() }
	if p.key_failure {
		return TaskOutcome{ status: .failure, problem: 'key failed', authenticate_error: core.AuthenticateError{ kind: .connection_refused } }
	}
	if future.store { p.key = clone_optional(future.desired) }
	return TaskOutcome{ status: .success }
}

fn (mut future TestKeyFuture) drop() {
	mut guard := write_recover(&future.probe)
	mut p := unsafe { guard.get() }
	p.futures_dropped++
	guard.drop()
	future.probe.drop()
}

struct TestModels implements Drop {
	probe SharedCell[Probe]
}

fn (mut future TestModels) poll() ModelsPoll {
	mut read := read_recover(&future.probe)
	defer { read.drop() }
	p := read.get()
	if p.model_pending { return ModelsPoll{} }
	if p.model_failure {
		return ModelsPoll{ outcome: TaskOutcome{ status: .failure, problem: 'list failed', completion_error: core.LanguageModelCompletionError{ kind: .provider_rejection, status: 429, message: 'list failed', retry_after: 12.0, category: core.ProviderErrorCategory{ kind: .rate_limit } } } }
	}
	return ModelsPoll{ outcome: TaskOutcome{ status: .success }, models: p.models.clone() }
}

fn (mut future TestModels) drop() {
	mut guard := write_recover(&future.probe)
	mut p := unsafe { guard.get() }
	p.futures_dropped++
	guard.drop()
	future.probe.drop()
}

struct Scheduled implements Drop {
	probe SharedCell[Probe]
mut:
	jobs []FetchJob
}

fn (mut task Scheduled) drop() {
	task.jobs.clear()
	mut guard := write_recover(&task.probe)
	mut p := unsafe { guard.get() }
	p.tasks_dropped++
	guard.drop()
	task.probe.drop()
}

struct TestSubscription {}

fn (mut sub TestSubscription) drop() {}

fn (service &TestServices) initial_key_state(_ &string, _ &string, _ WeakCell[State]) ApiKeyState {
	return api_key_state(Backend{ probe: service.probe.clone() })
}

fn (service &TestServices) observe_settings(_ WeakCell[State]) Subscription {
	return TestSubscription{}
}

fn (service &TestServices) detach_key(task KeyTask) {
	mut pending := task
	_ = pending.poll()
}

fn (service &TestServices) schedule_fetch(job FetchJob) ScheduledTask {
	mut guard := write_recover(&service.probe)
	mut p := unsafe { guard.get() }
	p.scheduled++
	guard.drop()
	return Scheduled{ probe: service.probe.clone(), jobs: [job] }
}

fn (service &TestServices) begin_list_models(_ &string, _ &string, _ &map[string]string) ModelsFuture {
	record(&service.probe, 'list')
	return TestModels{ probe: service.probe.clone() }
}

fn (service &TestServices) notify() {
	mut guard := write_recover(&service.probe)
	mut p := unsafe { guard.get() }
	p.notifications++
	guard.drop()
}

fn (service &TestServices) log_error(problem &string) {
	record(&service.probe, 'error:' + *problem)
}

fn (service &TestServices) new_limiter_registry() u64 { return 1 }

fn (service &TestServices) drop_limiter_registry(_ u64) {
	mut guard := write_recover(&service.probe)
	mut p := unsafe { guard.get() }
	p.registries_dropped++
	guard.drop()
}

fn (service &TestServices) limiter_for_model(_ u64, _ &string) u64 { return 2 }

fn (service &TestServices) drop_limiter(_ u64) {
	mut guard := write_recover(&service.probe)
	mut p := unsafe { guard.get() }
	p.limiters_dropped++
	guard.drop()
}

fn (service &TestServices) acquire_limiter(_ u64) !u64 {
	record(&service.probe, 'acquire')
	return 3
}

fn (service &TestServices) release_limiter(_ u64) {
	mut guard := write_recover(&service.probe)
	mut p := unsafe { guard.get() }
	p.permits_released++
	guard.drop()
}

struct TestStream implements Drop {
	probe SharedCell[Probe]
mut:
	position int
}

fn (mut stream TestStream) next() !core.CompletionEventOption {
	if stream.position > 0 { return core.CompletionEventOption{} }
	stream.position++
	return core.CompletionEventOption{ event: core.LanguageModelCompletionEvent{ kind: .text, text: 'response' } }
}

fn (mut stream TestStream) drop() {
	mut guard := write_recover(&stream.probe)
	mut p := unsafe { guard.get() }
	p.streams_dropped++
	guard.drop()
	stream.probe.drop()
}

struct MappedStream implements Drop {
mut:
	streams []ResponseStream
}

fn (mut stream MappedStream) next() !core.CompletionEventOption { return stream.streams[0].next()! }

fn (mut stream MappedStream) drop() { stream.streams.clear() }

fn (service &TestServices) open_stream(_ &string, _ &string, _ Request, _ &map[string]string) !ResponseStream {
	mut guard := write_recover(&service.probe)
	mut p := unsafe { guard.get() }
	p.request_count++
	failed := p.stream_failure
	guard.drop()
	if failed { return error('transport failed') }
	return TestStream{ probe: service.probe.clone() }
}

fn (service &TestServices) map_chat_completion_stream(stream ResponseStream) EventStream {
	record(&service.probe, 'map')
	return MappedStream{ streams: [stream] }
}

fn (service &TestServices) stream_in_background(stream EventStream) EventStream {
	record(&service.probe, 'background')
	return stream
}

fn test_model_order_override_default_and_efforts() {
	probe := shared_cell(Probe{ models: [Model{ name: 'first' }, Model{ name: 'second' }], key: 'key' })
	provider := new_provider(TestServices{ probe: probe.clone() }, OpenRouterSettings{
		available_models: [
			AvailableModel{ name: 'second', display_name: 'override', max_tokens: 123, mode: ModelMode{ kind: .adaptive }, reasoning_effort: .high },
			AvailableModel{ name: 'third' },
		]
	})
	mut fetch := state_fetch_models(&provider.state)
	assert fetch.poll().status == .success
	assert provider.state.strong_count() == 1
	models := provider.open_router_models()
	assert models.len == 3
	assert models[0].name == 'first'
	assert models[1].display_name? == 'override'
	assert models[1].default_effort? == .high
	assert models[2].name == 'third'
	default_model := provider.default_model()?
	assert default_model.id == 'openrouter/auto'
	model := Model{ name: 'test', mode: ModelMode{ kind: .thinking }, supports_max_tokens: true, mandatory_reasoning: true }
	language := language_model(&model)
	assert language.supported_effort_levels.len == 6
	assert language.supported_effort_levels[2].is_default
	assert !language.supports_disabling_thinking
	assert provider.default_fast_model() == none
	assert provider.id() == 'openrouter' && provider.name() == 'OpenRouter'
	assert provider.settings_view().keys_url == 'https://openrouter.ai/keys'
}

fn test_key_task_restart_order_and_authentication_failure() {
	probe := shared_cell(Probe{})
	provider := new_provider(TestServices{ probe: probe.clone() }, OpenRouterSettings{})
	mut stored := provider.set_api_key('key'.to_owned())
	{
		mut read := read_recover(&probe)
		assert read.get().scheduled == 0
		read.drop()
	}
	assert stored.poll().status == .success
	assert provider.state.strong_count() == 1
	{
		mut read := read_recover(&probe)
		assert read.get().scheduled == 1
		read.drop()
	}
	{
		mut guard := write_recover(&probe)
		mut p := unsafe { guard.get() }
		p.key_failure = true
		guard.drop()
	}
	mut auth := provider.authenticate()
	assert auth.poll().status == .failure
	assert provider.state.strong_count() == 1
	assert auth.poll().authenticate_error?.kind == .connection_refused
	{
		mut read := read_recover(&probe)
		assert read.get().scheduled == 2
		assert read.get().tasks_dropped == 1
		read.drop()
	}
	mut failed_store := provider.set_api_key('new')
	assert failed_store.poll().status == .failure
	{
		mut read := read_recover(&probe)
		assert read.get().scheduled == 2
		read.drop()
	}
}

fn test_fetch_pending_error_and_weak_entity() {
	probe := shared_cell(Probe{ key: 'key', model_pending: true })
	provider := new_provider(TestServices{ probe: probe.clone() }, OpenRouterSettings{})
	mut job := state_fetch_models(&provider.state)
	job.record_error = true
	assert job.poll().status == .pending
	{
		mut guard := write_recover(&probe)
		mut p := unsafe { guard.get() }
		p.model_pending = false
		p.model_failure = true
		guard.drop()
	}
	assert job.poll().problem == 'list failed'
	assert provider.state.strong_count() == 1
	assert job.poll().completion_error?.status? == 429
	assert job.poll().completion_error?.retry_after? == 12.0
	{
		mut read := read_recover(&provider.state)
		assert read.get().last_fetch_models_error? == 'list failed'
		read.drop()
	}
	weak := temporary_provider(probe.clone())
	assert weak.upgrade() == none
}

fn temporary_provider(probe SharedCell[Probe]) WeakCell[State] {
	provider := new_provider(TestServices{ probe: probe }, OpenRouterSettings{})
	return provider.state.downgrade()
}

fn test_settings_change_and_unauthenticated_clear() {
	probe := shared_cell(Probe{ key: 'key', models: [Model{ name: 'a' }] })
	provider := new_provider(TestServices{ probe: probe.clone() }, OpenRouterSettings{})
	mut fetch := state_fetch_models(&provider.state)
	assert fetch.poll().status == .success
	provider.settings_changed(OpenRouterSettings{})
	{
		mut read := read_recover(&probe)
		assert read.get().scheduled == 0
		read.drop()
	}
	provider.settings_changed(OpenRouterSettings{ api_url: 'https://example.invalid' })
	{
		mut read := read_recover(&probe)
		assert read.get().scheduled == 1
		assert read.get().operations == ['list', 'load']
		read.drop()
	}
	{
		mut guard := write_recover(&probe)
		mut p := unsafe { guard.get() }
		p.key = none
		guard.drop()
	}
	provider.refresh_models()
	assert provider.open_router_models().len == 0
}

fn test_cache_breakpoints_and_anthropic_reasoning_removal() {
	json := '{"sig":"reasoning"}'
	details := reasoning_details(wire.json_value(&json)!)
	request := LanguageModelRequest{
		messages: [
			Message{ role: .system, cache: true, content: [content.MessageContent{ kind: .text, text: 'system' }] },
			Message{
				role:    .user
				cache:   true
				content: [
					content.MessageContent{ kind: .text, text: 'question' },
					content.MessageContent{ kind: .image, image_source: 'image' },
				]
			},
			Message{
				role:              .assistant
				reasoning_details: details
				content:           [
					content.MessageContent{ kind: .thinking, text: 'discard' },
					content.MessageContent{ kind: .text, text: 'answer' },
				]
			},
		]
	}
	model := Model{ name: '~anthropic/claude' }
	output := into_open_router(request, &model, none)!
	assert output.messages.len == 3
	assert output.messages[0].content.parts[0].cache_control?.ttl? == .one_hour
	assert output.messages[1].content.parts[0].cache_control?.ttl == none
	assert output.messages[1].content.parts[1].kind == .image
	assert !output.messages[2].reasoning_details.is_some()
}

fn test_conversion_tools_signatures_and_merge_boundaries() {
	json := '{"sig":"reasoning"}'
	details := reasoning_details(wire.json_value(&json)!)
	use := content.ToolUse{ id: 'call', name: content.shared_text('tool'), input: content.JsonValue{ raw: '{}' }, thought_signature: 'signature' }
	request := LanguageModelRequest{
		messages:    [
			Message{
				role:              .assistant
				reasoning_details: details
				content:           [
					content.MessageContent{ kind: .tool_use, tool_use: use },
					content.MessageContent{ kind: .text, text: 'after call' },
					content.MessageContent{ kind: .text, text: 'more' },
				]
			},
			Message{ role: .user, content: [content.MessageContent{ kind: .tool_result, tool_result: content.ToolResult{ tool_use_id: 'call', content: [content.ResultPart{ text: 'result' }] } }] },
		]
		tools:       [content.RequestTool{ name: 'tool', description: 'description', input_schema: content.JsonValue{ raw: '{}' } }]
		tool_choice: .any
	}
	model := Model{ name: 'google/gemini' }
	output := into_open_router(request, &model, none)!
	assert output.messages.len == 3
	assert !output.messages[0].has_content
	assert output.messages[0].tool_calls[0].thought_signature? == 'signature'
	assert output.messages[0].reasoning_details.is_some()
	assert output.messages[0].reasoning_details.strong_count() == 2
	assert output.messages[1].reasoning_details.strong_count() == 2
	assert output.messages[1].content.parts.len == 2
	assert output.messages[2].tool_call_id == 'call'
	assert output.tool_choice? == .required
	assert output.parallel_tool_calls == none
}

fn test_reasoning_disabled_mandatory_session_and_limits() {
	model := Model{ name: 'model', mode: ModelMode{ kind: .adaptive } }
	output := into_open_router(LanguageModelRequest{ thinking_allowed: true, thinking_effort: 'high', thread_id: 'thread', max_output_tokens: 100 }, &model, 50)!
	assert output.max_tokens? == 50 && output.reasoning?.effort? == .high
	assert output.session_id? == open_router_session_id('thread')?
	assert output.session_id?.len == 64
	assert open_router_session_id(none) == none
	disabled := into_open_router(LanguageModelRequest{}, &model, none)!
	assert disabled.reasoning?.enabled? == false
	mandatory := Model{ name: 'model', mode: ModelMode{ kind: .thinking, budget_tokens: 400 }, mandatory_reasoning: true }
	out := into_open_router(LanguageModelRequest{}, &mandatory, none)!
	assert out.reasoning == none
	_ = into_open_router(LanguageModelRequest{ tools: [content.RequestTool{ kind: .custom }] }, &model, none) or {
		assert err.msg() == 'OpenRouter does not support custom tools'
		return
	}
	assert false
}

fn test_stream_holds_limiter_and_releases_on_eof() {
	probe := shared_cell(Probe{ key: 'key' })
	run_stream(probe.clone())!
	mut read := read_recover(&probe)
	defer { read.drop() }
	p := read.get()
	assert p.request_count == 1 && p.permits_released == 1 && p.streams_dropped == 1
	assert p.limiters_dropped == 1 && p.registries_dropped == 1
	assert p.operations == ['acquire', 'map', 'background']
}

fn run_stream(probe SharedCell[Probe]) ! {
	provider := new_provider(TestServices{ probe: probe }, OpenRouterSettings{})
	model := provider.default_model() or { panic('missing default') }
	task := provider.stream_completion(&model, LanguageModelRequest{})!
	mut stream := task.start()!
	first := stream.next()!.event or { panic('missing event') }
	assert first.text == 'response'
	assert stream.next()!.event == none
}

fn test_missing_key_stream_releases_permit() {
	probe := shared_cell(Probe{})
	provider := new_provider(TestServices{ probe: probe.clone() }, OpenRouterSettings{})
	model := provider.default_model()?
	task := provider.stream_completion(&model, LanguageModelRequest{})!
	_ = task.start() or {
		assert err.msg() == 'missing OpenRouter API key'
		mut read := read_recover(&probe)
		assert read.get().permits_released == 1
		assert read.get().request_count == 0
		read.drop()
		return
	}
	assert false
}
