// vtest vflags: -ownership
// SPDX-License-Identifier: GPL-3.0-or-later
module lmstudioprovider

import modules.llm.providers.googlecompletion as core

struct TestProbe {
mut:
	operations            []string
	models                []ModelEntry
	model_error           ?TaskError
	model_pending         bool
	disabled              bool
	requested_urls        []string
	requested_keys        []string
	requested_headers     []map[string]string
	requests              []ChatCompletionRequest
	patches               []SettingsPatch
	logged                []string
	opened                []string
	models_dropped        int
	keys_dropped          int
	tasks_dropped         int
	tasks_cancelled       int
	subscriptions_dropped int
	key_states_dropped    int
	registries_dropped    int
	limiters_dropped      int
	permits_released      int
	streams_dropped       int
	fail_stream           bool
}

struct TestKeyData {
mut:
	snapshot KeySnapshot
	stored   ?string
	loading  bool
}

struct ScheduledEntry {
	id int
mut:
	jobs      []FetchJob
	cancelled bool
}

struct TestQueue {
mut:
	next_id  int
	fetch    []ScheduledEntry
	detached []DetachedFetchTask
	keys     []KeyTask
	changes  []KeyChangeTask
}

struct TestServices {
	probe SharedCell[TestProbe]
	queue SharedCell[TestQueue]
	key   SharedCell[TestKeyData]
}

fn record(probe &SharedCell[TestProbe], operation string) {
	mut guard := write_recover(probe)
	mut data := unsafe { guard.get() }
	data.operations << operation
	guard.drop()
}

struct TestBackend implements Drop {
	probe SharedCell[TestProbe]
	key   SharedCell[TestKeyData]
}

fn (backend &TestBackend) snapshot() KeySnapshot {
	mut guard := read_recover(&backend.key)
	defer { guard.drop() }
	return guard.get().snapshot.clone()
}

fn (backend &TestBackend) key(url &string) ?string {
	snapshot := backend.snapshot()
	if snapshot.url == *url || snapshot.from_env { return clone_optional(snapshot.key) }
	return none
}

fn (backend &TestBackend) store(url &string, key ?string) KeyFuture {
	record(&backend.probe, 'store:' + *url)
	current := backend.snapshot()
	if current.url != *url && !current.from_env {
		mut guard := write_recover(&backend.key)
		mut state := unsafe { guard.get() }
		state.snapshot = KeySnapshot{ url: url.clone() }
		state.loading = false
		guard.drop()
	}
	return TestKeyFuture{ probe: backend.probe.clone(), key: backend.key.clone(), url: url.clone(), desired: clone_optional(key), store: true, from_env: current.from_env }
}

fn (backend &TestBackend) load_if_needed(url &string, disabled bool) KeyFuture {
	record(&backend.probe, 'load:' + *url)
	mut probe := write_recover(&backend.probe)
	mut log := unsafe { probe.get() }
	log.disabled = disabled
	probe.drop()
	mut guard := write_recover(&backend.key)
	mut state := unsafe { guard.get() }
	if state.snapshot.url != *url || state.snapshot.key == none {
		state.snapshot = KeySnapshot{ url: url.clone() }
		state.loading = true
	}
	guard.drop()
	return TestKeyFuture{ probe: backend.probe.clone(), key: backend.key.clone(), url: url.clone() }
}

fn (backend &TestBackend) handle_url_change(url &string) {
	record(&backend.probe, 'url:' + *url)
	mut guard := write_recover(&backend.key)
	mut state := unsafe { guard.get() }
	if state.snapshot.url != *url && !state.snapshot.from_env {
		state.snapshot = KeySnapshot{ url: url.clone() }
		state.loading = true
	}
	guard.drop()
}

fn (mut backend TestBackend) drop() {
	mut guard := write_recover(&backend.probe)
	mut probe := unsafe { guard.get() }
	probe.key_states_dropped++
	guard.drop()
	backend.key.drop()
	backend.probe.drop()
}

struct TestKeyFuture implements Drop {
	probe    SharedCell[TestProbe]
	key      SharedCell[TestKeyData]
	url      string
	desired  ?string
	store    bool
	from_env bool
}

fn (mut future TestKeyFuture) poll() TaskOutcome {
	if future.store {
		if future.from_env {
			return TaskOutcome{ status: .failure, error_value: TaskError{ message: 'environment key cannot be stored' } }
		}
		mut guard := write_recover(&future.key)
		mut state := unsafe { guard.get() }
		if state.snapshot.url == future.url {
			state.snapshot = KeySnapshot{ url: future.url.clone(), key: clone_optional(future.desired) }
			state.loading = false
		}
		guard.drop()
		return TaskOutcome{ status: .success }
	}
	mut guard := read_recover(&future.key)
	pending := guard.get().loading
	guard.drop()
	return TaskOutcome{ status: if pending { TaskStatus.pending } else { TaskStatus.success } }
}

fn (mut future TestKeyFuture) drop() {
	mut guard := write_recover(&future.probe)
	mut probe := unsafe { guard.get() }
	probe.keys_dropped++
	guard.drop()
	future.key.drop()
	future.probe.drop()
	unsafe { future.url.free() }
	if value := future.desired { unsafe { value.free() } }
}

struct TestModelsFuture implements Drop {
	probe   SharedCell[TestProbe]
	models  []ModelEntry
	problem ?TaskError
}

fn (mut future TestModelsFuture) poll() ModelsPoll {
	mut guard := read_recover(&future.probe)
	pending := guard.get().model_pending
	guard.drop()
	if pending { return ModelsPoll{} }
	if problem := future.problem {
		return ModelsPoll{ outcome: TaskOutcome{ status: .failure, error_value: problem.clone() } }
	}
	return ModelsPoll{ outcome: TaskOutcome{ status: .success }, models: future.models.clone() }
}

fn (mut future TestModelsFuture) drop() {
	mut guard := write_recover(&future.probe)
	mut probe := unsafe { guard.get() }
	probe.models_dropped++
	guard.drop()
	future.probe.drop()
	future.models.clear()
	unsafe { future.models.free() }
	if problem := future.problem { drop_owned(problem) }
}

struct TestScheduled implements Drop {
	probe SharedCell[TestProbe]
	queue SharedCell[TestQueue]
	id    int
}

fn (mut scheduled TestScheduled) drop() {
	mut guard := write_recover(&scheduled.queue)
	mut queue := unsafe { guard.get() }
	mut cancelled := false
	for mut entry in queue.fetch {
		if entry.id == scheduled.id {
			cancelled = entry.jobs.len > 0
			entry.jobs.clear()
			entry.cancelled = true
			break
		}
	}
	guard.drop()
	mut log := write_recover(&scheduled.probe)
	mut probe := unsafe { log.get() }
	probe.tasks_dropped++
	if cancelled { probe.tasks_cancelled++ }
	log.drop()
	scheduled.queue.drop()
	scheduled.probe.drop()
}

struct TestSubscription implements Drop {
	probe SharedCell[TestProbe]
}

fn (mut subscription TestSubscription) drop() {
	mut guard := write_recover(&subscription.probe)
	mut probe := unsafe { guard.get() }
	probe.subscriptions_dropped++
	guard.drop()
	subscription.probe.drop()
}

fn (services &TestServices) initial_key_state(url &string, env &string, state WeakCell[State]) ApiKeyState {
	assert *env == api_key_env_var_name
	record(&services.probe, 'initial-key')
	mut guard := write_recover(&services.key)
	mut data := unsafe { guard.get() }
	data.snapshot = KeySnapshot{ url: url.clone() }
	guard.drop()
	drop_owned(state)
	return api_key_state(TestBackend{ probe: services.probe.clone(), key: services.key.clone() })
}

fn (services &TestServices) observe_settings(state WeakCell[State]) Subscription {
	drop_owned(state)
	record(&services.probe, 'observe-settings')
	return TestSubscription{ probe: services.probe.clone() }
}

fn (services &TestServices) observe_state(state WeakCell[State], view WeakCell[ConfigurationView]) {
	drop_owned(state)
	drop_owned(view)
	record(&services.probe, 'observe-state')
}

fn (services &TestServices) schedule_fetch(job FetchJob) ScheduledTask {
	record(&services.probe, 'schedule-fetch')
	mut guard := write_recover(&services.queue)
	mut queue := unsafe { guard.get() }
	id := queue.next_id
	queue.next_id++
	queue.fetch << ScheduledEntry{ id: id, jobs: [job] }
	guard.drop()
	return TestScheduled{ probe: services.probe.clone(), queue: services.queue.clone(), id: id }
}

fn (services &TestServices) detach_fetch(job DetachedFetchTask) {
	mut guard := write_recover(&services.queue)
	mut queue := unsafe { guard.get() }
	queue.detached << job
	guard.drop()
}

fn (services &TestServices) detach_key(job KeyTask) {
	mut guard := write_recover(&services.queue)
	mut queue := unsafe { guard.get() }
	queue.keys << job
	guard.drop()
}

fn (services &TestServices) detach_key_change(job KeyChangeTask) {
	mut guard := write_recover(&services.queue)
	mut queue := unsafe { guard.get() }
	queue.changes << job
	guard.drop()
}

fn (services &TestServices) begin_get_models(url &string, key ?string, headers &map[string]string) ModelsFuture {
	mut guard := write_recover(&services.probe)
	mut probe := unsafe { guard.get() }
	probe.operations << 'get-models'
	probe.requested_urls << url.clone()
	probe.requested_keys << clone_optional(key) or { '' }
	probe.requested_headers << headers.clone()
	models := probe.models.clone()
	problem := clone_probe_error(probe)
	guard.drop()
	return TestModelsFuture{ probe: services.probe.clone(), models: models, problem: problem }
}

fn clone_probe_error(probe &TestProbe) ?TaskError {
	if problem := probe.model_error { return problem.clone() }
	return none
}

fn (services &TestServices) notify() { record(&services.probe, 'notify') }

fn (services &TestServices) log_error(problem &TaskError) {
	mut guard := write_recover(&services.probe)
	mut probe := unsafe { guard.get() }
	probe.logged << problem.chain_message()
	guard.drop()
}

fn (services &TestServices) update_settings_file(patch SettingsPatch) {
	mut guard := write_recover(&services.probe)
	mut probe := unsafe { guard.get() }
	probe.operations << 'write-settings'
	probe.patches << patch
	guard.drop()
}

fn (services &TestServices) open_url(url &string) {
	mut guard := write_recover(&services.probe)
	mut probe := unsafe { guard.get() }
	probe.opened << url.clone()
	guard.drop()
}

fn (services &TestServices) new_limiter_registry() u64 {
	record(&services.probe, 'registry')
	return 1
}

fn (services &TestServices) drop_limiter_registry(_ u64) {
	mut guard := write_recover(&services.probe)
	mut probe := unsafe { guard.get() }
	probe.registries_dropped++
	guard.drop()
}

fn (services &TestServices) limiter_for_model(_ u64, id &string) u64 {
	record(&services.probe, 'limiter:' + *id)
	return 2
}

fn (services &TestServices) drop_limiter(_ u64) {
	mut guard := write_recover(&services.probe)
	mut probe := unsafe { guard.get() }
	probe.limiters_dropped++
	guard.drop()
}

fn (services &TestServices) acquire_limiter(_ u64) !u64 {
	record(&services.probe, 'acquire')
	return 3
}

fn (services &TestServices) release_limiter(_ u64) {
	mut guard := write_recover(&services.probe)
	mut probe := unsafe { guard.get() }
	probe.permits_released++
	guard.drop()
}

struct TestRawStream implements Drop {
	probe SharedCell[TestProbe]
}

fn (mut stream TestRawStream) next() ResponsePoll { return ResponsePoll{ eof: true } }

fn (mut stream TestRawStream) drop() {
	mut guard := write_recover(&stream.probe)
	mut probe := unsafe { guard.get() }
	probe.streams_dropped++
	guard.drop()
	stream.probe.drop()
}

struct TestEventStream implements Drop {
mut:
	source  []ResponseStream
	emitted bool
}

fn (mut stream TestEventStream) next() ?core.CompletionEvent {
	if stream.emitted { return none }
	stream.emitted = true
	return core.CompletionEvent{ kind: .text, text: 'reply' }
}

fn (mut stream TestEventStream) drop() {
	stream.source.clear()
	unsafe { stream.source.free() }
}

fn (services &TestServices) open_stream(url &string, key ?string, request ChatCompletionRequest, headers &map[string]string) !ResponseStream {
	mut guard := write_recover(&services.probe)
	mut probe := unsafe { guard.get() }
	probe.operations << 'open-stream'
	probe.requests << request
	probe.requested_urls << url.clone()
	probe.requested_keys << clone_optional(key) or { '' }
	probe.requested_headers << headers.clone()
	fail := probe.fail_stream
	guard.drop()
	if fail { return error('stream unavailable') }
	return TestRawStream{ probe: services.probe.clone() }
}

fn (services &TestServices) map_chat_completion_stream(stream ResponseStream) EventStream {
	record(&services.probe, 'mapper')
	return TestEventStream{ source: [stream] }
}

struct TestRig {
	provider LmStudioLanguageModelProvider
	probe    SharedCell[TestProbe]
	queue    SharedCell[TestQueue]
	key      SharedCell[TestKeyData]
}

fn new_rig(settings LmStudioSettings, disabled bool) TestRig {
	probe := shared_cell(TestProbe{ disabled: disabled })
	queue := shared_cell(TestQueue{})
	key := shared_cell(TestKeyData{})
	provider := new_provider(TestServices{ probe: probe.clone(), queue: queue.clone(), key: key.clone() }, settings, disabled)
	return TestRig{ provider: provider, probe: probe, queue: queue, key: key }
}

fn (rig &TestRig) probe_snapshot() TestProbe {
	mut guard := read_recover(&rig.probe)
	defer { guard.drop() }
	data := guard.get()
	return TestProbe{ operations: data.operations.clone(), requested_urls: data.requested_urls.clone(), requested_keys: data.requested_keys.clone(), requested_headers: data.requested_headers.clone(), requests: data.requests.clone(), patches: data.patches.clone(), logged: data.logged.clone(), opened: data.opened.clone(), models_dropped: data.models_dropped, keys_dropped: data.keys_dropped, tasks_dropped: data.tasks_dropped, tasks_cancelled: data.tasks_cancelled, subscriptions_dropped: data.subscriptions_dropped, key_states_dropped: data.key_states_dropped, registries_dropped: data.registries_dropped, limiters_dropped: data.limiters_dropped, permits_released: data.permits_released, streams_dropped: data.streams_dropped }
}

// One deterministic executor turn. Jobs are removed before polling to permit
// source callbacks to schedule or cancel other jobs without reentrant locks.
fn (rig &TestRig) drive() {
	mut gate := read_recover(&rig.probe)
	disabled := gate.get().disabled
	gate.drop()
	if !disabled {
		mut guard := write_recover(&rig.key)
		mut key := unsafe { guard.get() }
		if key.loading {
			key.snapshot = KeySnapshot{ url: key.snapshot.url.clone(), key: clone_optional(key.stored) }
			key.loading = false
		}
		guard.drop()
	}
	mut read := read_recover(&rig.queue)
	count := read.get().fetch.len
	read.drop()
	for index in 0 .. count {
		mut guard := write_recover(&rig.queue)
		mut queue := unsafe { guard.get() }
		if queue.fetch[index].jobs.len == 0 {
			guard.drop()
			continue
		}
		mut job := queue.fetch[index].jobs.pop()
		guard.drop()
		complete := job.poll()
		if complete {
			drop_owned(job)
		} else {
			mut write := write_recover(&rig.queue)
			mut state := unsafe { write.get() }
			state.fetch[index].jobs << job
			write.drop()
		}
	}
	mut guard := write_recover(&rig.queue)
	mut queue := unsafe { guard.get() }
	mut detached := []DetachedFetchTask{}
	for queue.detached.len > 0 { detached << queue.detached.pop() }
	mut keys := []KeyTask{}
	for queue.keys.len > 0 { keys << queue.keys.pop() }
	mut changes := []KeyChangeTask{}
	for queue.changes.len > 0 { changes << queue.changes.pop() }
	guard.drop()
	for detached.len > 0 {
		job := detached.pop()
		if job.poll() {
			drop_owned(job)
		} else {
			mut write := write_recover(&rig.queue)
			mut q := unsafe { write.get() }
			q.detached << job
			write.drop()
		}
	}
	for keys.len > 0 {
		mut job := keys.pop()
		result := job.poll()
		if result.status != .pending {
			if result.status == .failure {
				mut write := write_recover(&rig.probe)
				mut p := unsafe { write.get() }
				p.logged << result.error_value.chain_message()
				write.drop()
			}
			drop_owned(job)
		} else {
			mut write := write_recover(&rig.queue)
			mut q := unsafe { write.get() }
			q.keys << job
			write.drop()
		}
	}
	for changes.len > 0 {
		mut job := changes.pop()
		if job.poll() {
			drop_owned(job)
		} else {
			mut write := write_recover(&rig.queue)
			mut q := unsafe { write.get() }
			q.changes << job
			write.drop()
		}
	}
}

fn (rig &TestRig) finish() {
	rig.provider.settings_changed(rig.provider.settings(), true)
	for _ in 0 .. 3 { rig.drive() }
}

fn default_settings() LmStudioSettings { return LmStudioSettings{ api_url: lmstudio_api_url } }

fn text_message(role core.Role, values []string) core.Message {
	mut content := []core.MessageContent{}
	for value in values { content << core.MessageContent{ text: value.clone() } }
	return core.Message{ role: role, content: content }
}

fn test_request_merging_tool_calls_and_multimodal_results() {
	request := core.LanguageModelRequest{
		messages:    [
			text_message(.user, ['a', 'b']),
			text_message(.user, ['c']),
			core.Message{ role: .assistant, content: [core.MessageContent{ kind: .thinking, text: 'hidden' },
				core.MessageContent{ kind: .tool_use, tool_use: core.ToolUse{ id: 'call', name: core.shared_text('f'), input: core.JsonValue{ raw: ' { "x" : 18446744073709551615 } ' } } },
				core.MessageContent{ text: 'after' },
				core.MessageContent{ kind: .tool_use, tool_use: core.ToolUse{ id: 'second', name: core.shared_text('g') } }] },
			core.Message{ role: .user, content: [core.MessageContent{ kind: .tool_result, tool_result: core.ToolResult{ tool_use_id: 'call', content: [
				core.ResultPart{ text: 'ok' },
				core.ResultPart{ is_image: true, image_source: 'AAAA' },
			] } }] },
			core.Message{ role: .system, content: [core.MessageContent{ kind: .image, image_source: 'BBBB' }] },
		]
		tool_choice: .any
	}
	config := Model{ name: 'local' }
	converted := to_lmstudio_request(&config, request) or { panic(err) }
	assert converted.messages.len == 5
	assert converted.messages[0].content.multipart && converted.messages[0].content.parts.len == 3
	assert converted.messages[1].role == .assistant && !converted.messages[1].has_content
	assert converted.messages[1].tool_calls[0].arguments == '{"x":18446744073709551615}'
	assert converted.messages[2].has_content && converted.messages[2].tool_calls.len == 1
	assert converted.messages[3].role == .tool && converted.messages[3].content.parts[1].image_url.url == 'data:image/png;base64,AAAA'
	assert converted.messages[4].role == .system && converted.messages[4].content.parts[0].kind == .image
	assert converted.max_tokens or { i32(0) } == -1 && converted.temperature == none
	assert converted.tool_choice or { ToolChoice.none } == .required
	encoded := converted.encode_json()
	assert encoded.contains('"stop":[]') && encoded.contains('"content":null') && encoded.contains('"include_usage":true') && !encoded.contains('"temperature":')
}

fn test_request_validation_and_limits_precedence() {
	config := Model{ name: 'local', max_tokens: 10 }
	custom := core.LanguageModelRequest{ max_output_tokens: u64(0xffffffff), tools: [core.RequestTool{ kind: .custom, name: 'custom' }] }
	to_lmstudio_request(&config, custom) or { assert err.msg() == 'LM Studio does not support custom tools' }
	overflow := core.LanguageModelRequest{ max_output_tokens: u64(0x80000000) }
	to_lmstudio_request(&config, overflow) or { assert err.msg().contains('out of range') }
	valid := to_lmstudio_request(&config, core.LanguageModelRequest{ max_output_tokens: 2147483647, temperature: 0.7, tools: [core.RequestTool{ name: 'f', description: 'description', input_schema: core.JsonValue{ raw: '{}' } }] }) or { panic(err) }
	assert valid.max_tokens or { i32(0) } == 2147483647
	assert valid.tool_choice == none && valid.tools[0].description or { '' } == 'description'
	assert valid.encode_json().contains('"temperature":0.7')
}

fn test_catalog_overrides_order_and_model_metadata() {
	settings := LmStudioSettings{ api_url: lmstudio_api_url, available_models: [
		AvailableModel{ name: 'z', display_name: 'Named', max_tokens: 77, supports_tool_calls: true, supports_images: true },
		AvailableModel{ name: 'a', max_tokens: 42 },
	] }
	rig := new_rig(settings, true)
	models := rig.provider.provided_models()
	assert models.len == 2 && models[0].id == 'a' && models[1].name == 'Named'
	assert models[1].max_input_tokens == 77 && models[1].tool_choice_any && models[1].supports_images
	assert !models[1].supports_streaming_tools && !models[1].preserve_request_prefix && models[1].supports_disabling_thinking
	assert rig.provider.default_model() == none && rig.provider.default_fast_model() == none && !rig.provider.is_authenticated()
	assert rig.provider.id() == 'lmstudio' && rig.provider.name() == 'LM Studio' && rig.provider.icon() == 'AiLmStudio'
	missing := LanguageModel{ id: 'missing' }
	rig.provider.config(&missing) or { if err is CompletionError {
		assert err.kind == .model_unavailable && err.provider == 'LM Studio' && err.model == 'missing'
	} else {
		assert false
	} }
	rig.finish()
}

fn test_discovery_filters_capabilities_and_context_limits() {
	rig := new_rig(LmStudioSettings{ api_url: lmstudio_api_url, custom_headers: {
		'X-Test': 'value'
	} }, false)
	mut guard := write_recover(&rig.probe)
	mut probe := unsafe { guard.get() }
	probe.models = [
		ModelEntry{ id: 'z', loaded_context_length: 100, max_context_length: 200, capabilities: ['tool_use'] },
		ModelEntry{ id: 'embedding', model_type: .embeddings },
		ModelEntry{ id: 'a', model_type: .vlm, max_context_length: 300 },
		ModelEntry{ id: 'default' },
	]
	guard.drop()
	rig.drive()
	models := rig.provider.provided_models()
	assert models.len == 3 && models[0].id == 'a' && models[2].id == 'z'
	assert models[0].supports_images && models[0].max_token_count == 300 && models[1].max_token_count == 2048
	assert models[2].max_token_count == 100 && models[2].supports_tools && rig.provider.is_authenticated()
	snapshot := rig.probe_snapshot()
	assert snapshot.requested_headers[0]['X-Test'] == 'value' && snapshot.models_dropped == 1
	rig.finish()
}

fn test_disable_cancels_fetch_and_resolves_receiver() {
	rig := new_rig(default_settings(), true)
	rig.drive()
	assert rig.probe_snapshot().requested_urls.len == 0
	mut guard := write_recover(&rig.probe)
	mut probe := unsafe { guard.get() }
	probe.model_pending = true
	guard.drop()
	rig.provider.settings_changed(default_settings(), false)
	rig.drive()
	assert rig.probe_snapshot().requested_urls.len == 1
	receipt := state_start_fetch_models(&rig.provider.state)
	rig.provider.settings_changed(default_settings(), true)
	assert receipt.poll().status == .success
	rig.drive()
	snapshot := rig.probe_snapshot()
	assert snapshot.tasks_cancelled == 2 && snapshot.models_dropped == 1
	assert !rig.provider.is_authenticated()
	rig.finish()
}

fn test_fetch_failure_chain_recording_and_receiver_drop_logging() {
	rig := new_rig(default_settings(), true)
	mut guard := write_recover(&rig.probe)
	mut probe := unsafe { guard.get() }
	probe.model_error = TaskError{ message: 'failed', causes: ['connection', 'refused'], connection_refused: true }
	guard.drop()
	rig.provider.settings_changed(default_settings(), false)
	rig.drive()
	mut read := read_recover(&rig.provider.state)
	assert read.get().last_fetch_models_error or { '' } == 'failed: connection: refused'
	read.drop()
	assert rig.probe_snapshot().logged.len == 1
	dropped_receipt := state_start_fetch_models(&rig.provider.state)
	receipt_state := dropped_receipt.state.clone()
	drop_owned(dropped_receipt)
	mut receipt_guard := read_recover(&receipt_state)
	assert !receipt_guard.get().receiver_alive
	receipt_guard.drop()
	rig.drive()
	mut after_receipt := read_recover(&receipt_state)
	assert after_receipt.get().outcome.status == .failure, '${after_receipt.get().outcome.status}; ${rig.probe_snapshot().operations}; cancelled ${rig.probe_snapshot().tasks_cancelled}'
	after_receipt.drop()
	assert rig.probe_snapshot().logged.len == 2, rig.probe_snapshot().logged.str()
	mut reset := write_recover(&rig.probe)
	mut data := unsafe { reset.get() }
	data.model_error = none
	reset.drop()
	rig.provider.refresh_models()
	rig.drive()
	mut success := read_recover(&rig.provider.state)
	assert success.get().last_fetch_models_error == none
	success.drop()
	rig.finish()
}

fn test_authentication_loads_before_early_return_and_retains_key_load() {
	rig := new_rig(default_settings(), true)
	mut write := write_recover(&rig.provider.state)
	mut data := unsafe { write.get() }
	data.available_models = [Model{ name: 'ready' }]
	write.drop()
	mut key_write := write_recover(&rig.key)
	mut keys := unsafe { key_write.get() }
	keys.stored = 'stored'
	key_write.drop()
	mut task := rig.provider.authenticate()
	assert task.poll().status == .success
	snapshot := rig.probe_snapshot()
	assert snapshot.operations.contains('load:' + lmstudio_api_url) && snapshot.keys_dropped == 1
	mut permit := write_recover(&rig.probe)
	mut state := unsafe { permit.get() }
	state.disabled = false
	permit.drop()
	rig.drive()
	mut key_read := read_recover(&rig.key)
	assert key_read.get().snapshot.key or { '' } == 'stored'
	key_read.drop()
	rig.finish()
}

fn test_authentication_connection_refused_and_disabled_path() {
	rig := new_rig(default_settings(), false)
	rig.drive()
	mut write := write_recover(&rig.probe)
	mut data := unsafe { write.get() }
	data.model_error = TaskError{ message: 'transport', causes: ['socket refused'], connection_refused: true }
	write.drop()
	mut task := rig.provider.authenticate()
	assert task.poll().status == .pending
	rig.drive()
	assert task.poll().status == .pending
	rig.drive()
	assert task.poll().status == .connection_refused
	rig.finish()
	disabled := new_rig(default_settings(), true)
	mut blocked := disabled.provider.authenticate()
	assert blocked.poll().status == .pending
	mut gate := write_recover(&disabled.probe)
	mut p := unsafe { gate.get() }
	p.disabled = false
	gate.drop()
	disabled.drive()
	assert blocked.poll().status == .success
	assert disabled.probe_snapshot().requested_urls.len == 0
	disabled.finish()
}

fn test_settings_observer_independent_branches_and_environment_key() {
	rig := new_rig(default_settings(), true)
	mut key_guard := write_recover(&rig.key)
	mut keys := unsafe { key_guard.get() }
	keys.snapshot = KeySnapshot{ url: lmstudio_api_url, key: 'env', from_env: true }
	key_guard.drop()
	rig.provider.settings_changed(LmStudioSettings{ api_url: 'http://other', custom_headers: {
		'X-New': 'new'
	} }, false)
	rig.drive()
	snapshot := rig.probe_snapshot()
	assert snapshot.operations.filter(it == 'schedule-fetch').len == 2
	assert snapshot.tasks_cancelled == 1 && snapshot.requested_urls == ['http://other'] && snapshot.requested_keys == ['env']
	assert snapshot.requested_headers[0]['X-New'] == 'new'
	rig.finish()
}

fn test_store_key_restarts_fetch_before_store_completes() {
	rig := new_rig(default_settings(), false)
	rig.drive()
	mut key_guard := write_recover(&rig.key)
	mut keys := unsafe { key_guard.get() }
	keys.snapshot = KeySnapshot{ url: lmstudio_api_url, key: 'old' }
	key_guard.drop()
	mut storing := state_set_api_key(&rig.provider.state, 'new')
	rig.drive()
	snapshot := rig.probe_snapshot()
	assert snapshot.requested_keys.last() == 'old'
	assert storing.poll().status == .success
	mut read := read_recover(&rig.key)
	assert read.get().snapshot.key or { '' } == 'new'
	read.drop()
	assert rig.probe_snapshot().requested_urls.len == 2
	rig.finish()
}

fn test_stream_request_capture_permit_and_error_order() {
	rig := new_rig(LmStudioSettings{ api_url: lmstudio_api_url, available_models: [AvailableModel{ name: 'local', max_tokens: 4096 }] }, true)
	model := rig.provider.provided_models()[0]
	custom := core.LanguageModelRequest{ tools: [core.RequestTool{ kind: .custom }] }
	rig.provider.stream_completion(&model, custom) or { assert err.msg().contains('custom tools') }
	assert rig.probe_snapshot().limiters_dropped == 1
	task := rig.provider.stream_completion(&model, core.LanguageModelRequest{ messages: [text_message(.user, ['hello'])] }) or { panic(err) }
	rig.provider.settings_changed(LmStudioSettings{ api_url: 'http://changed' }, true)
	mut output := task.start() or { panic(err) }
	assert (output.next() or { panic('missing event') }).text == 'reply'
	assert output.next() == none
	snapshot := rig.probe_snapshot()
	assert snapshot.permits_released == 1 && snapshot.streams_dropped == 1 && snapshot.requested_urls.last() == lmstudio_api_url
	assert snapshot.operations.filter(it == 'mapper').len == 1
	rig.finish()
}

fn test_configuration_ui_and_key_url_actions() {
	rig := new_rig(default_settings(), true)
	settings_view := rig.provider.settings_view()
	view_owner := settings_view.open()
	mut guard := read_recover(&view_owner)
	view := guard.get()
	assert settings_view.description.contains('with LM Studio')
	initial := view.render()
	assert initial.children[4].children[1].id == 'retry_lmstudio_models'
	initial.children[4].children[0].children[0].bindings[0].callback.invoke()
	assert rig.probe_snapshot().opened == [lmstudio_download_url]
	view.set_key_text('\u00a0 secret \u3000')
	view.save_api_key()
	assert input_text(&view.api_key_editor) == ''
	assert rig.probe_snapshot().operations.filter(it.starts_with('store:')).len == 0
	guard.drop()
	rig.drive()
	mut again := read_recover(&view_owner)
	configured := again.get().render_api_key_editor()
	assert configured.children[0].id == 'lmstudio-reset-key'
	again.get().set_url_text(' http://remote ')
	again.get().save_api_url()
	again.drop()
	snapshot := rig.probe_snapshot()
	assert snapshot.patches.len == 1 && snapshot.patches[0].api_url == 'http://remote' && snapshot.patches[0].create_missing
	mut reset := read_recover(&view_owner)
	reset.get().reset_api_url()
	reset.drop()
	assert !rig.probe_snapshot().patches.last().create_missing
	rig.finish()
}

fn test_environment_key_ui_and_connected_refresh() {
	rig := new_rig(default_settings(), true)
	mut keys := write_recover(&rig.key)
	mut key := unsafe { keys.get() }
	key.snapshot = KeySnapshot{ url: lmstudio_api_url, key: 'env', from_env: true }
	keys.drop()
	mut state_guard := write_recover(&rig.provider.state)
	mut state := unsafe { state_guard.get() }
	state.available_models = [Model{ name: 'local' }]
	state_guard.drop()
	view := rig.provider.settings_view().open()
	mut read := read_recover(&view)
	card := read.get().render_api_key_editor()
	assert card.children[0].disabled && card.children[0].tooltip or { '' }.contains(api_key_env_var_name)
	tree := read.get().render()
	assert tree.children[4].children[1].id == 'connected'
	read.drop()
	tree.children[4].children[1].children[1].bindings[0].callback.invoke()
	assert !rig.provider.is_authenticated()
	rig.finish()
}

fn test_stream_open_failure_and_cancellation_release_permits() {
	rig := new_rig(LmStudioSettings{ api_url: lmstudio_api_url, available_models: [AvailableModel{ name: 'local', max_tokens: 100 }] }, true)
	selected := rig.provider.provided_models()[0]
	mut failure_guard := write_recover(&rig.probe)
	mut failure_probe := unsafe { failure_guard.get() }
	failure_probe.fail_stream = true
	failure_guard.drop()
	failed_task := rig.provider.stream_completion(&selected, core.LanguageModelRequest{}) or { panic(err) }
	failed_task.start() or { if err is CompletionError {
		assert err.kind == .other && err.cause == 'stream unavailable'
	} else {
		assert false
	} }
	assert rig.probe_snapshot().permits_released == 1 && rig.probe_snapshot().limiters_dropped == 1, '${rig.probe_snapshot().permits_released} permits / ${rig.probe_snapshot().limiters_dropped} limiters'
	mut reset_guard := write_recover(&rig.probe)
	mut reset_probe := unsafe { reset_guard.get() }
	reset_probe.fail_stream = false
	reset_guard.drop()
	cancelled_task := rig.provider.stream_completion(&selected, core.LanguageModelRequest{}) or { panic(err) }
	cancelled_stream := cancelled_task.start() or { panic(err) }
	drop_owned(cancelled_stream)
	assert rig.probe_snapshot().permits_released == 2 && rig.probe_snapshot().limiters_dropped == 2 && rig.probe_snapshot().streams_dropped == 1
	rig.finish()
}

fn dispose_rig(rig TestRig) SharedCell[TestProbe] {
	rig.finish()
	observer := rig.probe.clone()
	drop_owned(rig)
	return observer
}

fn test_provider_destruction_releases_all_retained_native_owners() {
	rig := new_rig(default_settings(), false)
	mut pending_guard := write_recover(&rig.probe)
	mut pending_probe := unsafe { pending_guard.get() }
	pending_probe.model_pending = true
	pending_guard.drop()
	rig.drive()
	observer := dispose_rig(rig)
	mut guard := read_recover(&observer)
	probe := guard.get()
	assert probe.models_dropped == 1 && probe.tasks_cancelled == 1
	assert probe.subscriptions_dropped == 1 && probe.key_states_dropped == 1 && probe.registries_dropped == 1, '${probe.subscriptions_dropped} subscriptions / ${probe.key_states_dropped} key states / ${probe.registries_dropped} registries'
	guard.drop()
	completed_rig := new_rig(default_settings(), false)
	completed_rig.drive()
	completed_observer := dispose_rig(completed_rig)
	mut completed_guard := read_recover(&completed_observer)
	completed_probe := completed_guard.get()
	assert completed_probe.key_states_dropped == 1 && completed_probe.subscriptions_dropped == 1 && completed_probe.registries_dropped == 1, '${completed_probe.key_states_dropped} keys / ${completed_probe.subscriptions_dropped} subscriptions / ${completed_probe.registries_dropped} registries after completed fetch'
	completed_guard.drop()
}
