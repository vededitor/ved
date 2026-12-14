// vtest vflags: -ownership
module anthropicprovider

import sync.arc

const native_drop = 0
const keys_drop = 1
const auth_drop = 2
const list_drop = 3
const acquire_drop = 4
const permit_drop = 5
const stream_future_drop = 6
const stream_drop = 7
const count_drop = 8
const collect_drop = 9
const request_drop = 10
const context_drop = 11
const usage_drop = 12

struct Trace implements Drop {
mut:
	counters []arc.Atomic[int]
}

fn trace() arc.Arc[Trace] {
	mut values := []arc.Atomic[int]{}
	for _ in 0 .. 24 { values << arc.new_atomic(0) }
	return arc.new(Trace{ counters: values })
}

fn tick(value &arc.Arc[Trace], index int) { value.get().counters[index].add(1) }

fn drop_count(value &arc.Arc[Trace], index int) int { return value.get().counters[index].load() }

@[markused]
fn (mut value Trace) drop() {
	for value.counters.len > 0 { drop_owned(value.counters.pop()) }
	unsafe { value.counters.free() }
}

struct Tracked implements NativeOwner, Drop {
	trace arc.Arc[Trace]
	index int
}

@[markused]
fn (mut value Tracked) drop() {
	tick(&value.trace, value.index)
	value.trace.drop()
}

fn counted_resource(id u64, trace &arc.Arc[Trace]) arc.Arc[Resource] {
	return resource(id, Tracked{ trace: trace.clone(), index: native_drop })
}

fn new_request(trace &arc.Arc[Trace], tools bool) LanguageModelRequest {
	return LanguageModelRequest{
		tools:  if tools {
			[RequestTool{ name: 'tool'.to_owned(), native: payload(Tracked{ trace: trace.clone(), index: request_drop }) }]
		} else {
			[]RequestTool{}
		}
		native: payload(Tracked{ trace: trace.clone(), index: request_drop })
	}
}

struct NativeKeys implements ApiKeyStore, Drop {
	trace arc.Arc[Trace]
	gate  arc.Atomic[bool]
mut:
	url     string
	current ?string
	env     bool
	fail    bool
}

fn (keys &NativeKeys) has_key() bool { return keys.current != none }

fn (keys &NativeKeys) key(url &string) ?string {
	if keys.url != *url { return none }
	return clone_text(keys.current)
}

fn (keys &NativeKeys) is_from_env_var() bool { return keys.env }

fn (keys &NativeKeys) env_var_name() string { return api_key_env_var_name.to_owned() }

fn (mut keys NativeKeys) store(url string, key ?string, credentials arc.Arc[Resource], identity arc.Weak[StateIdentity]) Job[Unit] {
	keys.url = url
	keys.current = key
	tick(&keys.trace, 13)
	return job[Unit](NativeAuth{ trace: keys.trace.clone(), gate: keys.gate.clone(), credentials: credentials, identity: identity, fail: keys.fail })
}

fn (mut keys NativeKeys) load_if_needed(url string, credentials arc.Arc[Resource], identity arc.Weak[StateIdentity]) Job[Unit] {
	keys.url = url
	tick(&keys.trace, 14)
	return job[Unit](NativeAuth{ trace: keys.trace.clone(), gate: keys.gate.clone(), credentials: credentials, identity: identity, fail: keys.fail })
}

fn (mut keys NativeKeys) handle_url_change(url string, credentials arc.Arc[Resource], identity arc.Weak[StateIdentity]) {
	keys.url = url
	tick(&keys.trace, 15)
	drop_owned(credentials)
	drop_owned(identity)
}

@[markused]
fn (mut keys NativeKeys) drop() {
	tick(&keys.trace, keys_drop)
	keys.trace.drop()
	keys.gate.drop()
	if keys.current != none { unsafe { keys.current.free() } }
	unsafe { keys.url.free() }
}

struct NativeAuth implements Future[Unit], Drop {
	trace       arc.Arc[Trace]
	gate        arc.Atomic[bool]
	credentials arc.Arc[Resource]
	identity    arc.Weak[StateIdentity]
	fail        bool
}

fn (mut value NativeAuth) poll() Poll[Unit] {
	if !value.gate.load() { return pending[Unit]() }
	if value.fail {
		return failed[Unit](Failure{ kind: .authenticate, message: 'auth failed'.to_owned() })
	}
	return ready[Unit](Unit{})
}

@[markused]
fn (mut value NativeAuth) drop() {
	tick(&value.trace, auth_drop)
	value.trace.drop()
	value.gate.drop()
	value.credentials.drop()
	value.identity.drop()
}

struct NativeList implements Future[ModelList], Drop {
	trace arc.Arc[Trace]
	gate  arc.Atomic[bool]
	fail  bool
mut:
	capture HttpCapture
	models  []Model
}

fn (mut value NativeList) poll() Poll[ModelList] {
	if !value.gate.load() { return pending[ModelList]() }
	if value.fail {
		return failed[ModelList](Failure{ kind: .native, message: 'list failed'.to_owned() })
	}
	return ready[ModelList](ModelList{ values: take_models(mut value.models) })
}

@[markused]
fn (mut value NativeList) drop() {
	tick(&value.trace, list_drop)
	value.trace.drop()
	value.gate.drop()
	value.capture.drop()
	unsafe { value.models.free() }
}

struct NativePermit implements NativeOwner, Drop {
	trace   arc.Arc[Trace]
	limiter arc.Arc[Resource]
}

@[markused]
fn (mut value NativePermit) drop() {
	tick(&value.trace, permit_drop)
	value.trace.drop()
	value.limiter.drop()
}

struct NativeAcquire implements Future[PermitGranted], Drop {
	trace arc.Arc[Trace]
	gate  arc.Atomic[bool]
	fail  bool
mut:
	limiters []arc.Arc[Resource]
}

fn (mut value NativeAcquire) poll() Poll[PermitGranted] {
	if !value.gate.load() { return pending[PermitGranted]() }
	if value.fail {
		return failed[PermitGranted](Failure{ kind: .native, message: 'limit failed'.to_owned() })
	}
	return ready[PermitGranted](PermitGranted{ permits: [Permit{ native: payload(NativePermit{ trace: value.trace.clone(), limiter: value.limiters.pop() }) }] })
}

@[markused]
fn (mut value NativeAcquire) drop() {
	tick(&value.trace, acquire_drop)
	value.trace.drop()
	value.gate.drop()
	for value.limiters.len > 0 { drop_owned(value.limiters.pop()) }
	unsafe { value.limiters.free() }
}

struct NativeStream implements EventStream, Drop {
	trace arc.Arc[Trace]
mut:
	emitted bool
}

fn (mut stream NativeStream) poll_next() StreamPoll {
	if stream.emitted { return StreamPoll{ state: .ended } }
	stream.emitted = true
	return StreamPoll{ state: .item, events: [StreamEvent{ native: payload(Tracked{ trace: stream.trace.clone(), index: 16 }) }] }
}

@[markused]
fn (mut stream NativeStream) drop() {
	tick(&stream.trace, stream_drop)
	stream.trace.drop()
}

struct NativeOpen implements Future[StreamOpened], Drop {
	trace arc.Arc[Trace]
	gate  arc.Atomic[bool]
	fail  bool
mut:
	capture  HttpCapture
	requests []AnthropicRequest
}

fn (mut value NativeOpen) poll() Poll[StreamOpened] {
	if !value.gate.load() { return pending[StreamOpened]() }
	if value.fail {
		return failed[StreamOpened](Failure{ kind: .native, message: 'stream failed'.to_owned() })
	}
	return ready[StreamOpened](StreamOpened{ streams: [event_stream(NativeStream{ trace: value.trace.clone() })] })
}

@[markused]
fn (mut value NativeOpen) drop() {
	tick(&value.trace, stream_future_drop)
	value.trace.drop()
	value.gate.drop()
	value.capture.drop()
	for value.requests.len > 0 { drop_owned(value.requests.pop()) }
	unsafe { value.requests.free() }
}

struct NativeCount implements Future[CountedTokens], Drop {
	trace arc.Arc[Trace]
	gate  arc.Atomic[bool]
	fail  bool
mut:
	capture  HttpCapture
	requests []AnthropicRequest
}

fn (mut value NativeCount) poll() Poll[CountedTokens] {
	if !value.gate.load() { return pending[CountedTokens]() }
	if value.fail {
		return failed[CountedTokens](Failure{ kind: .native, message: 'count failed'.to_owned() })
	}
	return ready[CountedTokens](CountedTokens{ value: 123 })
}

@[markused]
fn (mut value NativeCount) drop() {
	tick(&value.trace, count_drop)
	value.trace.drop()
	value.gate.drop()
	value.capture.drop()
	for value.requests.len > 0 { drop_owned(value.requests.pop()) }
	unsafe { value.requests.free() }
}

struct NativeCollect implements Future[CompactionResult], Drop {
	trace arc.Arc[Trace]
	gate  arc.Atomic[bool]
	fail  bool
mut:
	stream StreamOwner
}

fn (mut value NativeCollect) poll() Poll[CompactionResult] {
	if !value.gate.load() { return pending[CompactionResult]() }
	if value.fail {
		return failed[CompactionResult](Failure{ kind: .native, message: 'collect failed'.to_owned() })
	}
	return ready[CompactionResult](CompactionResult{
		context: payload(Tracked{ trace: value.trace.clone(), index: context_drop })
		usage:   payload(Tracked{ trace: value.trace.clone(), index: usage_drop })
	})
}

@[markused]
fn (mut value NativeCollect) drop() {
	tick(&value.trace, collect_drop)
	value.trace.drop()
	value.gate.drop()
	value.stream.drop()
}

struct OwnedRequest implements NativeOwner, Drop {
mut:
	values []LanguageModelRequest
}

@[markused]
fn (mut value OwnedRequest) drop() {
	for value.values.len > 0 { drop_owned(value.values.pop()) }
	unsafe { value.values.free() }
}

struct SeenRequest {
	speed   ?string
	url     string
	key     string
	beta    []string
	headers CustomHeaders
}

struct TestRuntime implements Runtime, Drop {
mut:
	trace           arc.Arc[Trace]
	gates           []arc.Atomic[bool]
	configured      AnthropicSettings
	initial_key     ?string
	models          []Model
	observers       []SettingsObserver
	auths           []AuthTask
	scheduled       []StateWeak
	conversions     []RequestConversion
	seen            []SeenRequest
	events          []string
	notifications   []u64
	errors          []Failure
	forced          bool
	fast            bool = true
	binds           bool = true
	per_message     bool = true
	conversion_fail bool
	auth_fail       bool
	list_fail       bool
	acquire_fail    bool
	stream_fail     bool
	count_fail      bool
	collect_fail    bool
}

fn mock_runtime(trace &arc.Arc[Trace]) TestRuntime {
	mut gates := []arc.Atomic[bool]{}
	for _ in 0 .. 6 { gates << arc.new_atomic(true) }
	return TestRuntime{ trace: trace.clone(), gates: gates, initial_key: 'key'.to_owned() }
}

fn (runtime &TestRuntime) settings() AnthropicSettings { return runtime.configured.clone() }

fn (runtime &TestRuntime) supports_fast_mode(id &string) bool { return runtime.fast }

fn (runtime &TestRuntime) binds_thinking_blocks_to_prefix(id &string) bool { return runtime.binds }

fn (runtime &TestRuntime) supports_forced_tool_use(id &string) bool { return runtime.forced }

fn (runtime &TestRuntime) supports_per_message_effort(id &string) bool {
	return runtime.per_message
}

fn (runtime &TestRuntime) request_id(model &Model, tools bool) string {
	if tools {
		if override := model.tool_override { return override.clone() }
	}
	return model.id.clone()
}

fn (runtime &TestRuntime) beta_headers(model &Model) []string {
	return model.extra_beta_headers.clone()
}

fn (runtime &TestRuntime) new_language_model(id string, name string, provider_id string, provider_name string, telemetry string, max_input u64) LanguageModel {
	return LanguageModel{ id: id, name: name, provider_id: provider_id, provider_name: provider_name, telemetry_id: telemetry, max_input_tokens: max_input, native_defaults: [u8(9)] }
}

fn (runtime &TestRuntime) unavailable_error(model &LanguageModel) Failure {
	return Failure{ kind: .unavailable, message: 'unavailable ${model.id}' }
}

fn (runtime &TestRuntime) state_unavailable_error() Failure {
	return Failure{ kind: .state_unavailable, message: 'state closed'.to_owned() }
}

fn (mut runtime TestRuntime) new_state_id() u64 { return 42 }

fn (mut runtime TestRuntime) new_api_key_state(url string, env string) ApiKeyStore {
	assert env == api_key_env_var_name
	drop_owned(env)
	return NativeKeys{ trace: runtime.trace.clone(), gate: runtime.gates[0].clone(), url: url, current: clone_text(runtime.initial_key), fail: runtime.auth_fail }
}

fn (mut runtime TestRuntime) new_rate_limiters() arc.Arc[Resource] {
	return counted_resource(3, &runtime.trace)
}

fn (mut runtime TestRuntime) observe_settings(observer SettingsObserver) {
	runtime.observers << observer
}

fn (mut runtime TestRuntime) detach_auth(task AuthTask) { runtime.auths << task }

fn (mut runtime TestRuntime) schedule_fetch(target StateWeak) { runtime.scheduled << target }

fn (mut runtime TestRuntime) notify(id u64) { runtime.notifications << id }

fn (mut runtime TestRuntime) log_error(failure &Failure) { runtime.errors << failure.clone() }

fn (mut runtime TestRuntime) list_models(http arc.Arc[Resource], url string, key string, headers CustomHeaders) Job[ModelList] {
	runtime.events << 'list'.to_owned()
	return job[ModelList](NativeList{ trace: runtime.trace.clone(), gate: runtime.gates[1].clone(), fail: runtime.list_fail, capture: HttpCapture{ http: http, url: url, key: key, headers: headers }, models: runtime.models.clone() })
}

fn (mut runtime TestRuntime) model_limiter(registry &arc.Arc[Resource], model &string) arc.Arc[Resource] {
	assert registry.get().id == 3
	runtime.events << 'limiter:${*model}'
	return counted_resource(4, &runtime.trace)
}

fn (mut runtime TestRuntime) acquire(limiter arc.Arc[Resource], mode LimitMode) Job[PermitGranted] {
	runtime.events << if mode == .stream {
		'acquire-stream'.to_owned()
	} else {
		'acquire-run'.to_owned()
	}
	return job[PermitGranted](NativeAcquire{ trace: runtime.trace.clone(), gate: runtime.gates[2].clone(), fail: runtime.acquire_fail, limiters: [limiter] })
}

fn (mut runtime TestRuntime) convert_request(input LanguageModelRequest, config RequestConversion) !AnthropicRequest {
	runtime.events << 'convert'.to_owned()
	runtime.conversions << config
	if runtime.conversion_fail {
		drop_owned(input)
		return Failure{ kind: .native, message: 'convert failed'.to_owned() }
	}
	return AnthropicRequest{ speed: 'fast'.to_owned(), native: payload(OwnedRequest{ values: [input] }) }
}

fn (mut runtime TestRuntime) into_count_tokens_request(input AnthropicRequest) AnthropicRequest {
	runtime.events << 'count-request'.to_owned()
	return input
}

fn (mut runtime TestRuntime) into_compact_request(input AnthropicRequest) AnthropicRequest {
	runtime.events << 'compact-request'.to_owned()
	return input
}

fn (mut runtime TestRuntime) stream_completion(http arc.Arc[Resource], url string, key string, input AnthropicRequest, beta []string, headers CustomHeaders) Job[StreamOpened] {
	runtime.events << 'stream'.to_owned()
	runtime.seen << SeenRequest{ speed: clone_text(input.speed), url: url.clone(), key: key.clone(), beta: beta.clone(), headers: headers.clone() }
	return job[StreamOpened](NativeOpen{ trace: runtime.trace.clone(), gate: runtime.gates[3].clone(), fail: runtime.stream_fail, capture: HttpCapture{ http: http, url: url, key: key, beta_headers: beta, headers: headers }, requests: [input] })
}

fn (mut runtime TestRuntime) count_input_tokens(http arc.Arc[Resource], url string, key string, input AnthropicRequest, beta []string, headers CustomHeaders) Job[CountedTokens] {
	runtime.events << 'count'.to_owned()
	runtime.seen << SeenRequest{ speed: clone_text(input.speed), url: url.clone(), key: key.clone(), beta: beta.clone(), headers: headers.clone() }
	return job[CountedTokens](NativeCount{ trace: runtime.trace.clone(), gate: runtime.gates[4].clone(), fail: runtime.count_fail, capture: HttpCapture{ http: http, url: url, key: key, beta_headers: beta, headers: headers }, requests: [input] })
}

fn (mut runtime TestRuntime) background_executor() arc.Arc[Resource] {
	runtime.events << 'executor'.to_owned()
	return counted_resource(5, &runtime.trace)
}

fn (mut runtime TestRuntime) map_events(stream StreamOwner, name string, id string) StreamOwner {
	assert name == provider_name && id == provider_id
	drop_owned(name)
	drop_owned(id)
	runtime.events << 'map'.to_owned()
	return stream
}

fn (mut runtime TestRuntime) stream_in_background(stream StreamOwner, executor arc.Arc[Resource]) StreamOwner {
	assert executor.get().id == 5
	drop_owned(executor)
	runtime.events << 'background'.to_owned()
	return stream
}

fn (mut runtime TestRuntime) collect_compaction_result(stream StreamOwner, name string) Job[CompactionResult] {
	assert name == provider_name
	drop_owned(name)
	runtime.events << 'collect'.to_owned()
	return job[CompactionResult](NativeCollect{ trace: runtime.trace.clone(), gate: runtime.gates[5].clone(), fail: runtime.collect_fail, stream: stream })
}

fn (mut runtime TestRuntime) change_settings() {
	mut observer := runtime.observers.pop()
	observer.changed(mut runtime)
	runtime.observers << observer
}

@[markused]
fn (mut runtime TestRuntime) drop() {
	for runtime.observers.len > 0 { drop_owned(runtime.observers.pop()) }
	for runtime.auths.len > 0 { drop_owned(runtime.auths.pop()) }
	for runtime.scheduled.len > 0 { drop_owned(runtime.scheduled.pop()) }
	for runtime.gates.len > 0 { drop_owned(runtime.gates.pop()) }
	unsafe {
		runtime.observers.free()
		runtime.auths.free()
		runtime.scheduled.free()
		runtime.gates.free()
	}
	if runtime.initial_key != none { unsafe { runtime.initial_key.free() } }
	unsafe {
		runtime.configured.api_url.free()
		runtime.configured.available_models.free()
		runtime.configured.custom_headers.values.free()
		runtime.models.free()
		runtime.conversions.free()
		runtime.seen.free()
		runtime.events.free()
		runtime.notifications.free()
		runtime.errors.free()
	}
	runtime.trace.drop()
}

fn make_provider(mut runtime TestRuntime) Provider {
	return new_provider(counted_resource(1, &runtime.trace), counted_resource(2, &runtime.trace), mut runtime)
}

fn native_model(id string) Model {
	return Model{ id: id.clone(), display_name: id, max_input_tokens: 1000, max_output_tokens: 200, default_temperature: 0.7, supports_images: true }
}

fn install_models(provider &Provider, values []Model) {
	mut cell := acquire(&provider.state)
	cell.value.fetched_models = values
	cell.release()
}

fn offered(provider &Provider, runtime &TestRuntime, id string) LanguageModel {
	return provider.offered_model(&id, runtime) or { panic('missing model') }
}

fn test_compiler_and_native_adapter_smoke() {
	trace := trace()
	mut runtime := mock_runtime(&trace)
	mut provider := make_provider(mut runtime)
	assert provider.id() == 'anthropic' && provider.name() == 'Anthropic' && provider.icon() == .ai_anthropic
	assert provider.is_authenticated()
	weak := provider.state.downgrade()
	provider.drop()
	assert weak.upgrade() == none
	assert drop_count(&trace, keys_drop) == 1
	assert drop_count(&trace, native_drop) == 3
	runtime.change_settings()
	assert runtime.notifications.len == 0
}

fn test_preferred_prefix_lexical_order_and_duplicate_tie() {
	models := [native_model('claude-opus-9'.to_owned()), native_model('claude-sonnet-2'.to_owned()),
		native_model('claude-sonnet-10'.to_owned()),
		Model{ id: 'claude-sonnet-2'.to_owned(), display_name: 'last equal id'.to_owned() }]
	preferred := pick_preferred_model(&models, &['claude-sonnet-', 'claude-opus-']) or { panic('expected preferred') }
	assert preferred.id == 'claude-sonnet-2' && preferred.display_name == 'last equal id'
	assert pick_preferred_model(&models, &['missing']) == none
	assert pick_preferred_model(&[]Model{}, &['claude-']) == none
	fallback := pick_preferred_model(&models, &['missing', 'claude-opus-']) or { panic('fallback') }
	assert fallback.id == 'claude-opus-9'
}

fn test_available_model_defaults_overrides_and_modes() {
	trace := trace()
	mut runtime := mock_runtime(&trace)
	services := RuntimeModels{ runtime: &runtime }
	default := available_model_to_anthropic_model(&AvailableModel{ name: 'custom'.to_owned(), max_tokens: 90 }, &services)
	assert default.display_name == 'custom' && default.max_input_tokens == 90 && default.max_output_tokens == 4096
	assert default.default_temperature == 1.0 && default.mode.kind == .default
	assert default.supports_images && !default.supports_compaction && !default.supports_thinking
	assert default.thinking_types == none && default.tool_override == none
	assert default.extra_beta_headers == [fast_mode_beta_header, thinking_binding_controls_beta_header]
	adaptive := available_model_to_anthropic_model(&AvailableModel{ name: 'adapt'.to_owned(), display_name: 'Adaptive'.to_owned(), max_tokens: 300, max_output_tokens: u64(21), default_temperature: f32(0.25), mode: ModelMode{ kind: .adaptive }, supports_fast_mode: false, tool_override: 'tools'.to_owned() }, &services)
	assert adaptive.display_name == 'Adaptive' && adaptive.max_output_tokens == 21 && adaptive.default_temperature == 0.25
	assert adaptive.supports_thinking && adaptive.supports_adaptive_thinking && !adaptive.supports_speed
	assert adaptive.supported_effort_levels == [Effort.low, .medium, .high, .xhigh, .max]
	assert adaptive.tool_override == ?string('tools')
	thinking := available_model_to_anthropic_model(&AvailableModel{ name: 'thinking'.to_owned(), mode: ModelMode{ kind: .thinking, budget_tokens: u32(73) } }, &services)
	assert thinking.supports_thinking && !thinking.supports_adaptive_thinking && thinking.mode.budget_tokens == ?u32(73)
	assert thinking.supported_effort_levels.len == 0
}

fn test_beta_header_unicode_trim_deduplication_and_exact_case() {
	trace := trace()
	mut runtime := mock_runtime(&trace)
	services := RuntimeModels{ runtime: &runtime }
	first := '\u2003${fast_mode_beta_header}\u00a0'
	second := '\t${thinking_binding_controls_beta_header}\n'
	value := available_model_to_anthropic_model(&AvailableModel{ name: 'custom'.to_owned(), extra_beta_headers: [
		first.clone(),
		second.clone(),
	] }, &services)
	assert value.extra_beta_headers == [first, second]
	assert !contains_trimmed(&['FAST-MODE-2026-02-01'], fast_mode_beta_header)
	assert !contains_trimmed(&['\u200b${fast_mode_beta_header}'], fast_mode_beta_header)
	mut disabled := mock_runtime(&trace)
	disabled.fast = false
	disabled.binds = false
	plain := available_model_to_anthropic_model(&AvailableModel{ name: 'plain'.to_owned() }, &RuntimeModels{ runtime: &disabled })
	assert plain.extra_beta_headers.len == 0
	assert reserved_header_names == ['X-Api-Key', 'Anthropic-Version', 'Anthropic-Beta']
}

fn test_language_model_production_suffix_capabilities_and_defaults() {
	trace := trace()
	mut runtime := mock_runtime(&trace)
	runtime.forced = true
	value := language_model(&Model{
		id:                      '${fable_model_id_prefix}-latest'
		display_name:            'Fable'.to_owned()
		max_input_tokens:        300000
		max_output_tokens:       777
		supports_images:         true
		supports_thinking:       true
		supports_speed:          true
		supports_compaction:     true
		supported_effort_levels: [Effort.low, .medium, .high, .xhigh, .max]
	}, &RuntimeModels{ runtime: &runtime })
	assert value.provider_id == provider_id && value.provider_name == provider_name
	assert value.telemetry_id == 'anthropic/${fable_model_id_prefix}-latest' && value.max_input_tokens == 300000
	assert value.supports_tools && value.supports_streaming_tools && value.supports_images
	assert value.tool_choice_support.auto && value.tool_choice_support.none && value.tool_choice_support.any
	assert value.supports_thinking && value.supports_fast_mode && !value.supports_ultrafast_mode
	assert value.refusal_fallback_model_id == ?string(fable_fallback_model_id)
	assert value.supports_server_side_compaction && value.supports_explicit_compaction && value.supports_explicit_compaction_output_limit
	assert value.minimum_explicit_compaction_input_tokens == ?u64(min_compaction_trigger_tokens) && value.max_output_tokens == ?u64(777)
	assert value.native_defaults == [u8(9)]
	assert value.supported_effort_levels.len == 5
	assert value.supported_effort_levels[3].name == 'XHigh' && value.supported_effort_levels[3].value == 'xhigh'
	for index in 0 .. 5 {
		assert value.supported_effort_levels[index].is_default == (index == 2)
		assert value.supported_effort_levels[index].supports_disabling_thinking == none
	}
	base := native_model('plain'.to_owned())
	plain := language_model(&base, &RuntimeModels{ runtime: &runtime })
	assert plain.refusal_fallback_model_id == none && plain.minimum_explicit_compaction_input_tokens == none
}

fn test_models_merge_sorted_order_and_fetched_only_defaults() {
	trace := trace()
	mut runtime := mock_runtime(&trace)
	runtime.configured = AnthropicSettings{ available_models: [
		AvailableModel{ name: 'claude-sonnet-99'.to_owned(), display_name: 'User only'.to_owned() },
		AvailableModel{ name: 'claude-sonnet-2'.to_owned(), display_name: 'Override'.to_owned(), max_tokens: 42 },
	] }
	provider := make_provider(mut runtime)
	assert provider.default_model(&runtime) == none && provider.default_fast_model(&runtime) == none
	assert provider.recommended_models(&runtime).len == 0
	install_models(&provider, [native_model('claude-haiku-1'.to_owned()),
		native_model('claude-sonnet-2'.to_owned()), native_model('aaa'.to_owned())])
	default := provider.default_model(&runtime) or { panic('default') }
	fast := provider.default_fast_model(&runtime) or { panic('fast') }
	assert default.id == 'claude-sonnet-2' && default.name == 'Override' && default.max_input_tokens == 42
	assert fast.id == 'claude-haiku-1'
	recommended := provider.recommended_models(&runtime)
	assert recommended.len == 1 && recommended[0].id == default.id
	provided := provider.provided_models(&runtime)
	assert provided.len == 4 && provided[0].id == 'aaa' && provided[3].id == 'claude-sonnet-99'
	absent_id := 'absent'
	assert provider.offered_model(&absent_id, &runtime) == none
	if _ := provider.config(&LanguageModel{ id: 'absent'.to_owned() }, &runtime) {
		assert false
	} else {
		assert err is Failure
		assert err.msg() == 'unavailable absent'
	}
}

fn test_api_settings_configuration_and_confirmation() {
	trace := trace()
	mut runtime := mock_runtime(&trace)
	assert api_url(&runtime) == default_api_url
	runtime.configured = AnthropicSettings{ api_url: 'https://custom.invalid'.to_owned() }
	provider := make_provider(mut runtime)
	assert provider.api_key(&runtime) == ?string('key')
	view := provider.settings_view() or { panic('view') }
	assert view.has_key && !view.from_env && view.env_var_name == 'ANTHROPIC_API_KEY'
	assert view.settings_url == 'https://console.anthropic.com/settings/keys'
	confirmation := provider.fast_mode_confirmation() or { panic('confirmation') }
	assert confirmation.title == 'Enable Fast Mode for Anthropic?'
	assert confirmation.message.contains('Priority Tier commitment')
	mut observable := provider.observable_entity() or { panic('observable') }
	assert observable.is_authenticated()
	observable.drop()
}

fn test_authenticate_pending_success_fetch_and_weak_release() {
	trace := trace()
	mut runtime := mock_runtime(&trace)
	runtime.gates[0].store(false)
	runtime.models = [native_model('claude-sonnet-4'.to_owned())]
	mut provider := make_provider(mut runtime)
	weak := provider.state.downgrade()
	mut task := provider.authenticate(mut runtime)
	assert task.poll(mut runtime).state == .pending && runtime.scheduled.len == 0
	assert drop_count(&trace, auth_drop) == 0
	runtime.gates[0].store(true)
	assert task.poll(mut runtime).state == .ready && runtime.scheduled.len == 1
	assert drop_count(&trace, auth_drop) == 1
	assert provider.state.poll_fetch_models(mut runtime)
	models := provider.state.fetched_models()
	assert models.len == 1 && models[0].id == 'claude-sonnet-4'
	assert runtime.notifications == [u64(42)] && drop_count(&trace, list_drop) == 1
	task.drop()
	provider.drop()
	assert weak.upgrade() == none
	assert drop_count(&trace, keys_drop) == 1 && drop_count(&trace, native_drop) == 3
}

fn test_set_api_key_clears_models_and_only_present_success_fetches() {
	trace := trace()
	mut runtime := mock_runtime(&trace)
	mut provider := make_provider(mut runtime)
	install_models(&provider, [native_model('old'.to_owned())])
	mut remove := provider.set_api_key(none, mut runtime)
	assert provider.state.fetched_models().len == 0 && !provider.is_authenticated()
	assert remove.poll(mut runtime).state == .ready && runtime.scheduled.len == 0
	mut install := provider.set_api_key('new'.to_owned(), mut runtime)
	assert install.poll(mut runtime).state == .ready && runtime.scheduled.len == 1
	assert provider.api_key(&runtime) == ?string('new') && drop_count(&trace, 13) == 2
	remove.drop()
	install.drop()
	weak := provider.state.downgrade()
	provider.drop()
	assert weak.upgrade() == none
}

fn test_auth_failure_and_cancellation_release_native_credentials() {
	trace := trace()
	mut runtime := mock_runtime(&trace)
	runtime.auth_fail = true
	mut provider := make_provider(mut runtime)
	mut failed_auth := provider.authenticate(mut runtime)
	result := failed_auth.poll(mut runtime)
	assert result.state == .failed && result.failure.kind == .authenticate && runtime.scheduled.len == 0
	runtime.gates[0].store(false)
	mut cancelled := provider.authenticate(mut runtime)
	assert cancelled.poll(mut runtime).state == .pending
	credential := provider.state.inner.get().value.credentials.downgrade()
	provider.drop()
	mut retained := credential.upgrade() or { panic('pending auth must retain credentials') }
	assert retained.strong_count() == 2
	retained.drop()
	cancelled.drop()
	failed_auth.drop()
	assert credential.upgrade() == none
	assert drop_count(&trace, auth_drop) == 2
}

fn test_fetch_missing_key_and_state_closure_errors() {
	trace := trace()
	mut runtime := mock_runtime(&trace)
	runtime.initial_key = none
	mut provider := make_provider(mut runtime)
	provider.refresh_models(mut runtime)
	assert runtime.scheduled.len == 0
	mut missing := provider.state.fetch_models(&runtime)
	result := missing.poll(mut runtime)
	assert result.state == .failed && result.failure.message == 'cannot fetch Anthropic models without an API key'
	assert runtime.events.len == 0
	mut install := provider.set_api_key('key'.to_owned(), mut runtime)
	install.drop()
	runtime.gates[1].store(false)
	mut task := provider.state.fetch_models(&runtime)
	assert task.poll(mut runtime).state == .pending
	weak := provider.state.downgrade()
	provider.drop()
	assert weak.upgrade() == none
	runtime.gates[1].store(true)
	closed := task.poll(mut runtime)
	assert closed.state == .failed && closed.failure.kind == .state_unavailable
	assert runtime.notifications.len == 0 && drop_count(&trace, list_drop) == 1
}

fn test_refresh_replaces_pending_fetch_records_error_and_clears_it() {
	trace := trace()
	mut runtime := mock_runtime(&trace)
	runtime.gates[1].store(false)
	mut provider := make_provider(mut runtime)
	provider.refresh_models(mut runtime)
	assert !provider.state.poll_fetch_models(mut runtime)
	assert drop_count(&trace, list_drop) == 0
	provider.refresh_models(mut runtime)
	assert drop_count(&trace, list_drop) == 1
	runtime.list_fail = true
	runtime.gates[1].store(true)
	assert provider.state.poll_fetch_models(mut runtime)
	assert provider.state.last_fetch_error() == ?string('list failed')
	assert runtime.errors.len == 1 && runtime.errors[0].message == 'list failed'
	runtime.list_fail = false
	runtime.models = [native_model('fresh'.to_owned())]
	provider.refresh_models(mut runtime)
	assert provider.state.poll_fetch_models(mut runtime)
	assert provider.state.last_fetch_error() == none
	assert provider.state.fetched_models()[0].id == 'fresh'
	assert drop_count(&trace, list_drop) == 3
	weak := provider.state.downgrade()
	provider.drop()
	assert weak.upgrade() == none
}

fn test_settings_observer_always_handles_url_and_only_changes_authenticate() {
	trace := trace()
	mut runtime := mock_runtime(&trace)
	mut provider := make_provider(mut runtime)
	install_models(&provider, [native_model('old'.to_owned())])
	runtime.change_settings()
	assert drop_count(&trace, 15) == 1 && runtime.notifications.len == 1 && runtime.auths.len == 0
	assert provider.state.fetched_models().len == 1
	runtime.configured = AnthropicSettings{ api_url: 'https://second.invalid'.to_owned() }
	runtime.change_settings()
	assert drop_count(&trace, 15) == 2 && runtime.notifications.len == 2 && runtime.auths.len == 1
	assert provider.state.fetched_models().len == 0
	mut auth := runtime.auths.pop()
	assert auth.poll(mut runtime).state == .ready && runtime.scheduled.len == 1
	auth.drop()
	weak := provider.state.downgrade()
	provider.drop()
	assert weak.upgrade() == none
	runtime.change_settings()
	assert runtime.notifications.len == 2
}

fn test_auth_success_after_state_closed_preserves_original_result() {
	trace := trace()
	mut runtime := mock_runtime(&trace)
	runtime.gates[0].store(false)
	mut provider := make_provider(mut runtime)
	mut task := provider.authenticate(mut runtime)
	weak := provider.state.downgrade()
	provider.drop()
	assert weak.upgrade() == none
	runtime.gates[0].store(true)
	assert task.poll(mut runtime).state == .ready && runtime.scheduled.len == 0
	assert drop_count(&trace, auth_drop) == 1 && drop_count(&trace, native_drop) == 3
}

fn rich_model(speed bool, compact bool) Model {
	return Model{ id: 'main'.to_owned(), display_name: 'Main'.to_owned(), max_input_tokens: 900, max_output_tokens: 456, default_temperature: 0.4, mode: ModelMode{ kind: .adaptive }, thinking_types: ThinkingTypes{ native: [u8(7)] }, supports_thinking: true, supports_adaptive_thinking: true, supports_images: true, supports_speed: speed, supports_compaction: compact, tool_override: 'tool-model'.to_owned(), extra_beta_headers: ['beta'.to_owned()] }
}

fn test_stream_preserves_captures_waits_for_permit_and_retains_it_until_drop() {
	trace := trace()
	mut runtime := mock_runtime(&trace)
	runtime.configured = AnthropicSettings{ api_url: 'https://first.invalid'.to_owned(), custom_headers: CustomHeaders{ values: [Header{ name: 'Extra'.to_owned(), value: 'original'.to_owned() }] } }
	runtime.gates[2].store(false)
	runtime.gates[3].store(false)
	provider := make_provider(mut runtime)
	install_models(&provider, [rich_model(false, true)])
	model := offered(&provider, &runtime, 'main'.to_owned())
	mut task := provider.stream_completion(&model, new_request(&trace, true), mut runtime)
	assert runtime.conversions.len == 1
	assert runtime.conversions[0].request_id == 'tool-model' && runtime.conversions[0].thinking_types == none
	assert runtime.conversions[0].mode.kind == .adaptive && runtime.conversions[0].max_output_tokens == 456
	assert runtime.conversions[0].temperature == f32(0.4) && runtime.conversions[0].supports_per_message_effort
	assert runtime.conversions[0].automatic_prompt_cache && runtime.conversions[0].provider_id == 'anthropic'
	assert task.poll(mut runtime).state == .pending && runtime.seen.len == 0
	runtime.configured = AnthropicSettings{ api_url: 'https://changed.invalid'.to_owned() }
	runtime.gates[2].store(true)
	assert task.poll(mut runtime).state == .pending && runtime.seen.len == 1
	assert runtime.seen[0].url == 'https://first.invalid' && runtime.seen[0].key == 'key'
	assert runtime.seen[0].speed == none && runtime.seen[0].beta == ['beta']
	assert runtime.seen[0].headers.values[0].value == 'original'
	assert drop_count(&trace, permit_drop) == 0 && drop_count(&trace, request_drop) == 0
	runtime.gates[3].store(true)
	mut result := task.poll(mut runtime)
	assert result.state == .ready
	mut opened := result.take()
	mut stream := opened.streams.pop()
	assert drop_count(&trace, stream_future_drop) == 1 && drop_count(&trace, request_drop) == 2
	task.drop()
	assert drop_count(&trace, permit_drop) == 0 && drop_count(&trace, stream_drop) == 0
	item := stream.poll_next()
	assert item.state == .item
	drop_owned(item)
	assert drop_count(&trace, 16) == 1
	assert stream.poll_next().state == .ended
	stream.drop()
	assert drop_count(&trace, permit_drop) == 1 && drop_count(&trace, stream_drop) == 1
	assert runtime.events == ['limiter:main', 'convert', 'executor', 'acquire-stream', 'stream',
		'map', 'background']
}

fn test_stream_no_tools_keeps_thinking_and_supported_speed() {
	trace := trace()
	mut runtime := mock_runtime(&trace)
	provider := make_provider(mut runtime)
	install_models(&provider, [rich_model(true, true)])
	model := offered(&provider, &runtime, 'main'.to_owned())
	mut task := provider.stream_completion(&model, new_request(&trace, false), mut runtime)
	assert runtime.conversions[0].request_id == 'main'
	thinking := runtime.conversions[0].thinking_types or { panic('thinking retained') }
	assert thinking.native == [u8(7)]
	mut result := task.poll(mut runtime)
	assert result.state == .ready
	assert runtime.seen[0].speed == ?string('fast')
	drop_owned(result)
	assert drop_count(&trace, permit_drop) == 1 && drop_count(&trace, stream_drop) == 1
}

fn test_stream_missing_key_and_conversion_error_order() {
	trace := trace()
	mut runtime := mock_runtime(&trace)
	runtime.initial_key = none
	provider := make_provider(mut runtime)
	install_models(&provider, [rich_model(false, true)])
	model := offered(&provider, &runtime, 'main'.to_owned())
	mut missing := provider.stream_completion(&model, new_request(&trace, false), mut runtime)
	result := missing.poll(mut runtime)
	assert result.state == .failed && result.failure.kind == .no_api_key && result.failure.provider == 'Anthropic'
	assert runtime.seen.len == 0 && drop_count(&trace, permit_drop) == 1 && drop_count(&trace, request_drop) == 1
	runtime.conversion_fail = true
	runtime.events.clear()
	mut failure := provider.stream_completion(&model, new_request(&trace, false), mut runtime)
	failed := failure.poll(mut runtime)
	assert failed.state == .failed && failed.failure.message == 'convert failed'
	assert runtime.events == ['limiter:main', 'convert']
	assert drop_count(&trace, request_drop) == 2
}

fn test_unavailable_model_rejects_all_requests_and_drops_inputs() {
	trace := trace()
	mut runtime := mock_runtime(&trace)
	provider := make_provider(mut runtime)
	absent := LanguageModel{ id: 'absent'.to_owned() }
	mut stream := provider.stream_completion(&absent, new_request(&trace, false), mut runtime)
	mut count := provider.count_input_tokens(&absent, new_request(&trace, false), mut runtime)
	mut compact := provider.compact(&absent, new_request(&trace, false), mut runtime)
	assert stream.poll(mut runtime).failure.kind == .unavailable
	assert count.poll(mut runtime).failure.kind == .unavailable
	assert compact.poll(mut runtime).failure.kind == .unavailable
	assert runtime.events.len == 0 && drop_count(&trace, request_drop) == 3
}

fn test_count_conversion_error_is_delayed_until_permit_before_missing_key() {
	trace := trace()
	mut runtime := mock_runtime(&trace)
	runtime.initial_key = none
	runtime.conversion_fail = true
	runtime.gates[2].store(false)
	provider := make_provider(mut runtime)
	install_models(&provider, [rich_model(false, true)])
	model := offered(&provider, &runtime, 'main'.to_owned())
	mut task := provider.count_input_tokens(&model, new_request(&trace, true), mut runtime)
	assert task.poll(mut runtime).state == .pending
	assert runtime.events == ['limiter:main', 'convert', 'acquire-run']
	runtime.gates[2].store(true)
	result := task.poll(mut runtime)
	assert result.state == .failed && result.failure.message == 'convert failed'
	assert runtime.seen.len == 0 && drop_count(&trace, permit_drop) == 1 && drop_count(&trace, request_drop) == 2
}

fn test_count_keeps_speed_and_releases_permit_on_completion() {
	trace := trace()
	mut runtime := mock_runtime(&trace)
	runtime.gates[4].store(false)
	provider := make_provider(mut runtime)
	install_models(&provider, [rich_model(false, true)])
	model := offered(&provider, &runtime, 'main'.to_owned())
	mut task := provider.count_input_tokens(&model, new_request(&trace, false), mut runtime)
	assert task.poll(mut runtime).state == .pending
	assert runtime.seen[0].speed == ?string('fast') && runtime.conversions[0].request_id == 'main'
	assert runtime.conversions[0].thinking_types != none && drop_count(&trace, permit_drop) == 0
	runtime.gates[4].store(true)
	mut result := task.poll(mut runtime)
	assert result.state == .ready
	assert result.take().value == ?u64(123)
	assert drop_count(&trace, count_drop) == 1 && drop_count(&trace, permit_drop) == 1 && drop_count(&trace, request_drop) == 1
	assert runtime.events == ['limiter:main', 'convert', 'acquire-run', 'count-request', 'count']
}

fn test_count_missing_key_after_request_transform_and_native_failure() {
	trace := trace()
	mut runtime := mock_runtime(&trace)
	runtime.initial_key = none
	provider := make_provider(mut runtime)
	install_models(&provider, [rich_model(false, true)])
	model := offered(&provider, &runtime, 'main'.to_owned())
	mut missing := provider.count_input_tokens(&model, new_request(&trace, false), mut runtime)
	assert missing.poll(mut runtime).failure.kind == .no_api_key
	assert runtime.events == ['limiter:main', 'convert', 'acquire-run', 'count-request']
	assert drop_count(&trace, request_drop) == 1 && drop_count(&trace, permit_drop) == 1
	mut auth := provider.set_api_key('key'.to_owned(), mut runtime)
	auth.drop()
	install_models(&provider, [rich_model(false, true)])
	runtime.count_fail = true
	mut task := provider.count_input_tokens(&model, new_request(&trace, false), mut runtime)
	assert task.poll(mut runtime).failure.message == 'count failed'
	assert drop_count(&trace, count_drop) == 1 && drop_count(&trace, permit_drop) == 2
}

fn test_compaction_capability_rejection_precedes_conversion() {
	trace := trace()
	mut runtime := mock_runtime(&trace)
	provider := make_provider(mut runtime)
	install_models(&provider, [rich_model(false, false)])
	model := offered(&provider, &runtime, 'main'.to_owned())
	mut task := provider.compact(&model, new_request(&trace, true), mut runtime)
	result := task.poll(mut runtime)
	assert result.state == .failed && result.failure.message == 'this Anthropic model does not support explicit compaction'
	assert runtime.events == ['limiter:main'] && drop_count(&trace, request_drop) == 2
}

fn test_compaction_keeps_thinking_ignores_tool_override_and_holds_permit_through_collection() {
	trace := trace()
	mut runtime := mock_runtime(&trace)
	runtime.gates[5].store(false)
	provider := make_provider(mut runtime)
	install_models(&provider, [rich_model(false, true)])
	model := offered(&provider, &runtime, 'main'.to_owned())
	mut task := provider.compact(&model, new_request(&trace, true), mut runtime)
	assert runtime.conversions[0].request_id == 'main' && runtime.conversions[0].thinking_types != none
	assert task.poll(mut runtime).state == .pending
	assert runtime.seen[0].speed == none && drop_count(&trace, permit_drop) == 0
	assert drop_count(&trace, stream_drop) == 0 && drop_count(&trace, request_drop) == 2
	assert runtime.events == ['limiter:main', 'convert', 'compact-request', 'executor', 'acquire-run',
		'stream', 'map', 'background', 'collect']
	runtime.gates[5].store(true)
	mut result := task.poll(mut runtime)
	assert result.state == .ready
	assert drop_count(&trace, collect_drop) == 1 && drop_count(&trace, stream_drop) == 1 && drop_count(&trace, permit_drop) == 1
	assert drop_count(&trace, context_drop) == 0 && drop_count(&trace, usage_drop) == 0
	drop_owned(result)
	assert drop_count(&trace, context_drop) == 1 && drop_count(&trace, usage_drop) == 1
}

fn test_compaction_collection_error_and_cancellation_destroy_stream_and_permit() {
	trace := trace()
	mut runtime := mock_runtime(&trace)
	runtime.collect_fail = true
	provider := make_provider(mut runtime)
	install_models(&provider, [rich_model(true, true)])
	model := offered(&provider, &runtime, 'main'.to_owned())
	mut failed := provider.compact(&model, new_request(&trace, false), mut runtime)
	result := failed.poll(mut runtime)
	assert result.state == .failed && result.failure.message == 'collect failed'
	assert runtime.seen[0].speed == ?string('fast')
	assert drop_count(&trace, collect_drop) == 1 && drop_count(&trace, stream_drop) == 1 && drop_count(&trace, permit_drop) == 1
	runtime.collect_fail = false
	runtime.gates[5].store(false)
	mut cancelled := provider.compact(&model, new_request(&trace, false), mut runtime)
	assert cancelled.poll(mut runtime).state == .pending
	cancelled.drop()
	assert drop_count(&trace, collect_drop) == 2 && drop_count(&trace, stream_drop) == 2 && drop_count(&trace, permit_drop) == 2
}

fn test_stream_and_count_cancellation_release_owned_native_futures() {
	trace := trace()
	mut runtime := mock_runtime(&trace)
	runtime.gates[3].store(false)
	runtime.gates[4].store(false)
	mut provider := make_provider(mut runtime)
	install_models(&provider, [rich_model(true, true)])
	model := offered(&provider, &runtime, 'main'.to_owned())
	http := provider.http.downgrade()
	mut stream := provider.stream_completion(&model, new_request(&trace, false), mut runtime)
	mut count := provider.count_input_tokens(&model, new_request(&trace, false), mut runtime)
	assert stream.poll(mut runtime).state == .pending && count.poll(mut runtime).state == .pending
	provider.drop()
	mut retained := http.upgrade() or { panic('pending HTTP jobs retain client') }
	assert retained.strong_count() == 3
	retained.drop()
	stream.drop()
	assert drop_count(&trace, stream_future_drop) == 1 && drop_count(&trace, permit_drop) == 1
	count.drop()
	assert drop_count(&trace, count_drop) == 1 && drop_count(&trace, permit_drop) == 2
	assert http.upgrade() == none && drop_count(&trace, request_drop) == 2
}

fn test_limiter_failure_and_pre_acquire_cancellation_release_unstarted_requests() {
	trace := trace()
	mut runtime := mock_runtime(&trace)
	runtime.acquire_fail = true
	provider := make_provider(mut runtime)
	install_models(&provider, [rich_model(true, true)])
	model := offered(&provider, &runtime, 'main'.to_owned())
	mut failure := provider.stream_completion(&model, new_request(&trace, false), mut runtime)
	assert failure.poll(mut runtime).failure.message == 'limit failed'
	assert runtime.seen.len == 0 && drop_count(&trace, request_drop) == 1 && drop_count(&trace, permit_drop) == 0
	runtime.acquire_fail = false
	runtime.gates[2].store(false)
	mut cancelled := provider.stream_completion(&model, new_request(&trace, false), mut runtime)
	assert cancelled.poll(mut runtime).state == .pending
	cancelled.drop()
	assert drop_count(&trace, acquire_drop) == 2 && drop_count(&trace, request_drop) == 2
	assert drop_count(&trace, permit_drop) == 0 && runtime.seen.len == 0
}

fn test_native_stream_error_cancels_stream_and_compaction_permits() {
	trace := trace()
	mut runtime := mock_runtime(&trace)
	runtime.stream_fail = true
	provider := make_provider(mut runtime)
	install_models(&provider, [rich_model(true, true)])
	model := offered(&provider, &runtime, 'main'.to_owned())
	mut stream := provider.stream_completion(&model, new_request(&trace, false), mut runtime)
	mut compact := provider.compact(&model, new_request(&trace, false), mut runtime)
	assert stream.poll(mut runtime).failure.message == 'stream failed'
	assert compact.poll(mut runtime).failure.message == 'stream failed'
	assert drop_count(&trace, stream_future_drop) == 2 && drop_count(&trace, permit_drop) == 2 && drop_count(&trace, request_drop) == 2
	assert drop_count(&trace, stream_drop) == 0 && drop_count(&trace, collect_drop) == 0
}

fn test_fetch_error_uses_alternate_native_format_and_releases_weak_update() {
	trace := trace()
	mut runtime := mock_runtime(&trace)
	mut provider := make_provider(mut runtime)
	weak := provider.state.downgrade()
	record_fetch_result(&weak, Failure{ message: 'outer'.to_owned(), alternate_message: 'outer: inner'.to_owned() }, mut runtime)
	assert provider.state.last_fetch_error() == ?string('outer: inner')
	assert runtime.errors.len == 1 && runtime.errors[0].message == 'outer'
	assert runtime.errors[0].alternate_message == ?string('outer: inner')
	provider.drop()
	assert weak.upgrade() == none
}
