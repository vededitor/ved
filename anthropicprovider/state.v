// SPDX-License-Identifier: GPL-3.0-or-later
module anthropicprovider

import sync.arc

struct State implements Drop {
mut:
	keys             []ApiKeyStore
	credentials      arc.Arc[Resource]
	http             arc.Arc[Resource]
	fetched_models   []Model
	fetch_tasks      []FetchModelsTask
	last_fetch_error ?string
	fetch_generation u64
}

@[markused]
fn (mut state State) drop() {
	for state.fetch_tasks.len > 0 { drop_owned(state.fetch_tasks.pop()) }
	for state.keys.len > 0 { drop_owned(state.keys.pop()) }
	unsafe {
		state.fetch_tasks.free()
		state.keys.free()
		state.fetched_models.free()
	}
	if state.last_fetch_error != none { unsafe { state.last_fetch_error.free() } }
	state.credentials.drop()
	state.http.drop()
}

@[noinit]
pub struct StateCell implements Drop {
mut:
	identity arc.Arc[StateIdentity]
	busy     arc.Atomic[bool]
	value    State
}

@[markused]
fn (mut cell StateCell) drop() {
	cell.value.drop()
	cell.busy.drop()
	cell.identity.drop()
}

@[noinit]
pub struct StateHandle implements Drop {
mut:
	inner arc.Arc[StateCell]
}

pub fn (state &StateHandle) clone() StateHandle { return StateHandle{ inner: state.inner.clone() } }

@[markused]
pub fn (mut state StateHandle) drop() { state.inner.drop() }

pub fn (state &StateHandle) downgrade() StateWeak {
	return StateWeak{ inner: state.inner.downgrade() }
}

@[noinit]
pub struct StateWeak implements Drop {
mut:
	inner arc.Weak[StateCell]
}

pub fn (weak &StateWeak) clone() StateWeak { return StateWeak{ inner: weak.inner.clone() } }

pub fn (weak &StateWeak) upgrade() ?StateHandle {
	value := weak.inner.upgrade() or { return none }
	return StateHandle{ inner: value }
}

@[markused]
pub fn (mut weak StateWeak) drop() { weak.inner.drop() }

fn acquire(state &StateHandle) &StateCell {
	// A retained Arc and an atomic exclusive guard make the native UI actor's
	// interior state access explicit. No reference escapes a guarded operation.
	mut cell := unsafe { state.inner.get() }
	if !cell.busy.compare_and_swap(false, true) { panic('Anthropic state is already borrowed') }
	return cell
}

fn (cell &StateCell) release() { cell.busy.store(false) }

fn (state &State) is_authenticated() bool { return state.keys[0].has_key() }

fn (mut state State) set_api_key(key ?string, target StateWeak, identity arc.Weak[StateIdentity], mut runtime Runtime) AuthTask {
	url := api_url(&runtime)
	should_fetch := key != none
	request := state.keys[0].store(url, key, state.credentials.clone(), identity)
	state.fetched_models.clear()
	return AuthTask{ target: target, requests: [request], should_fetch: should_fetch }
}

fn (mut state State) authenticate(target StateWeak, identity arc.Weak[StateIdentity], mut runtime Runtime) AuthTask {
	url := api_url(&runtime)
	request := state.keys[0].load_if_needed(url, state.credentials.clone(), identity)
	return AuthTask{ target: target, requests: [request], should_fetch: true }
}

pub fn (state &StateHandle) is_authenticated() bool {
	cell := acquire(state)
	defer { cell.release() }
	return cell.value.is_authenticated()
}

pub fn (state &StateHandle) set_api_key(key ?string, mut runtime Runtime) AuthTask {
	mut cell := acquire(state)
	defer { cell.release() }
	return cell.value.set_api_key(key, state.downgrade(), cell.identity.downgrade(), mut runtime)
}

pub fn (state &StateHandle) authenticate(mut runtime Runtime) AuthTask {
	mut cell := acquire(state)
	defer { cell.release() }
	return cell.value.authenticate(state.downgrade(), cell.identity.downgrade(), mut runtime)
}

pub fn (state &StateHandle) fetched_models() []Model {
	cell := acquire(state)
	defer { cell.release() }
	return cell.value.fetched_models.clone()
}

pub fn (state &StateHandle) last_fetch_error() ?string {
	cell := acquire(state)
	defer { cell.release() }
	return clone_text(cell.value.last_fetch_error)
}

struct FetchCapture {
	http    arc.Arc[Resource]
	url     string
	key     string
	headers CustomHeaders
}

pub struct FetchModelsTask implements Drop {
mut:
	target       StateWeak
	captures     []FetchCapture
	requests     []Job[ModelList]
	failures     []Failure
	record_error bool
	done         bool
}

fn (mut state State) fetch_models(target StateWeak, runtime &Runtime) FetchModelsTask {
	url := api_url(runtime)
	key := state.keys[0].key(&url) or {
		return FetchModelsTask{ target: target, failures: [Failure{ message: 'cannot fetch Anthropic models without an API key'.to_owned() }] }
	}
	configured := settings(runtime)
	return FetchModelsTask{ target: target, captures: [FetchCapture{ http: state.http.clone(), url: url, key: key, headers: configured.custom_headers.clone() }] }
}

fn (mut state State) restart_fetch_models_task(target StateWeak, runtime &Runtime) {
	mut task := state.fetch_models(target, runtime)
	task.record_error = true
	state.fetch_tasks.clear()
	state.fetch_tasks << task
	state.fetch_generation++
}

pub fn (state &StateHandle) restart_fetch_models_task(mut runtime Runtime) {
	mut cell := acquire(state)
	cell.value.restart_fetch_models_task(state.downgrade(), &runtime)
	cell.release()
	runtime.schedule_fetch(state.downgrade())
}

pub fn (state &StateHandle) fetch_models(runtime &Runtime) FetchModelsTask {
	mut cell := acquire(state)
	defer { cell.release() }
	return cell.value.fetch_models(state.downgrade(), runtime)
}

fn begin_list(capture FetchCapture, mut runtime Runtime) Job[ModelList] {
	// Keep the aggregate intact while handing independent owners to the native
	// future. Current V otherwise also cleans partially moved capture fields.
	return runtime.list_models(capture.http.clone(), capture.url.clone(), capture.key.clone(), capture.headers.clone())
}

fn take_models(mut models []Model) []Model {
	mut result := []Model{}
	for models.len > 0 { result << models.pop() }
	result.reverse_in_place()
	return result
}

fn store_models(target &StateWeak, mut models ModelList, mut runtime Runtime) ?Failure {
	mut state := target.upgrade() or { return runtime.state_unavailable_error() }
	defer { state.drop() }
	mut cell := acquire(&state)
	cell.value.fetched_models = take_models(mut models.values)
	id := cell.identity.get().id
	cell.release()
	runtime.notify(id)
	return none
}

fn record_fetch_result(target &StateWeak, failure ?Failure, mut runtime Runtime) {
	if value := failure {
		if mut state := target.upgrade() {
			mut cell := acquire(&state)
			cell.value.last_fetch_error = clone_text(value.alternate_message) or {
				value.message.clone()
			}
			cell.release()
			state.drop()
		}
		runtime.log_error(&value)
	} else {
		if mut state := target.upgrade() {
			mut cell := acquire(&state)
			cell.value.last_fetch_error = none
			cell.release()
			state.drop()
		}
	}
}

pub fn (mut task FetchModelsTask) poll(mut runtime Runtime) Poll[Unit] {
	if task.done { return pending[Unit]() }
	mut failure := ?Failure(none)
	if task.failures.len > 0 {
		failure = task.failures[0].clone()
	} else {
		if task.requests.len == 0 { task.requests << begin_list(task.captures.pop(), mut runtime) }
		mut result := task.requests[0].poll()
		defer { drop_owned(result) }
		if result.state == .pending { return pending[Unit]() }
		if result.state == .failed {
			failure = result.failure.clone()
		} else {
			mut models := result.take()
			defer { drop_owned(models) }
			failure = store_models(&task.target, mut models, mut runtime)
		}
	}
	for task.requests.len > 0 { drop_owned(task.requests.pop()) }
	task.done = true
	if task.record_error {
		record_fetch_result(&task.target, failure, mut runtime)
		return ready[Unit](Unit{})
	}
	if value := failure { return failed[Unit](value) }
	return ready[Unit](Unit{})
}

@[markused]
pub fn (mut task FetchModelsTask) drop() {
	for task.captures.len > 0 { drop_owned(task.captures.pop()) }
	for task.requests.len > 0 { drop_owned(task.requests.pop()) }
	unsafe {
		task.captures.free()
		task.requests.free()
		task.failures.free()
	}
	task.target.drop()
}

pub fn (state &StateHandle) poll_fetch_models(mut runtime Runtime) bool {
	mut cell := acquire(state)
	if cell.value.fetch_tasks.len == 0 {
		cell.release()
		return true
	}
	generation := cell.value.fetch_generation
	mut task := cell.value.fetch_tasks.pop()
	cell.release()
	result := task.poll(mut runtime)
	defer { drop_owned(result) }
	if result.state == .pending {
		mut current := acquire(state)
		if current.value.fetch_generation == generation {
			current.value.fetch_tasks << task
			current.release()
			return false
		}
		current.release()
		task.drop()
		return false
	}
	task.drop()
	return true
}

pub struct AuthTask implements Drop {
mut:
	target       StateWeak
	requests     []Job[Unit]
	should_fetch bool
	done         bool
}

pub fn (mut task AuthTask) poll(mut runtime Runtime) Poll[Unit] {
	if task.done { return pending[Unit]() }
	result := task.requests[0].poll()
	defer { drop_owned(result) }
	if result.state == .pending { return pending[Unit]() }
	task.done = true
	for task.requests.len > 0 { drop_owned(task.requests.pop()) }
	if result.state == .ready && task.should_fetch {
		if mut state := task.target.upgrade() {
			state.restart_fetch_models_task(mut runtime)
			state.drop()
		}
	}
	return if result.state == .failed {
		failed[Unit](result.failure.clone())
	} else {
		ready[Unit](Unit{})
	}
}

@[markused]
pub fn (mut task AuthTask) drop() {
	for task.requests.len > 0 { drop_owned(task.requests.pop()) }
	unsafe { task.requests.free() }
	task.target.drop()
}

pub struct SettingsObserver implements Drop {
mut:
	target   StateWeak
	last_url string
}

pub fn (mut observer SettingsObserver) changed(mut runtime Runtime) {
	mut state := observer.target.upgrade() or { return }
	defer { state.drop() }
	url := api_url(&runtime)
	changed := url != observer.last_url
	observer.last_url = url.clone()
	mut cell := acquire(&state)
	cell.value.keys[0].handle_url_change(url, cell.value.credentials.clone(), cell.identity.downgrade())
	if changed {
		cell.value.fetched_models.clear()
		task := cell.value.authenticate(state.downgrade(), cell.identity.downgrade(), mut runtime)
		id := cell.identity.get().id
		cell.release()
		runtime.detach_auth(task)
		runtime.notify(id)
		return
	}
	id := cell.identity.get().id
	cell.release()
	runtime.notify(id)
}

@[markused]
pub fn (mut observer SettingsObserver) drop() {
	observer.target.drop()
	unsafe { observer.last_url.free() }
}
