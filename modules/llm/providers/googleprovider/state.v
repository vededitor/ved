// SPDX-License-Identifier: GPL-3.0-or-later
module googleprovider

import modules.llm.providers.googleaiclient as google
import sync.arc

pub struct State implements Drop {
pub:
	id u64
mut:
	api_key_state        []arc.Arc[Resource]
	credentials_provider arc.Arc[Resource]
	http_client          arc.Arc[Resource]
	fetched_models       []google.Model
	fetch_models_task    []ScheduledTask
	released             bool
}

pub fn (mut state State) drop() {
	if state.released { return }
	state.released = true
	release_resources(mut state.api_key_state)
	state.credentials_provider.drop()
	state.http_client.drop()
	state.clear_fetched_models()
	unsafe {
		state.api_key_state.free()
		state.fetched_models.free()
		state.fetch_models_task.free()
	}
}

struct StateCell implements Drop {
mut:
	value State
	busy  arc.Atomic[bool]
}

fn (mut cell StateCell) drop() {
	cell.value.drop()
	cell.busy.drop()
}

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
	owner    arc.Arc[StateCell]
	released bool
}

pub fn (state &StateHandle) clone() StateHandle { return StateHandle{ owner: state.owner.clone() } }

pub fn (state &StateHandle) downgrade() WeakState {
	return WeakState{ owner: state.owner.downgrade() }
}

pub fn (state &WeakState) upgrade() ?StateHandle {
	return StateHandle{ owner: state.owner.upgrade() or { return none } }
}

pub fn (mut state StateHandle) drop() { state.owner.drop() }

pub fn (mut state WeakState) drop() { state.owner.drop() }

pub fn (state &StateHandle) read() StateGuard {
	if !state.owner.get().busy.compare_and_swap(false, true) {
		panic('Google state is already borrowed')
	}
	return StateGuard{ owner: state.owner.clone() }
}

pub fn (guard &'a StateGuard) get['a]() &'a State { return &guard.owner.get().value }

pub fn (mut guard StateGuard) drop() {
	if guard.released { return }
	guard.released = true
	guard.owner.get().busy.store(false)
	guard.owner.drop()
}

pub fn (state &StateHandle) strong_count() u64 { return state.owner.strong_count() }

pub fn (state &State) is_authenticated(mut host Host) bool {
	return host.key_info(state.api_key_state[0].get()).has_key
}

// Drops models fetched with an outdated key or endpoint, cancelling any fetch in flight.
pub fn (mut state State) clear_fetched_models() {
	for state.fetched_models.len > 0 { drop_owned(state.fetched_models.pop()) }
	release_scheduled(mut state.fetch_models_task)
}

pub fn (state &StateHandle) set_api_key(api_key ?string, mut host Host) KeyTask {
	current := host.settings()
	url := api_url(&current)
	should_fetch_models := api_key != none
	mut guard := state.read()
	credentials := guard.get().credentials_provider.clone()
	key_state := guard.get().api_key_state[0].clone()
	guard.drop()
	operation := host.store_key(key_state, credentials, url, api_key)
	mut clear := state.read()
	mut data := unsafe { clear.get() }
	data.clear_fetched_models()
	clear.drop()
	return KeyTask{ state: state.downgrade(), operations: [operation], should_fetch_models: should_fetch_models }
}

pub fn (state &StateHandle) authenticate(mut host Host) KeyTask {
	current := host.settings()
	url := api_url(&current)
	mut guard := state.read()
	credentials := guard.get().credentials_provider.clone()
	key_state := guard.get().api_key_state[0].clone()
	guard.drop()
	operation := host.load_key(key_state, credentials, url)
	return KeyTask{ state: state.downgrade(), operations: [operation], should_fetch_models: true }
}

pub fn (state &StateHandle) restart_fetch_models_task(mut host Host) {
	current := host.settings()
	url := api_url(&current)
	mut guard := state.read()
	key := host.key_snapshot(guard.get().api_key_state[0].get(), &url)
	api_key := clone_key(&key) or {
		mut data := unsafe { guard.get() }
		release_scheduled(mut data.fetch_models_task)
		guard.drop()
		return
	}
	http := guard.get().http_client.clone()
	guard.drop()
	cancelled := arc.new_atomic(false)
	job := FetchTask{
		state:     state.downgrade()
		http:      http
		api_url:   url
		api_key:   api_key
		headers:   current.custom_headers.clone()
		cancelled: cancelled.clone()
	}
	native := host.schedule_fetch(job)
	mut write := state.read()
	mut data := unsafe { write.get() }
	release_scheduled(mut data.fetch_models_task)
	data.fetch_models_task << ScheduledTask{ owner: native, cancelled: cancelled }
	write.drop()
}

pub struct ScheduledTask implements Drop {
mut:
	owner     arc.Arc[Resource]
	cancelled arc.Atomic[bool]
	released  bool
}

pub fn (mut task ScheduledTask) drop() {
	if task.released { return }
	task.released = true
	task.cancelled.store(true)
	task.owner.drop()
	task.cancelled.drop()
}

fn release_scheduled(mut tasks []ScheduledTask) {
	for tasks.len > 0 {
		mut task := tasks.pop()
		task.drop()
	}
}

fn release_resources(mut values []arc.Arc[Resource]) {
	for values.len > 0 {
		mut native := values.pop()
		native.drop()
	}
}

pub struct KeyTask {
	state               WeakState
	should_fetch_models bool
mut:
	operations []arc.Arc[Resource]
	finished   bool
}

pub fn (mut task KeyTask) poll(mut host Host) !bool {
	if task.finished { return true }
	result := host.poll_key(task.operations[0].get()) or {
		task.finished = true
		release_resources(mut task.operations)
		return err
	}
	if result.state == .pending { return false }
	task.finished = true
	release_resources(mut task.operations)
	if task.should_fetch_models {
		if mut state := task.state.upgrade() {
			state.restart_fetch_models_task(mut host)
			state.drop()
		}
	}
	return true
}

pub struct FetchTask {
	state     WeakState
	http      arc.Arc[Resource]
	api_url   string
	api_key   string
	headers   map[string]string
	cancelled arc.Atomic[bool]
mut:
	operations []arc.Arc[Resource]
	finished   bool
}

pub fn (mut task FetchTask) poll(mut host Host) bool {
	if task.finished { return true }
	if task.cancelled.load() {
		task.finished = true
		release_resources(mut task.operations)
		return true
	}
	if task.operations.len == 0 {
		operation := host.start_list_models(task.http.get(), &task.api_url, &task.api_key, &task.headers) or {
			message := err.msg()
			host.log_error(&message)
			task.finished = true
			return true
		}
		task.operations << operation
	}
	mut result := host.poll_list_models(task.operations[0].get()) or {
		message := err.msg()
		host.log_error(&message)
		task.finished = true
		release_resources(mut task.operations)
		return true
	}
	if result.state == .pending { return false }
	task.finished = true
	release_resources(mut task.operations)
	if mut state := task.state.upgrade() {
		mut guard := state.read()
		mut data := unsafe { guard.get() }
		for data.fetched_models.len > 0 { drop_owned(data.fetched_models.pop()) }
		for result.models.len > 0 { data.fetched_models << result.models.pop_left() }
		id := data.id
		guard.drop()
		host.notify(id)
		state.drop()
	}
	return true
}

pub struct SettingsObserver {
	state WeakState
mut:
	last_api_url        string
	last_custom_headers map[string]string
}

pub fn (mut observer SettingsObserver) changed(mut host Host) {
	if mut state := observer.state.upgrade() {
		current := host.settings()
		url := api_url(&current)
		catalog_changed := url != observer.last_api_url || current.custom_headers != observer.last_custom_headers
		observer.last_api_url = url.clone()
		observer.last_custom_headers = current.custom_headers.clone()
		mut guard := state.read()
		credentials := guard.get().credentials_provider.clone()
		key_state := guard.get().api_key_state[0].clone()
		id := guard.get().id
		guard.drop()
		host.handle_url_change(key_state, credentials, url)
		if catalog_changed {
			mut clear := state.read()
			mut data := unsafe { clear.get() }
			data.clear_fetched_models()
			clear.drop()
			host.detach_key(state.authenticate(mut host))
		}
		host.notify(id)
		state.drop()
	}
}

fn clone_key(snapshot &KeySnapshot) ?string {
	if value := snapshot.key { return value.clone() }
	return none
}
