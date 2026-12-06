// SPDX-License-Identifier: GPL-3.0-or-later
// Translation of crates/language_model/src/api_key.rs.
module apikeystate

import encoding.utf8
import sync
import sync.arc

pub enum LoadKind { not_loaded not_present failed loaded }
pub enum ApiKeySourceKind { env_var system_keychain }

pub struct ApiKeySource {
pub:
	kind ApiKeySourceKind
	env_var string
}

pub fn (source &ApiKeySource) str() string {
	return if source.kind == .env_var { 'environment variable ${source.env_var}' } else { 'system keychain' }
}

pub struct ApiKey {
	source ApiKeySource
	value arc.Arc[string]
}

pub fn (key &ApiKey) clone() ApiKey {
	return ApiKey{ source: ApiKeySource{ kind: key.source.kind, env_var: key.source.env_var.clone() }, value: key.value.clone() }
}

pub fn (key &'a ApiKey) key['a]() &'a string { return key.value.get() }

pub fn from_env(env_var_name string, key &string) ApiKey {
	return ApiKey{ source: ApiKeySource{ kind: .env_var, env_var: env_var_name }, value: arc.new(key.clone()) }
}

pub struct LoadStatus {
pub:
	kind LoadKind
	error string
pub mut:
	keys []ApiKey
}

pub fn into_authenticate_result(status LoadStatus) !ApiKey {
	match status.kind {
		.loaded { return status.keys[0].clone() }
		.not_loaded, .not_present { return IError(AuthenticateError{ credentials_not_found: true, message: 'Credentials not found' }) }
		.failed { return IError(AuthenticateError{ message: status.error.clone() }) }
	}
}

struct MutexOwner implements Drop {
mut:
	ptr &sync.Mutex = sync.new_mutex()
}
fn (mut mutex MutexOwner) drop() { mutex.ptr.destroy(); unsafe { free(mutex.ptr) } }

struct KeyStateData {
mut:
	mutex MutexOwner
	url string
	env_var EnvVar
	load_status LoadStatus
	load_task []ApiKeyLoad
	notifications u64
}

pub struct ApiKeyState {
	state arc.Arc[KeyStateData]
}

pub fn new(url string, env_var EnvVar) ApiKeyState {
	return ApiKeyState{ state: arc.new(KeyStateData{ url: url, env_var: env_var }) }
}

pub fn (state &ApiKeyState) has_key() bool {
	mut data := unsafe { state.state.get() }
	data.mutex.ptr.lock()
	defer { data.mutex.ptr.unlock() }
	return data.load_status.kind == .loaded
}

pub fn (state &ApiKeyState) env_var_name() string { return state.state.get().env_var.name.clone() }

pub fn (state &ApiKeyState) is_from_env_var() bool {
	mut data := unsafe { state.state.get() }
	data.mutex.ptr.lock()
	defer { data.mutex.ptr.unlock() }
	return data.load_status.kind == .loaded && data.load_status.keys[0].source.kind == .env_var
}

pub fn (state &ApiKeyState) key(url &string, mut log KeyLog) ?arc.Arc[string] {
	mut data := unsafe { state.state.get() }
	data.mutex.ptr.lock()
	defer { data.mutex.ptr.unlock() }
	if data.load_status.kind != .loaded { return none }
	if *url == data.url { return data.load_status.keys[0].value.clone() }
	if data.load_status.keys[0].source.kind == .env_var {
		var_name := data.load_status.keys[0].source.env_var.clone()
		log.warnings << '${var_name} is now being used with URL ${*url}, when initially it was used with URL ${data.url}'
		return data.load_status.keys[0].value.clone()
	}
	// bug case because load_if_needed should be called whenever the url may have changed
	log.errors << 'bug: Attempted to use API key associated with URL ${data.url} instead with URL ${*url}'
	return none
}

pub fn (state &ApiKeyState) store(url string, key ?string, provider arc.Arc[CredentialsProvider]) !StoreTask {
	if state.is_from_env_var() { return error('bug: attempted to store API key in system keychain when API key is from env var') }
	mut data := unsafe { state.state.get() }
	data.mutex.ptr.lock()
	if data.url != url {
		data.url = url.clone()
		data.load_status = LoadStatus{}
		data.load_task.clear()
		data.notifications++
	}
	data.mutex.ptr.unlock()
	mut keys := []string{}
    if value := key { keys << value.clone() }
    return StoreTask{ target: state.state.downgrade(), url: url, keys: keys, provider: provider }
}

pub fn (state &ApiKeyState) handle_url_change(url string, provider arc.Arc[CredentialsProvider]) {
	if state.current_url() != url && !state.is_from_env_var() {
		// loading will continue even though this result task is dropped
		completion := state.load_if_needed(url, provider)
        _ = completion.is_ready()
	}
}

pub fn (state &ApiKeyState) load_cached(url string, provider arc.Arc[CredentialsProvider]) Completion {
	mut data := unsafe { state.state.get() }
	data.mutex.ptr.lock()
	ready := (data.load_status.kind == .not_present || data.load_status.kind == .failed) && data.url == url
	data.mutex.ptr.unlock()
	if ready { return completed() }
	return state.load_if_needed(url, provider)
}

pub fn (state &ApiKeyState) load_if_needed(url string, provider arc.Arc[CredentialsProvider]) Completion {
	mut data := unsafe { state.state.get() }
	data.mutex.ptr.lock()
	defer { data.mutex.ptr.unlock() }
	if data.load_status.kind == .loaded && data.url == url { return completed() }
	env_snapshot := data.env_var.clone()
    if key := env_snapshot.value {
		if key.len > 0 {
			api_key := from_env(data.env_var.name.clone(), &key)
			data.url = url
			data.load_status = LoadStatus{ kind: .loaded, keys: [api_key] }
			data.load_task.clear()
			data.notifications++
			return completed()
		}
	}
	if data.load_task.len > 0 && data.url == url { return data.load_task[0].completion.clone() }
	load_task := load(url.clone(), provider)
	completion := load_task.completion.clone()
	data.url = url
	data.load_status = LoadStatus{}
	data.load_task.clear()
	data.load_task << load_task
	data.notifications++
	return completion
}

fn load(url string, provider arc.Arc[CredentialsProvider]) ApiKeyLoad {
	completion := Completion{ done: arc.new_atomic(false) }
	return ApiKeyLoad{ reader: read_credentials(provider, url), completion: completion.clone(), on_drop: CompleteOnDrop{ completion: completion } }
}

// The GPUI executor drives this poll while the state retains its task. Dropping
// a returned Completion releases only that waiter; it does not cancel loading.
pub fn (state &ApiKeyState) poll(mut host CredentialsHost) {
	mut data := unsafe { state.state.get() }
	data.mutex.ptr.lock()
	defer { data.mutex.ptr.unlock() }
	if data.load_task.len == 0 { return }
	mut task := data.load_task.pop()
	result := load_from_system_keychain_impl(mut task.reader, mut host)
	if !result.ready { data.load_task << task; return }
	data.url = task.reader.url.clone()
	data.load_status = result.status
	data.notifications++
	task.completion.done.store(true)
}

pub fn (state &ApiKeyState) current_url() string {
	mut data := unsafe { state.state.get() }
	data.mutex.ptr.lock()
	defer { data.mutex.ptr.unlock() }
	return data.url.clone()
}

pub fn (state &ApiKeyState) load_kind() LoadKind {
	mut data := unsafe { state.state.get() }
	data.mutex.ptr.lock()
	defer { data.mutex.ptr.unlock() }
	return data.load_status.kind
}

pub fn (state &ApiKeyState) notification_count() u64 { return state.state.get().notifications }

pub fn set_credentials_read_gate(mut host CredentialsHost, gate CredentialsReadGate) { host.install_gate(gate) }

pub fn read_credentials(provider arc.Arc[CredentialsProvider], url string) CredentialsReadTask {
	return CredentialsReadTask{ provider: provider, url: url }
}

pub struct CredentialsReadTask {
	provider arc.Arc[CredentialsProvider]
	url string
mut:
	gate_subscription []NativeLease
	read_request []NativeLease
	started bool
}

pub fn (mut task CredentialsReadTask) poll(mut host CredentialsHost) ReadPoll {
	if !task.started {
		if task.gate_subscription.len > 0 {
			ready := host.poll_gate(task.gate_subscription[0].id) or { return ReadPoll{ state: .failed, error: err.msg() } }
			if !ready { return ReadPoll{} }
			task.gate_subscription.clear()
		}
		if host.gate_disabled() {
			lease := host.subscribe_gate() or { return ReadPoll{ state: .failed, error: err.msg() } }
			task.gate_subscription << lease
			return ReadPoll{}
		}
		lease := host.start_read(task.provider.get().id, &task.url) or { return ReadPoll{ state: .failed, error: err.msg() } }
		task.read_request << lease
		task.started = true
	}
	return host.poll_read(task.read_request[0].id)
}

pub fn load_from_system_keychain(url string, provider arc.Arc[CredentialsProvider]) AuthenticationTask {
	return AuthenticationTask{ reader: read_credentials(provider, url) }
}

pub struct AuthenticationTask {
mut:
	reader CredentialsReadTask
	done bool
}

pub fn (mut task AuthenticationTask) poll(mut host CredentialsHost) !AuthenticationPoll {
	if task.done { return error('authentication task already completed') }
	result := load_from_system_keychain_impl(mut task.reader, mut host)
	if !result.ready { return AuthenticationPoll{} }
	task.done = true
	key := into_authenticate_result(result.status)!
	return AuthenticationPoll{ ready: true, keys: [key] }
}

struct StatusPoll { ready bool status LoadStatus }

fn load_from_system_keychain_impl(mut task CredentialsReadTask, mut host CredentialsHost) StatusPoll {
	if task.url == '' { return StatusPoll{ ready: true, status: LoadStatus{ kind: .not_present } } }
	read_result := task.poll(mut host)
	if read_result.state == .pending { return StatusPoll{} }
	if read_result.state == .failed { return StatusPoll{ ready: true, status: LoadStatus{ kind: .failed, error: read_result.error } } }
	if !read_result.present { return StatusPoll{ ready: true, status: LoadStatus{ kind: .not_present } } }
	if !utf8.validate(read_result.secret.data, read_result.secret.len) { return StatusPoll{ ready: true, status: LoadStatus{ kind: .failed, error: 'API key for URL ${task.url} is not utf8' } } }
	value := read_result.secret.bytestr()
	key := ApiKey{ source: ApiKeySource{ kind: .system_keychain }, value: arc.new(value) }
	return StatusPoll{ ready: true, status: LoadStatus{ kind: .loaded, keys: [key] } }
}

struct ApiKeyLoad {
mut:
	reader CredentialsReadTask
	completion Completion
	on_drop CompleteOnDrop
}

pub struct Completion {
	done arc.Atomic[bool]
}
pub fn (completion &Completion) clone() Completion { return Completion{ done: completion.done.clone() } }
pub fn (completion &Completion) is_ready() bool { return completion.done.load() }
fn completed() Completion { return Completion{ done: arc.new_atomic(true) } }

struct CompleteOnDrop implements Drop {
mut:
	completion Completion
}
fn (mut guard CompleteOnDrop) drop() { guard.completion.done.store(true); guard.completion.done.drop() }

pub struct StoreTask {
	target arc.Weak[KeyStateData]
	url string
	keys []string
	provider arc.Arc[CredentialsProvider]
mut:
	request []NativeLease
	done bool
pub mut:
	logged_errors []string
}

pub fn (mut task StoreTask) poll(mut host CredentialsHost) !bool {
	if task.done { return error('credential mutation task already completed') }
	if task.request.len == 0 {
		lease := if task.keys.len > 0 {
            key := task.keys[0].clone()
			username := 'Bearer'
            bytes := key.bytes()
            host.start_write(task.provider.get().id, &task.url, &username, &bytes)
		} else { host.start_delete(task.provider.get().id, &task.url) } or {
			task.logged_errors << err.msg()
			task.finish()!
			return true
		}
		task.request << lease
	}
	request_id := task.request[0].id
    result := host.poll_mutation(request_id)
	if result.state == .pending { return false }
	if result.state == .failed { task.logged_errors << result.error }
	task.finish()!
	return true
}

fn (mut task StoreTask) finish() ! {
	task.done = true
	owner := task.target.upgrade() or { return error('API key state was released') }
	mut data := unsafe { owner.get() }
	data.mutex.ptr.lock()
	defer { data.mutex.ptr.unlock() }
	if data.url != task.url { return }
	data.load_task.clear()
	data.load_status = if task.keys.len > 0 {
        key := task.keys[0].clone()
		LoadStatus{ kind: .loaded, keys: [ApiKey{ source: ApiKeySource{ kind: .system_keychain }, value: arc.new(key.clone()) }] }
	} else { LoadStatus{ kind: .not_present } }
	data.notifications++
}
