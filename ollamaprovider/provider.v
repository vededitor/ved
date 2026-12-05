// SPDX-License-Identifier: GPL-3.0-or-later
module ollamaprovider

import sync.arc

pub struct State implements Drop {
pub mut:
	id u64
	api_key ?string
	api_key_from_environment bool
	credentials_provider arc.Arc[Resource]
	http_client arc.Arc[Resource]
	fetched_models []Model
	fetch_model_task []arc.Arc[Resource]
	last_fetch_models_error ?string
}

@[markused]
pub fn (mut state State) drop() {
	state.credentials_provider.drop()
	state.http_client.drop()
	for state.fetch_model_task.len > 0 { mut task := state.fetch_model_task.pop(); task.drop() }
	for state.fetched_models.len > 0 { drop_owned(state.fetched_models.pop()) }
	drop_owned(state.api_key)
	drop_owned(state.last_fetch_models_error)
	unsafe { state.fetch_model_task.free(); state.fetched_models.free() }
}

struct StateCell implements Drop {
mut:
	value State
	busy arc.Atomic[bool]
}
@[markused]
fn (mut cell StateCell) drop() { cell.value.drop(); cell.busy.drop() }

pub struct StateHandle implements IClone, Drop {
mut:
	owner arc.Arc[StateCell]
}
pub struct WeakState implements Drop {
mut:
	owner arc.Weak[StateCell]
}
pub struct StateGuard implements Drop {
mut:
	owner arc.Arc[StateCell]
	released bool
}
pub fn (state &StateHandle) clone() StateHandle { return StateHandle{ owner: state.owner.clone() } }
pub fn (state &StateHandle) downgrade() WeakState { return WeakState{ owner: state.owner.downgrade() } }
pub fn (state &WeakState) upgrade() ?StateHandle { return StateHandle{ owner: state.owner.upgrade() or { return none } } }
@[markused]
pub fn (mut state StateHandle) drop() { state.owner.drop() }
@[markused]
pub fn (mut state WeakState) drop() { state.owner.drop() }
pub fn (state &StateHandle) read() StateGuard {
	if !state.owner.get().busy.compare_and_swap(false, true) { panic('Ollama state is already borrowed') }
	return StateGuard{ owner: state.owner.clone() }
}
pub fn (guard &'a StateGuard) get['a]() &'a State { return &guard.owner.get().value }
@[markused]
pub fn (mut guard StateGuard) drop() {
	if guard.released { return }
	guard.released = true
	guard.owner.get().busy.store(false)
	guard.owner.drop()
}

pub struct OllamaLanguageModelProvider implements Owned, Drop {
pub:
	state StateHandle
mut:
	http_client arc.Arc[Resource]
}
@[markused]
pub fn (mut provider OllamaLanguageModelProvider) drop() { provider.state.drop(); provider.http_client.drop() }

pub fn new_provider(http_client arc.Arc[Resource], credentials_provider arc.Arc[Resource], mut host Host) OllamaLanguageModelProvider {
	state := StateHandle{ owner: arc.new(StateCell{
		value: State{ id: host.new_state_id(), credentials_provider: credentials_provider, http_client: http_client.clone() }
		busy: arc.new_atomic(false)
	}) }
	previous := host.settings()
	host.observe_settings(state.downgrade(), previous)
	return OllamaLanguageModelProvider{ state: state, http_client: http_client }
}

pub fn settings(mut host Host) OllamaSettings { return host.settings() }
pub fn api_url(settings &OllamaSettings) string { return if settings.api_url.len == 0 { ollama_api_url } else { settings.api_url.clone() } }
pub fn has_custom_url(settings &OllamaSettings) bool { return settings.api_url != ollama_api_url }
pub fn (provider &OllamaLanguageModelProvider) observable_entity() ?StateHandle { return provider.state.clone() }
pub fn (_ &OllamaLanguageModelProvider) id() string { return provider_id }
pub fn (_ &OllamaLanguageModelProvider) name() string { return provider_name }
pub fn (_ &OllamaLanguageModelProvider) icon() string { return 'AiOllama' }
pub fn (_ &OllamaLanguageModelProvider) default_model() ?LanguageModel {
	// We shouldn't try to select default model, because it might lead to a load call for an unloaded model.
	// In a constrained environment where user might not have enough resources it'll be a bad UX to select something
	// to load by default.
	return none
}
pub fn (_ &OllamaLanguageModelProvider) default_fast_model() ?LanguageModel {
	// See explanation for default_model.
	return none
}
pub fn (state &State) is_authenticated() bool { return state.fetched_models.len > 0 }
pub fn (provider &OllamaLanguageModelProvider) is_authenticated() bool {
	mut guard := provider.state.read()
	defer { guard.drop() }
	return guard.get().is_authenticated()
}

/// Every model this provider offers, keyed by id: the fetched list when
/// auto-discovery is on, with settings entries merged over it.
pub fn (provider &OllamaLanguageModelProvider) ollama_models(configured &OllamaSettings) map[string]Model {
	mut models := map[string]Model{}
	if configured.auto_discover {
		mut guard := provider.state.read()
		for fetched in guard.get().fetched_models {
			mut model := fetched.clone()
			if context_window := configured.context_window { model.max_tokens = context_window }
			models[model.name] = model
		}
		guard.drop()
	}
	merge_settings_into_models(mut models, &configured.available_models, configured.context_window)
	return models
}

/// The current configuration of `model`, if this provider still offers it.
pub fn (provider &OllamaLanguageModelProvider) config(model &LanguageModel, configured &OllamaSettings) !Model {
	models := provider.ollama_models(configured)
	if model.id !in models { return error('Model ${model.id} is unavailable') }
	return models[model.id].clone()
}
pub fn (provider &OllamaLanguageModelProvider) provided_models(configured &OllamaSettings) []LanguageModel {
	models := provider.ollama_models(configured)
	mut available := []LanguageModel{}
	for _, model in models { available << language_model(&model) }
	available.sort(a.name < b.name)
	return available
}


pub fn settings_changed(state &StateHandle, mut previous OllamaSettings, current OllamaSettings, mut host Host) {
	if previous == current { return }
	url_changed := previous.api_url != current.api_url
	previous = current
	mut guard := state.read()
	mut value := unsafe { guard.get() }
	id := value.id
	if url_changed { value.api_key = none; value.fetched_models.clear() }
	guard.drop()
	if url_changed { host.detach(authenticate_state(state, mut host)) }
	host.notify(id)
}

struct PendingModel implements Drop {
	name string
	operation arc.Arc[Resource]
}
@[markused]
fn (mut pending PendingModel) drop() { pending.operation.drop(); unsafe { pending.name.free() } }

pub struct Task implements Owned, Drop {
mut:
	state WeakState
	http_client arc.Arc[Resource]
	credentials_provider arc.Arc[Resource]
	api_url string
	api_key ?string
	headers []Header
	kind OperationKind
	operation []arc.Arc[Resource]
	pending []PendingModel
	remaining []string
	models []Model
	listed bool
	complete bool
	error_message string
}
@[markused]
pub fn (mut task Task) drop() {
	task.state.drop()
	task.http_client.drop()
	task.credentials_provider.drop()
	for task.operation.len > 0 { mut owner := task.operation.pop(); owner.drop() }
	for task.pending.len > 0 { mut pending := task.pending.pop(); pending.drop() }
	for task.models.len > 0 { drop_owned(task.models.pop()) }
	for task.headers.len > 0 { drop_owned(task.headers.pop()) }
	for task.remaining.len > 0 { drop_owned(task.remaining.pop()) }
	drop_owned(task.api_key)
	unsafe { task.operation.free(); task.pending.free(); task.models.free(); task.headers.free(); task.remaining.free(); task.api_url.free(); task.error_message.free() }
}

fn start_task(state &StateHandle, kind OperationKind, supplied_key ?string, mut host Host) Task {
	configured := host.settings()
	url := api_url(&configured)
	mut guard := state.read()
	value := guard.get()
	http := value.http_client.clone()
	credentials := value.credentials_provider.clone()
	key := if kind == .store_key { if text := supplied_key { ?string(text.clone()) } else { none } } else { if text := value.api_key { ?string(text.clone()) } else { none } }
	guard.drop()
	op := host.start_operation(http.get(), credentials.get(), OperationInput{ kind: kind, api_url: url.clone(), api_key: if text := key { ?string(text.clone()) } else { none }, headers: configured.custom_headers.clone() })
	return Task{ state: state.downgrade(), http_client: http, credentials_provider: credentials,
		api_url: url, api_key: key, headers: configured.custom_headers, kind: kind, operation: [op] }
}

pub fn set_api_key(state &StateHandle, api_key ?string, mut host Host) Task {
	mut guard := state.read()
	mut value := unsafe { guard.get() }
	value.fetched_models.clear()
	guard.drop()
	return start_task(state, .store_key, api_key, mut host)
}

pub fn authenticate_state(state &StateHandle, mut host Host) Task {
	// Always try to fetch models - if no API key is needed (local Ollama), it will work
	// If API key is needed and provided, it will work
	// If API key is needed and not provided, it will fail gracefully
	return start_task(state, .load_key, none, mut host)
}
pub fn (provider &OllamaLanguageModelProvider) authenticate(mut host Host) Task { return authenticate_state(&provider.state, mut host) }
pub fn fetch_models(state &StateHandle, mut host Host) Task {
	// As a proxy for the server being "authenticated", we'll check if its up by fetching the models
	return start_task(state, .list_models, none, mut host)
}
pub fn restart_fetch_models_task(state &StateHandle, mut host Host) {
	task := fetch_models(state, mut host)
	native := host.schedule(task)
	mut guard := state.read()
	mut value := unsafe { guard.get() }
	value.fetch_model_task.clear()
	value.fetch_model_task << native
	guard.drop()
}
pub fn (provider &OllamaLanguageModelProvider) refresh_models(mut host Host) { restart_fetch_models_task(&provider.state, mut host) }

fn (mut task Task) finish_discovery(mut host Host) PollState {
	if state := task.state.upgrade() {
		mut guard := state.read()
		mut value := unsafe { guard.get() }
		id := value.id
		value.last_fetch_models_error = if task.error_message.len > 0 { ?string(task.error_message.clone()) } else { none }
		if task.error_message.len == 0 {
			task.models.sort(a.name < b.name)
			value.fetched_models = task.models
		}
		guard.drop()
		if task.error_message.len == 0 { host.notify(id) }
	}
	task.complete = true
	return if task.error_message.len > 0 { PollState.failed } else { PollState.ready }
}

pub fn (mut task Task) poll(mut host Host) PollState {
	if task.complete { return if task.error_message.len > 0 { PollState.failed } else { PollState.ready } }
	if !task.listed {
		result := host.poll_operation(task.operation[0].get())
		if result.state == .pending { host.register_wake(task.operation[0].get()); return .pending }
		task.operation.clear()
		if task.kind in [.load_key, .store_key] {
			if state := task.state.upgrade() {
				if result.state == .ready {
					mut guard := state.read()
					mut value := unsafe { guard.get() }
					value.api_key = result.key
					value.api_key_from_environment = result.key_from_environment
					guard.drop()
				}
				restart_fetch_models_task(&state, mut host)
			}
			task.complete = true
			task.error_message = result.error_message
			return result.state
		}
		if result.state == .failed { task.error_message = result.error_message; return task.finish_discovery(mut host) }
		// Since there is no metadata from the Ollama API
		// indicating which models are embedding models,
		// simply filter out models with "-embed" in their name
		for name in result.model_names { if !name.contains('-embed') { task.remaining << name.clone() } }
		task.listed = true
	}
	mut index := 0
	for index < task.pending.len {
		result := host.poll_operation(task.pending[index].operation.get())
		if result.state == .pending { host.register_wake(task.pending[index].operation.get()); index++; continue }
		if result.state == .failed {
			task.models << Model{ name: task.pending[index].name.clone(), disabled: 'Failed to fetch model from API: ${result.error_message}' }
		} else {
			mut model := result.model
			model.name = task.pending[index].name.clone()
			task.models << model
		}
		task.pending.delete(index)
	}
	// Rate-limit capability fetches
	// since there is an arbitrary number of models available
	for task.pending.len < 5 && task.remaining.len > 0 {
		name := task.remaining.pop_left()
		op := host.start_operation(task.http_client.get(), task.credentials_provider.get(), OperationInput{
			kind: .show_model, api_url: task.api_url.clone(), api_key: if text := task.api_key { ?string(text.clone()) } else { none }, model_name: name.clone(), headers: task.headers.clone() })
		host.register_wake(op.get())
		task.pending << PendingModel{ name: name, operation: op }
	}
	if task.pending.len == 0 && task.remaining.len == 0 { return task.finish_discovery(mut host) }
	return .pending
}

pub struct CompletionStream implements Owned, Drop {
mut:
	http_client arc.Arc[Resource]
	credentials arc.Arc[Resource]
	permit arc.Arc[Resource]
	operation arc.Arc[Resource]
	mapper EventMapper
	finished bool
}
@[markused]
pub fn (mut stream CompletionStream) drop() {
	stream.http_client.drop()
	stream.credentials.drop()
	stream.permit.drop()
	stream.operation.drop()
}
pub struct StreamPoll implements Owned {
pub:
	state PollState
	finished bool
	events []CompletionEvent
}
pub fn (provider &OllamaLanguageModelProvider) stream_completion(model &LanguageModel, request LanguageModelRequest, mut host Host) !CompletionStream {
	configured := host.settings()
	config := provider.config(model, &configured)!
	wire_request := to_ollama_request(&config, request)!
	permit := host.acquire_stream_permit(&model.id)
	mut guard := provider.state.read()
	value := guard.get()
	credentials := value.credentials_provider.clone()
	key := if text := value.api_key { ?string(text.clone()) } else { none }
	guard.drop()
	http := provider.http_client.clone()
	op := host.start_operation(http.get(), credentials.get(), OperationInput{ kind: .stream_chat, api_url: api_url(&configured), api_key: key, headers: configured.custom_headers, request: wire_request })
	return CompletionStream{ http_client: http, credentials: credentials, permit: permit, operation: op }
}
pub fn (mut stream CompletionStream) poll(mut host Host) StreamPoll {
	if stream.finished { return StreamPoll{ state: .ready, finished: true } }
	result := host.poll_operation(stream.operation.get())
	if result.state == .pending { host.register_wake(stream.operation.get()); return StreamPoll{ state: .pending } }
	if result.state == .failed { return StreamPoll{ state: .ready, events: [CompletionEvent{ kind: .failure, text: result.error_message }] } }
	stream.finished = result.stream_finished
	if delta := result.delta {
		mut emitted := []CompletionEvent{}
		map_to_language_model_completion_events(mut stream.mapper, delta, mut emitted)
		return StreamPoll{ state: .ready, finished: stream.finished, events: emitted }
	}
	return StreamPoll{ state: .ready, finished: stream.finished }
}
