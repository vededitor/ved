// SPDX-License-Identifier: GPL-3.0-or-later
module opencodeprovider

import modules.llm.languagemodelcore as core
import sync.arc

pub struct State implements Drop {
pub:
	id u64
pub mut:
	api_key_state arc.Arc[Resource]
	credentials_provider arc.Arc[Resource]
	http_client arc.Arc[Resource]
	discovered_models []SubscriptionModels
	fetch_models_task []arc.Arc[Resource]
	refresh_models_task []arc.Arc[Resource]
	cache_path string
	fs arc.Arc[Resource]
	last_api_url string
}

@[markused]
fn (mut state State) drop() {
	state.api_key_state.drop()
	state.credentials_provider.drop()
	state.http_client.drop()
	state.fs.drop()
	release_resources(mut state.fetch_models_task)
	release_resources(mut state.refresh_models_task)
	for state.discovered_models.len > 0 { drop_owned(state.discovered_models.pop()) }
	unsafe { state.discovered_models.free(); state.fetch_models_task.free(); state.refresh_models_task.free(); state.cache_path.free(); state.last_api_url.free() }
}

pub struct Provider implements Owned {
pub:
	state CellHandle[State]
mut:
	http_client arc.Arc[Resource]
	request_limiters arc.Arc[Resource]
}

pub fn new_provider(http_client arc.Arc[Resource], credentials_provider arc.Arc[Resource], mut host Host) Provider {
	fs := host.global_fs()
	root := host.temp_dir()
	provider_dir := 'opencode'
	file_name := 'models.json'
	directory := host.join_path(&root, &provider_dir)
	path := host.join_path(&directory, &file_name)
	return new_with_cache(http_client, credentials_provider, fs, path, mut host)
}

pub fn new_with_cache(http_client arc.Arc[Resource], credentials_provider arc.Arc[Resource], fs arc.Arc[Resource], cache_path string, mut host Host) Provider {
	configured := settings(mut host)
	url := api_url(&configured)
	env_name := api_key_env_var_name
	state := cell(State{
		id: host.new_entity_id()
		api_key_state: host.new_api_key_state(&url, &env_name)
		credentials_provider: credentials_provider
		http_client: http_client.clone()
		discovered_models: [SubscriptionModels{ subscription: .zen }, SubscriptionModels{ subscription: .go }]
		cache_path: cache_path
		fs: fs
		last_api_url: url.clone()
	})
	host.observe_settings(state.downgrade())
	return Provider{ state: state, http_client: http_client, request_limiters: host.new_rate_limiters() }
}

pub fn (state &State) is_authenticated(mut host Host) bool { return host.key_snapshot(&state.api_key_state).has_key }

pub fn (provider &Provider) is_authenticated(mut host Host) bool {
	mut guard := provider.state.read()
	defer { guard.drop() }
	return guard.get().is_authenticated(mut host)
}

pub fn (provider &Provider) observable_entity() ?CellHandle[State] { return provider.state.clone() }
pub fn (_ &Provider) id() string { return provider_id }
pub fn (_ &Provider) name() string { return provider_name }
pub fn (_ &Provider) icon() string { return 'AiOpenCode' }
pub fn (_ &Provider) default_model() ?LanguageModel { return none }
pub fn (_ &Provider) default_fast_model() ?LanguageModel { return none }
pub fn (provider &Provider) authenticate(mut host Host) Task { return state_authenticate(&provider.state, mut host) }
pub fn (provider &Provider) refresh_models(mut host Host) { restart_fetch_models_task(&provider.state, mut host) }

fn clear_discovery(mut state State) {
	for mut entry in state.discovered_models {
		entry.present = false
		for entry.models.len > 0 { drop_owned(entry.models.pop()) }
		for entry.errors.len > 0 { drop_owned(entry.errors.pop()) }
	}
}

fn cancel_discovery(mut state State) {
	release_resources(mut state.fetch_models_task)
	release_resources(mut state.refresh_models_task)
}

pub fn settings_changed(state &CellHandle[State], mut host Host) {
	configured := settings(mut host)
	url := api_url(&configured)
	mut guard := state.read()
	mut value := unsafe { guard.get() }
	changed := value.last_api_url != url
	if changed {
		value.last_api_url = url.clone()
		clear_discovery(mut value)
		cancel_discovery(mut value)
	}
	id := value.id
	guard.drop()
	if changed { host.detach(state_authenticate(state, mut host), false) }
	host.notify(id)
}

pub struct TaskOutcome implements IClone {
pub:
	state PollState
	error_value Failure
}

struct TaskResult implements Drop {
mut:
	busy arc.Atomic[bool]
	outcome TaskOutcome
}

@[markused]
fn (mut result TaskResult) drop() {
	drop_owned(result.outcome)
	result.busy.drop()
}

pub struct Task implements Drop {
mut:
	result arc.Arc[TaskResult]
	native []arc.Arc[Resource]
	released bool
}

pub fn (task &Task) poll(mut host Host) TaskOutcome {
	result := task.result.get()
	if !result.busy.compare_and_swap(false, true) { panic('OpenCode task result is already borrowed') }
	outcome := result.outcome.clone()
	result.busy.store(false)
	if outcome.state == .pending { host.register_task_wake(owner_at(&task.native)) }
	return outcome
}

@[markused]
pub fn (mut task Task) drop() {
	if task.released { return }
	task.released = true
	release_resources(mut task.native)
	unsafe { task.native.free() }
	task.result.drop()
}

pub struct KeyWork implements Drop {
mut:
	target WeakCell[State]
	result arc.Arc[TaskResult]
	operations []arc.Arc[Resource]
	done bool
	released bool
}

fn key_task(target WeakCell[State], operation arc.Arc[Resource], mut host Host) Task {
	result := arc.new(TaskResult{ busy: arc.new_atomic(false) })
	native := host.spawn(Work(KeyWork{ target: target, result: result.clone(), operations: [operation] }))
	return Task{ result: result, native: [native] }
}

pub fn set_api_key(state &CellHandle[State], key Text, mut host Host) Task {
	configured := settings(mut host)
	url := api_url(&configured)
	mut guard := state.read()
	mut value := unsafe { guard.get() }
	cancel_discovery(mut value)
	clear_discovery(mut value)
	operation := host.store_api_key(&value.api_key_state, value.credentials_provider.clone(), url, key)
	id := value.id
	guard.drop()
	host.notify(id)
	return key_task(state.downgrade(), operation, mut host)
}

pub fn state_authenticate(state &CellHandle[State], mut host Host) Task {
	configured := settings(mut host)
	url := api_url(&configured)
	mut guard := state.read()
	value := guard.get()
	operation := host.load_api_key_if_needed(&value.api_key_state, value.credentials_provider.clone(), url)
	guard.drop()
	return key_task(state.downgrade(), operation, mut host)
}

fn owner_at(owners &'a []arc.Arc[Resource]) &'a arc.Arc[Resource] { return unsafe { &owners[0] } }

pub fn (mut work KeyWork) poll(mut host Host) bool {
	if work.done { return true }
	result := host.poll_unit(owner_at(&work.operations))
	if result.state == .pending { return false }
	release_resources(mut work.operations)
	if result.state == .ready {
		if mut state := work.target.upgrade() {
			restart_fetch_models_task(&state, mut host)
			state.drop()
		}
	}
	mut shared_result := unsafe { work.result.get() }
	if !shared_result.busy.compare_and_swap(false, true) { panic('OpenCode task result is already borrowed') }
	shared_result.outcome = TaskOutcome{ state: result.state, error_value: result.error_value.clone() }
	shared_result.busy.store(false)
	work.done = true
	return true
}

@[markused]
pub fn (mut work KeyWork) drop() {
	if work.released { return }
	work.released = true
	release_resources(mut work.operations)
	unsafe { work.operations.free() }
	work.target.drop()
	work.result.drop()
}

pub fn restart_fetch_models_task(state &CellHandle[State], mut host Host) {
	configured := settings(mut host)
	url := api_url(&configured)
	mut guard := state.read()
	mut value := unsafe { guard.get() }
	cancel_discovery(mut value)
	keys := host.key_for_url(&value.api_key_state, &url)
	if keys.keys.len == 0 {
		id := value.id
		guard.drop()
		host.notify(id)
		return
	}
	initial := DiscoveryWork{ target: state.downgrade(), clients: [value.http_client.clone()], filesystems: [value.fs.clone()], executors: [host.background_executor()], path: value.cache_path.clone() }
	value.fetch_models_task << host.spawn(Work(initial))
	periodic := DiscoveryWork{ target: state.downgrade(), clients: [value.http_client.clone()], filesystems: [value.fs.clone()], executors: [host.background_executor()], path: value.cache_path.clone(), periodic: true }
	value.refresh_models_task << host.spawn(Work(periodic))
	guard.drop()
}

pub fn apply_discovery_results(mut entries []SubscriptionModels, results DiscoveryResults) {
	for result in results.entries {
		for mut entry in entries {
			if entry.subscription != result.subscription { continue }
			if result.ok {
				entry.present = true
				entry.models = result.models.clone()
				for entry.errors.len > 0 { drop_owned(entry.errors.pop()) }
			} else {
				for entry.errors.len > 0 { drop_owned(entry.errors.pop()) }
				entry.errors << core.shared_string(result.error_value.full())
			}
		}
	}
}

pub type Work = DiscoveryWork | KeyWork | ViewWork

pub fn (mut work Work) poll(mut host Host) bool {
	return match mut work {
		DiscoveryWork { work.poll(mut host) }
		KeyWork { work.poll(mut host) }
		ViewWork { work.poll(mut host) }
	}
}
