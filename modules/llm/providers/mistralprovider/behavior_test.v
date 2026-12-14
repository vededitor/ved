// vtest vflags: -ownership
// SPDX-License-Identifier: GPL-3.0-or-later
module mistralprovider

import modules.llm.providers.googlecompletion as core
import sync.arc

struct TestParser {}

fn (_ TestParser) fix_streamed_json(text &string) string {
	if text.ends_with(':') { return *text + 'null}' }
	return text.clone()
}

fn (_ TestParser) parse_tool_arguments(text &string) !core.JsonValue {
	return core.parse_json(text)
}

fn model_named(name string) Model {
	for model in built_in_models() { if model.name == name { return model.clone() } }
	panic('missing model')
}

fn call_content() core.MessageContent {
	return core.MessageContent{ kind: .tool_use, tool_use: core.ToolUse{ id: 'call', name: core.shared_text('read'.to_owned()), input: core.JsonValue{ raw: '{"path":"a"}' } } }
}

fn test_role_conversion_grouping_and_tool_result_order() {
	request := core.LanguageModelRequest{
		messages: [
			core.Message{ role: .system, content: [core.MessageContent{ text: 'system' }] },
			core.Message{ role: .user, content: [
				core.MessageContent{ text: 'prefix' },
				core.MessageContent{ kind: .tool_result, tool_result: core.ToolResult{ tool_use_id: 'call', content: [
					core.ResultPart{ text: 'ok' },
					core.ResultPart{ is_image: true },
				] } },
			] },
			core.Message{ role: .assistant, content: [
				core.MessageContent{ text: '' },
				core.MessageContent{ text: 'answer' },
				call_content(),
				call_content(),
			] },
		]
	}
	converted := into_mistral(request, model_named('codestral-latest'), none) or { panic(err) }
	assert converted.request.messages.len == 4
	assert converted.request.messages[1].role == .tool
	assert converted.request.messages[1].content.text.contains('ok\n[Tool responded with an image')
	assert converted.request.messages[2].content.text == 'prefix'
	assert converted.request.messages[3].tool_calls.len == 2
	assert converted.request.messages[3].content.text == 'answer'
}

fn test_image_thinking_gates_and_plain_multipart_transition() {
	request := core.LanguageModelRequest{ messages: [core.Message{ content: [
		core.MessageContent{ text: 'a' },
		core.MessageContent{ text: 'b' },
		core.MessageContent{ kind: .image, image_source: 'AA==' },
		core.MessageContent{ kind: .thinking, text: 'reason' },
		core.MessageContent{ text: 'c' },
	] }] }
	full := into_mistral(request.clone(), model_named('mistral-small-latest'), none) or { panic(err) }
	assert full.request.messages[0].content.multipart
	assert full.request.messages[0].content.parts.len == 4
	assert full.request.messages[0].content.parts[0].text == 'ab'
	assert full.request.messages[0].content.parts[1].image_url == 'data:image/png;base64,AA=='
	plain := into_mistral(request, model_named('codestral-latest'), none) or { panic(err) }
	assert !plain.request.messages[0].content.multipart
	assert plain.request.messages[0].content.text == 'abc'
}

fn test_request_limits_tools_affinity_and_wire_shape() {
	request := core.LanguageModelRequest{ messages: [core.Message{ role: .assistant, content: [call_content()] }], tools: [core.RequestTool{ name: 'read', description: 'Read', input_schema: core.JsonValue{ raw: '{"type":"object"}' } }], max_output_tokens: 200, thread_id: 'affinity', tool_choice: .any, temperature: f32(0.3) }
	converted := into_mistral(request, model_named('mistral-small-latest'), 100) or { panic(err) }
	assert converted.request.max_tokens == ?u64(100)
	assert converted.affinity == ?string('affinity')
	assert converted.request.tool_choice == ?core.ToolChoice(.any)
	assert converted.request.parallel_tool_calls == ?bool(false)
	assert !converted.request.messages[0].has_content
	wire := converted.request.to_json()
	assert wire.contains('"stream_options":{"stream_tool_calls":true}')
	assert wire.contains('"parameters":{"type":"object"}')
	assert !wire.contains('"content":')
	assert wire.contains('"reasoning_effort":"none"')
}

fn test_thinking_modes_and_tool_choice_without_tools() {
	no_tools := into_mistral(core.LanguageModelRequest{ tool_choice: .any }, model_named('codestral-latest'), none) or { panic(err) }
	assert no_tools.request.tool_choice == none
	assert no_tools.request.reasoning_effort == none
	explicit_none := into_mistral(core.LanguageModelRequest{ tool_choice: .none }, model_named('mistral-small-latest'), none) or { panic(err) }
	assert explicit_none.request.tool_choice == ?core.ToolChoice(.none)
	assert explicit_none.request.reasoning_effort == ?ReasoningEffort(.none)
	always := into_mistral(core.LanguageModelRequest{}, model_named('zai-glm-latest'), none) or { panic(err) }
	assert always.request.reasoning_effort == none
	on := into_mistral(core.LanguageModelRequest{ thinking_allowed: true }, model_named('zai-glm-latest'), none) or { panic(err) }
	assert on.request.reasoning_effort == ?ReasoningEffort(.high)
	if _ := into_mistral(core.LanguageModelRequest{ tools: [core.RequestTool{ kind: .custom }] }, model_named('codestral-latest'), none) {
		assert false
	} else {
		assert err.msg() == 'Mistral does not support custom tools'
	}
}

fn chunk(id ?string, name ?string, arguments ?string) StreamResponse {
	return StreamResponse{ choices: [StreamChoice{ delta: StreamDelta{ tool_calls: [ToolCallChunk{ index: 0, id: id, function: FunctionChunk{ name: name, arguments: arguments } }] } }] }
}

fn test_fragmented_tool_calls_ignore_null_ids_and_finish_in_order() {
	mut mapper := new_mapper(TestParser{})
	partial := mapper.map_event(chunk('real', 'read', '{"path":'))
	assert partial.len == 1 && !partial[0].tool_use.is_input_complete
	assert partial[0].tool_use.input.raw == '{"path":null}'
	continued := mapper.map_event(chunk('null', none, '"a.txt"}'))
	assert continued[0].tool_use.id == 'real'
	finished := mapper.map_event(StreamResponse{ choices: [StreamChoice{ finish_reason: 'tool_calls' }], usage: Usage{ prompt_tokens: 10, completion_tokens: 4 } })
	assert finished.len == 3
	assert finished[0].kind == .usage_update
	assert finished[1].kind == .tool_use && finished[1].tool_use.is_input_complete
	assert finished[1].tool_use.raw_input == '{"path":"a.txt"}'
	assert finished[2].stop_reason == .tool_use
	assert mapper.process_tool_calls().len == 0
}

fn test_incomplete_and_invalid_final_tool_calls() {
	mut missing := new_mapper(TestParser{})
	missing.map_event(chunk(none, 'read', '{}'))
	errors := missing.process_tool_calls()
	assert errors[0].kind == .error && errors[0].error.contains('missing id or name')
	mut invalid := new_mapper(TestParser{})
	invalid.map_event(chunk('id', 'read', '{bad'))
	failed := invalid.process_tool_calls()
	assert failed[0].kind == .tool_use_json_parse_error
	assert failed[0].tool_use.id == 'id' && failed[0].tool_use.raw_input == '{bad'
}

fn test_response_delta_order_no_choices_and_unknown_stop() {
	mut mapper := new_mapper(TestParser{})
	assert mapper.map_event(StreamResponse{})[0].error == 'Response contained no choices'
	events := mapper.map_event(StreamResponse{ choices: [
		StreamChoice{ delta: StreamDelta{ content: ContentDelta{ multipart: true, parts: [
			MessagePart{ text: 'text' },
			MessagePart{ kind: .thinking, thinking: ['one', 'two'] },
			MessagePart{ kind: .image_url },
		] } }, finish_reason: 'length' },
		StreamChoice{ delta: StreamDelta{ content: ContentDelta{ text: 'ignored second choice' } } },
	], usage: Usage{ prompt_tokens: 2, completion_tokens: 3 } })
	assert events.len == 5
	assert events[0].text == 'text'
	assert events[1].text == 'one' && events[2].text == 'two'
	assert events[3].usage.input_tokens == 2
	assert events[4].stop_reason == .end_turn
}

struct FixtureResponseStream {
mut:
	items []StreamItem
	index int
}

fn (mut source FixtureResponseStream) next() StreamItem {
	if source.index >= source.items.len { return StreamItem{ kind: .end } }
	item := source.items[source.index]
	source.index++
	return item
}

fn test_stream_errors_continue_and_eof_does_not_invent_stop() {
	mut stream := new_mapper(TestParser{}).map_stream(FixtureResponseStream{ items: [
		StreamItem{ kind: .error, error: 'network' },
		StreamItem{ response: StreamResponse{ choices: [StreamChoice{ delta: StreamDelta{ content: ContentDelta{ text: 'later' } } }] } },
	] })
	assert (stream.next() or { panic('missing') }).error == 'network'
	assert (stream.next() or { panic('missing') }).text == 'later'
	assert stream.next() == none
}

struct TestLog {
mut:
	events []string
}

struct TestServices {
	log       SharedCell[TestLog]
	no_key    bool
	fail_open bool
}

fn (services &TestServices) record(event string) {
	mut guard := write_recover(&services.log)
	defer { guard.drop() }
	mut log := unsafe { guard.get() }
	log.events << event
}

fn (services &TestServices) initial_key_state(url &string, env_name &string) ApiKeyState {
	services.record('initial')
	return ApiKeyState{ url: url.clone(), key: if services.no_key {
		?string(none)
	} else {
		'secret'.to_owned()
	}, env_var_name: env_name.clone() }
}

fn (services &TestServices) store_key(url &string, key ?string) !ApiKeyState {
	services.record('store')
	return ApiKeyState{ url: url.clone(), key: key }
}

fn (services &TestServices) load_key(url &string, current &ApiKeyState) !ApiKeyState {
	services.record('load')
	if current.key != none { return current.clone() }
	return ApiKeyState{ url: url.clone(), key: 'loaded'.to_owned() }
}

fn (services &TestServices) handle_url_change(url &string, current &ApiKeyState) ApiKeyState {
	services.record('url-change')
	return ApiKeyState{ url: url.clone(), key: clone_optional(current.key) }
}

fn (services &TestServices) observe_settings(_ arc.Weak[MistralLanguageModelProvider]) {
	services.record('observe')
}

fn (services &TestServices) notify() { services.record('notify') }

fn (services &TestServices) new_limiter_registry() u64 {
	services.record('registry')
	return 17
}

fn (services &TestServices) drop_limiter_registry(id u64) { services.record('drop-registry:${id}') }

fn (services &TestServices) acquire_limiter(registry u64, model_id &string) !u64 {
	services.record('acquire:${registry}:${*model_id}')
	return 42
}

fn (services &TestServices) release_limiter(permit u64) { services.record('release:${permit}') }

fn (services &TestServices) open_stream(url &string, key &string, request Request, affinity ?string, headers &map[string]string) !ResponseStream {
	services.record('open:${*url}:${*key}:${request.model}:${affinity or { '' }}:${headers['custom']}')
	if services.fail_open { return error('open failed') }
	return FixtureResponseStream{ items: [StreamItem{ response: StreamResponse{ choices: [StreamChoice{ finish_reason: 'stop' }] } }] }
}

fn (_ &TestServices) argument_parser() ToolArgumentParser { return TestParser{} }

fn (services &TestServices) stream_in_background(stream EventStream) !EventStream {
	services.record('background')
	return stream
}

fn log_events(log &SharedCell[TestLog]) []string {
	mut guard := read_recover(log)
	defer { guard.drop() }
	return guard.get().events.clone()
}

fn test_provider_global_settings_overrides_and_auth_tasks() {
	log := shared_cell(TestLog{})
	mut app := App{}
	provider := global(TestServices{ log: log.clone() }, MistralSettings{ available_models: [
		AvailableModel{ name: 'codestral-latest', display_name: 'Custom Code', max_tokens: 100, max_output_tokens: 20, supports_tools: true },
		AvailableModel{ name: 'aaa', max_tokens: 200 },
	] }, mut app)
	other := global(TestServices{ log: log.clone() }, MistralSettings{}, mut app)
	assert arc.ptr_eq(&provider, &other)
	p := provider.get()
	assert p.id() == 'mistral' && p.name() == 'Mistral' && p.icon() == 'AiMistral'
	assert (p.default_model() or { panic('missing') }).name == 'Custom Code'
	assert (p.default_fast_model() or { panic('missing') }).id == 'mistral-small-latest'
	assert p.provided_models()[0].id == 'aaa'
	assert p.settings_view().api_key_url == 'https://console.mistral.ai/api-keys'
	assert p.is_authenticated()
	p.set_api_key(none).run() or { panic(err) }
	assert !p.is_authenticated()
	p.authenticate().run() or { panic(err) }
	assert p.is_authenticated()
	p.settings_changed(MistralSettings{ api_url: 'https://changed' })
	changed := p.settings()
	assert api_url(&changed) == 'https://changed'
	assert log_events(&log).filter(it == 'observe').len == 1
	assert log_events(&log).last() == 'notify'
}

fn prepare_task(log &SharedCell[TestLog], no_key bool, fail_open bool) CompletionTask {
	mut app := App{}
	provider := global(TestServices{ log: log.clone(), no_key: no_key, fail_open: fail_open }, MistralSettings{ api_url: 'https://old', custom_headers: {
		'custom': 'value'
	} }, mut app)
	model := provider.get().default_model() or { panic('missing') }
	task := provider.get().stream_completion(&model, core.LanguageModelRequest{ thread_id: 'thread' }) or { panic(err) }
	provider.get().settings_changed(MistralSettings{ api_url: 'https://new' })
	return task
}

fn run_and_drop(task CompletionTask) {
	mut stream := task.start() or { panic(err) }
	assert (stream.next() or { panic('missing') }).stop_reason == .end_turn
	assert stream.next() == none
}

fn test_completion_snapshot_background_and_native_permit_cleanup() {
	log := shared_cell(TestLog{})
	task := prepare_task(&log, false, false)
	assert log_events(&log).filter(it.starts_with('drop-registry')).len == 0
	run_and_drop(task)
	events := log_events(&log)
	assert events.contains('open:https://old:secret:codestral-latest:thread:value')
	assert events.index('acquire:17:codestral-latest') < events.index('open:https://old:secret:codestral-latest:thread:value')
	assert events.index('background') > events.index('open:https://old:secret:codestral-latest:thread:value')
	assert events.filter(it == 'release:42').len == 1
	assert events.filter(it == 'drop-registry:17').len == 1
}

fn fail_task(task CompletionTask, expected string) {
	if _ := task.start() {
		assert false
	} else {
		assert err.msg() == expected
	}
}

fn test_setup_error_paths_release_permits_without_background() {
	missing := shared_cell(TestLog{})
	fail_task(prepare_task(&missing, true, false), 'NoApiKey: Mistral')
	missing_events := log_events(&missing)
	assert missing_events.filter(it == 'release:42').len == 1
	assert missing_events.filter(it.starts_with('open:')).len == 0
	assert !missing_events.contains('background')
	failed := shared_cell(TestLog{})
	fail_task(prepare_task(&failed, false, true), 'open failed')
	assert log_events(&failed).filter(it == 'release:42').len == 1
	assert !log_events(&failed).contains('background')
}
