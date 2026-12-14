// SPDX-License-Identifier: GPL-3.0-or-later
module openaisubscribed

import sync.arc
import sync

pub enum TaskKind {
	load
	sign_in
	refresh
	catalog
	delete_credentials
}

// Each shared task retains the services captured by the original async move
// closure. The explicit executor below owns the mutable coroutine frame; this
// Arc owns its actual captured service allocations for every joined waiter.
struct TaskCapture implements Drop {
pub:
	id                   u64
	kind                 TaskKind
	client               Client
	credentials_provider CredentialsProvider
mut:
	mutex  sync.RwMutex
	result []TaskOutcome
}

pub struct SharedTask implements IClone {
	capture arc.Arc[TaskCapture]
}

pub fn (task &SharedTask) clone() SharedTask { return SharedTask{ capture: task.capture.clone() } }

pub fn (task &SharedTask) id() u64 { return task.capture.get().id }

pub fn (task &SharedTask) same_task(other &SharedTask) bool {
	return arc.ptr_eq(&task.capture, &other.capture)
}

pub struct TaskOutcome implements IClone {
pub:
	failed      bool
	no_api_key  bool
	error       string
	credentials []CodexCredentials
}

pub enum SignInState {
	idle
	authorizing
	persisting_credentials
}

enum JobPhase {
	start
	credentials_wait
	io
	token
	persist
	catalog_wait
	catalog_io
	fatal_delete
}

struct StateJob implements Owned, Drop {
mut:
	closed        bool
	task          SharedTask
	phase         JobPhase
	generation    u64
	start_ms      u64
	wait_start_ms u64
	detached      bool
	io            []Operation
	tokens        []TokenJob
	oauth         []OAuthJob
	catalog       []CatalogJob
	waiting       []SharedTask
	credentials   []CodexCredentials
	error         string
}

struct JobStep implements IClone {
	done    bool
	outcome TaskOutcome
}

pub struct FreshCredentials implements IClone {
pub:
	failed      bool
	no_api_key  bool
	error       string
	credentials []CodexCredentials
	tasks       []SharedTask
}

pub struct State implements Owned, Drop {
pub mut:
	credentials              []CodexCredentials
	sign_in_state            SignInState
	auth_generation          u64
	model_catalog_generation u64
pub:
	http_client          Client
	credentials_provider CredentialsProvider
	client_version       string
mut:
	models         []ChatGptModel
	sign_in_task   []SharedTask
	refresh_tasks  []SharedTask
	load_tasks     []SharedTask
	auth_errors    []arc.Arc[string]
	catalog_errors []arc.Arc[string]
	jobs           []StateJob
	detached       map[u64]bool
	next_task_id   u64
}

pub fn (mut state State) drop() {
	for index in 0 .. state.jobs.len {
		state.jobs[index].task.complete(TaskOutcome{ failed: true, error: 'GPUI State entity was dropped' })
	}
	state.credentials = []CodexCredentials{}
	state.http_client.resource.drop()
	state.credentials_provider.resource.drop()
	unsafe { state.client_version.free() }
	state.models = []ChatGptModel{}
	state.sign_in_task = []SharedTask{}
	state.refresh_tasks = []SharedTask{}
	state.load_tasks = []SharedTask{}
	state.auth_errors = []arc.Arc[string]{}
	state.catalog_errors = []arc.Arc[string]{}
	state.jobs = []StateJob{}
	state.detached = map[u64]bool{}
}

pub fn new_state(client Client, provider CredentialsProvider) State {
	task := SharedTask{ capture: new_capture(1, .load, client.clone(), provider.clone()) }
	return State{ http_client: client, credentials_provider: provider, client_version: model_catalog_client_version.to_owned(), models: all_models(), load_tasks: [task.clone()], jobs: [StateJob{ task: task }], next_task_id: 1 }
}

fn (mut state State) make_task(kind TaskKind) SharedTask {
	state.next_task_id++
	return SharedTask{ capture: new_capture(state.next_task_id, kind, state.http_client.clone(), state.credentials_provider.clone()) }
}

pub fn (state &State) is_authenticated() bool { return state.credentials.len > 0 }

pub fn (state &'a State) email['a]() ?&'a string {
	if state.credentials.len == 0 || state.credentials[0].email_values.len == 0 { return none }
	return &state.credentials[0].email_values[0]
}

pub fn (state &State) is_signing_in() bool { return state.sign_in_state != .idle }

pub fn (state &State) is_sign_in_cancellable() bool { return state.sign_in_state == .authorizing }

pub fn (mut state State) begin_persisting_credentials(host &Host) {
	if state.sign_in_state == .authorizing {
		state.sign_in_state = .persisting_credentials
		host.notify()
	}
}

pub fn (state &State) last_auth_error() ?arc.Arc[string] {
	if state.auth_errors.len == 0 { return none }
	return state.auth_errors[0].clone()
}

pub fn (state &State) model_catalog_error() ?arc.Arc[string] {
	if state.catalog_errors.len == 0 { return none }
	return state.catalog_errors[0].clone()
}

pub fn (state &'a State) available_models['a]() &'a []ChatGptModel { return &state.models }

pub fn (state &State) default_model() ?ChatGptModel {
	if state.models.len == 0 { return none }
	return state.models[0].clone()
}

pub fn (state &State) default_fast_model() ?ChatGptModel {
	for model in state.models { if *model.id() == 'gpt-5.6-luna' { return model.clone() } }
	return none
}

pub fn (state &State) load_task() ?SharedTask {
	if state.load_tasks.len == 0 { return none }
	return state.load_tasks[0].clone()
}

pub fn (_ &State) task_result(task &SharedTask) ?TaskOutcome { return task.result() }

pub fn (mut state State) refresh_model_catalog(host &Host) SharedTask {
	state.model_catalog_generation++
	task := state.make_task(.catalog)
	state.jobs << StateJob{ task: task.clone(), phase: .credentials_wait, generation: state.model_catalog_generation, start_ms: host.monotonic_ms() }
	return task
}

pub fn (mut state State) reset_model_catalog() {
	state.model_catalog_generation++
	state.models = all_models()
	state.catalog_errors = []arc.Arc[string]{}
}

pub fn (mut state State) sign_in(host &Host) {
	if state.is_signing_in() { return }
	task := state.make_task(.sign_in)
	state.jobs << StateJob{ task: task.clone() }
	state.auth_errors = []arc.Arc[string]{}
	state.sign_in_state = .authorizing
	state.sign_in_task = [task]
	host.notify()
}

pub fn (mut state State) cancel_sign_in(host &Host) {
	if state.sign_in_state == .authorizing {
		state.sign_in_state = .idle
		state.sign_in_task = []SharedTask{}
		state.cancel_unshared_jobs()
		host.notify()
	}
}

pub fn (mut state State) sign_out(host &Host) SharedTask {
	state.auth_generation++
	state.credentials = []CodexCredentials{}
	state.sign_in_state = .idle
	state.sign_in_task = []SharedTask{}
	state.refresh_tasks = []SharedTask{}
	state.auth_errors = []arc.Arc[string]{}
	state.reset_model_catalog()
	state.cancel_unshared_jobs()
	host.notify()
	task := state.make_task(.delete_credentials)
	state.jobs << StateJob{ task: task.clone() }
	return task
}

pub fn get_fresh_credentials(mut state State, host &Host) FreshCredentials {
	if state.credentials.len == 0 {
		return FreshCredentials{ failed: true, no_api_key: true, error: 'No API key configured for ChatGPT Subscription' }
	}
	if !state.credentials[0].is_expired(now_ms(host)) {
		return FreshCredentials{ credentials: [state.credentials[0].clone()] }
	}
	if state.refresh_tasks.len > 0 {
		return FreshCredentials{ tasks: [state.refresh_tasks[0].clone()] }
	}
	task := state.make_task(.refresh)
	state.jobs << StateJob{ task: task.clone(), generation: state.auth_generation, credentials: [state.credentials[0].clone()] }
	state.refresh_tasks = [task.clone()]
	return FreshCredentials{ tasks: [task] }
}

// The embedding executor calls poll after an I/O wake or timer wake. Pending
// operations never block this method. It visits only frames present at entry;
// tasks spawned by a frame start on the next executor turn.
pub fn (mut state State) poll(host &Host) {
	count := state.jobs.len
	mut pending := []StateJob{}
	for _ in 0 .. count {
		mut job := state.jobs.pop_left()
		if job.task.capture.strong_count() == 1 && !state.detached[job.task.id()] {
			job.drop()
			continue
		}
		step := state.advance_job(mut job, host)
		if step.done {
			job.task.complete(step.outcome.clone())
			job.drop()
		} else {
			pending << job
		}
	}
	for pending.len > 0 { state.jobs << pending.pop_left() }
}

fn (mut state State) advance_job(mut job StateJob, host &Host) JobStep {
	match job.task.capture.get().kind {
		.load { return state.advance_load(mut job, host) }
		.sign_in { return state.advance_sign_in(mut job, host) }
		.refresh { return state.advance_refresh(mut job, host) }
		.catalog { return state.advance_catalog(mut job, host) }
		.delete_credentials { return state.advance_delete(mut job, host) }
	}
}

fn (mut state State) advance_load(mut job StateJob, host &Host) JobStep {
	if job.phase == .start {
		operation := job.task.capture.get().credentials_provider.begin(job.task.capture.get().credentials_provider.resource.get(), OperationRequest{ kind: .read_credentials, key: credentials_key }) or {
			message := 'Failed to load ChatGPT subscription credentials: ${err.msg()}'
			host.log(&message)
			return state.finish_load(host)
		}
		job.io = [operation]
		job.phase = .io
	}
	if job.phase == .io {
		value := job.io[0].poll()
		result := &value
		if result.status == .pending { return JobStep{} }
		if state.auth_generation == 0 {
			if failure := copy_option(result.failure) {
				message := 'Failed to load ChatGPT subscription credentials: ${failure}'
				host.log(&message)
			} else if result.present {
				if credentials := host.codec.parse_credentials(&result.bytes) {
					state.auth_generation++
					state.credentials = [credentials]
				} else {
					message := 'Failed to deserialize ChatGPT subscription credentials: ${err.msg()}'
					host.log(&message)
				}
			}
			if state.is_authenticated() {
				job.waiting = [state.refresh_model_catalog(host)]
				job.wait_start_ms = host.monotonic_ms()
				job.phase = .catalog_wait
			}
		}
		if job.phase != .catalog_wait { return state.finish_load(host) }
	}
	if wait_for_model_catalog(mut state, mut job, host) { return state.finish_load(host) }
	return JobStep{}
}

fn (mut state State) finish_load(host &Host) JobStep {
	state.load_tasks = []SharedTask{}
	host.notify()
	return JobStep{ done: true }
}

fn (mut state State) advance_sign_in(mut job StateJob, host &Host) JobStep {
	if job.phase == .start {
		oauth := do_oauth_flow(job.task.capture.get().client.clone(), host) or { return state.sign_in_failed(err.msg(), false, host) }
		job.oauth = [oauth]
		job.phase = .token
	}
	if job.phase == .token {
		value := job.oauth[0].poll(host)
		result := &value
		if result.pending { return JobStep{} }
		if result.failed { return state.sign_in_failed(result.error.clone(), false, host) }
		job.credentials = result.credentials.clone()
		state.begin_persisting_credentials(host)
		bytes := host.codec.serialize_credentials(&job.credentials[0]) or { return state.sign_in_failed(err.msg(), true, host) }
		operation := job.task.capture.get().credentials_provider.begin(job.task.capture.get().credentials_provider.resource.get(), OperationRequest{ kind: .write_credentials, key: credentials_key, username: 'Bearer', bytes: bytes }) or { return state.sign_in_failed(err.msg(), true, host) }
		job.io = [operation]
		job.phase = .persist
		// Persistence has a distinct suspension point and cannot be cancelled.
		return JobStep{}
	}
	if job.phase == .persist {
		value := job.io[0].poll()
		result := &value
		if result.status == .pending { return JobStep{} }
		if failure := copy_option(result.failure) {
			return state.sign_in_failed(failure, true, host)
		}
		state.auth_generation++
		state.credentials = job.credentials.clone()
		state.auth_errors = []arc.Arc[string]{}
		job.waiting = [state.refresh_model_catalog(host)]
		job.wait_start_ms = host.monotonic_ms()
		job.phase = .catalog_wait
	}
	if wait_for_model_catalog(mut state, mut job, host) {
		state.sign_in_state = .idle
		state.sign_in_task = []SharedTask{}
		host.notify()
		return JobStep{ done: true }
	}
	return JobStep{}
}

fn (mut state State) sign_in_failed(message string, persisting bool, host &Host) JobStep {
	log := if persisting {
		'ChatGPT subscription sign-in failed to persist credentials: ${message}'
	} else {
		'ChatGPT subscription sign-in failed: ${message}'
	}
	host.log(&log)
	state.sign_in_state = .idle
	state.sign_in_task = []SharedTask{}
	state.auth_errors = [arc.new(if persisting {
		'Failed to save credentials. Please try again.'.to_owned()
	} else {
		'Sign-in failed. Please try again.'.to_owned()
	})]
	host.notify()
	return JobStep{ done: true }
}

fn (mut state State) advance_refresh(mut job StateJob, host &Host) JobStep {
	if job.phase == .start {
		token := refresh_token(&job.task.capture.get().client, &job.credentials[0].refresh_token) or { return state.refresh_failed(mut job, err.msg(), false, host) }
		job.tokens = [token]
		job.phase = .token
	}
	if job.phase == .token {
		value := job.tokens[0].poll(&host.codec)
		result := &value
		if result.pending { return JobStep{} }
		if result.failed {
			return state.refresh_failed(mut job, result.error.clone(), result.fatal, host)
		}
		refreshed := credentials_from_tokens(&result.tokens, host)
		if state.auth_generation != job.generation {
			state.refresh_tasks = []SharedTask{}
			return JobStep{ done: true, outcome: TaskOutcome{ failed: true, error: 'Sign-out occurred during token refresh' } }
		}
		job.credentials = [refreshed]
		bytes := host.codec.serialize_credentials(&job.credentials[0]) or {
			state.refresh_tasks = []SharedTask{}
			return JobStep{ done: true, outcome: TaskOutcome{ failed: true, error: err.msg() } }
		}
		operation := job.task.capture.get().credentials_provider.begin(job.task.capture.get().credentials_provider.resource.get(), OperationRequest{ kind: .write_credentials, key: credentials_key, username: 'Bearer', bytes: bytes }) or {
			state.refresh_tasks = []SharedTask{}
			return JobStep{ done: true, outcome: TaskOutcome{ failed: true, error: err.msg() } }
		}
		job.io = [operation]
		job.phase = .persist
		return JobStep{}
	}
	if job.phase == .persist {
		value := job.io[0].poll()
		result := &value
		if result.status == .pending { return JobStep{} }
		state.refresh_tasks = []SharedTask{}
		if failure := copy_option(result.failure) {
			return JobStep{ done: true, outcome: TaskOutcome{ failed: true, error: failure.clone() } }
		}
		state.credentials = job.credentials.clone()
		return JobStep{ done: true, outcome: TaskOutcome{ credentials: job.credentials.clone() } }
	}
	if job.phase == .fatal_delete {
		value := job.io[0].poll()
		result := &value
		if result.status == .pending { return JobStep{} }
		if failure := copy_option(result.failure) { host.log(&failure) }
		return JobStep{ done: true, outcome: TaskOutcome{ failed: true, error: job.error.clone() } }
	}
	return JobStep{}
}

fn (mut state State) refresh_failed(mut job StateJob, message string, fatal bool, host &Host) JobStep {
	state.refresh_tasks = []SharedTask{}
	if !fatal {
		log := 'ChatGPT subscription token refresh failed transiently: ${message}'
		host.log(&log)
		return JobStep{ done: true, outcome: TaskOutcome{ failed: true, error: message } }
	}
	log := 'ChatGPT subscription token refresh failed fatally: ${message}'
	host.log(&log)
	state.credentials = []CodexCredentials{}
	state.auth_errors = [arc.new('Your session has expired. Please sign in again.'.to_owned())]
	state.reset_model_catalog()
	host.notify()
	job.error = message
	operation := job.task.capture.get().credentials_provider.begin(job.task.capture.get().credentials_provider.resource.get(), OperationRequest{ kind: .delete_credentials, key: credentials_key }) or {
		text := err.msg()
		host.log(&text)
		return JobStep{ done: true, outcome: TaskOutcome{ failed: true, error: job.error.clone() } }
	}
	job.io = [operation]
	job.phase = .fatal_delete
	return JobStep{}
}

fn (mut state State) advance_catalog(mut job StateJob, host &Host) JobStep {
	if job.phase == .credentials_wait {
		if job.waiting.len == 0 {
			fresh := get_fresh_credentials(mut state, host)
			if fresh.failed {
				return state.finish_catalog(mut job, CatalogPoll{ failed: true, error: fresh.error.clone() }, host)
			}
			job.waiting = fresh.tasks.clone()
			job.credentials = fresh.credentials.clone()
		}
		if job.waiting.len > 0 {
			if value := state.task_result(&job.waiting[0]) {
				if value.failed {
					return state.finish_catalog(mut job, CatalogPoll{ failed: true, error: value.error.clone() }, host)
				}
				job.credentials = value.credentials.clone()
				job.waiting = []SharedTask{}
			} else {
				return JobStep{}
			}
		}
		catalog := list_models(&job.task.capture.get().client, &job.credentials[0], &state.client_version) or { return state.finish_catalog(mut job, CatalogPoll{ failed: true, error: err.msg() }, host) }
		job.catalog = [catalog]
		job.phase = .catalog_io
		job.start_ms = host.monotonic_ms()
	}
	value := job.catalog[0].poll(&host.codec)
	if !value.pending { return state.finish_catalog(mut job, value, host) }
	if host.monotonic_ms() - job.start_ms >= model_catalog_request_timeout_ms {
		return state.finish_catalog(mut job, CatalogPoll{ failed: true, error: 'ChatGPT models request timed out after 60s' }, host)
	}
	return JobStep{}
}

fn (mut state State) finish_catalog(mut job StateJob, result CatalogPoll, host &Host) JobStep {
	input := &result
	if state.model_catalog_generation == job.generation {
		if input.failed {
			state.catalog_errors = [arc.new('Failed to load models: ${input.error}')]
		} else {
			state.models = input.models.clone()
			state.catalog_errors = []arc.Arc[string]{}
		}
		host.notify()
	}
	outcome := TaskOutcome{ failed: input.failed, error: input.error.clone() }
	if state.detached[job.task.id()] { log_model_catalog_error(&outcome, host) }
	return JobStep{ done: true, outcome: outcome }
}

fn (mut state State) advance_delete(mut job StateJob, _ &Host) JobStep {
	if job.phase == .start {
		operation := job.task.capture.get().credentials_provider.begin(job.task.capture.get().credentials_provider.resource.get(), OperationRequest{ kind: .delete_credentials, key: credentials_key }) or { return JobStep{ done: true, outcome: TaskOutcome{ failed: true, error: 'Failed to delete ChatGPT subscription credentials from keychain: ${err.msg()}' } } }
		job.io = [operation]
		job.phase = .io
	}
	value := job.io[0].poll()
	result := &value
	if result.status == .pending { return JobStep{} }
	if failure := copy_option(result.failure) {
		return JobStep{ done: true, outcome: TaskOutcome{ failed: true, error: 'Failed to delete ChatGPT subscription credentials from keychain: ${failure}' } }
	}
	return JobStep{ done: true }
}

fn wait_for_model_catalog(mut state State, mut job StateJob, host &Host) bool {
	if job.waiting.len == 0 { return true }
	if result := state.task_result(&job.waiting[0]) {
		log_model_catalog_error(&result, host)
		job.waiting = []SharedTask{}
		return true
	}
	if host.monotonic_ms() - job.wait_start_ms >= model_catalog_wait_timeout_ms {
		id := job.waiting[0].id()
		state.detached[id] = true
		job.waiting = []SharedTask{}
		return true
	}
	return false
}

pub fn log_model_catalog_error(result &TaskOutcome, host &Host) {
	if result.failed {
		message := 'Failed to refresh ChatGPT models: ${result.error}'
		host.log(&message)
	}
}

// Shared future results use a real Arc-owned, synchronized result slot. No
// pointer or borrow escapes either critical section. Initialization happens
// after placement in Arc, before the first owner can be cloned.
fn new_capture(id u64, kind TaskKind, client Client, provider CredentialsProvider) arc.Arc[TaskCapture] {
	owner := arc.new(TaskCapture{ id: id, kind: kind, client: client, credentials_provider: provider })
	mut cell := unsafe { owner.get() }
	cell.mutex.init()
	return owner
}

fn (mut capture TaskCapture) drop() {
	capture.mutex.destroy()
	capture.client.resource.drop()
	capture.credentials_provider.resource.drop()
	capture.result = []TaskOutcome{}
}

fn (task &SharedTask) complete(outcome TaskOutcome) {
	mut cell := unsafe { task.capture.get() }
	cell.mutex.lock()
	defer { cell.mutex.unlock() }
	if cell.result.len == 0 { cell.result = [outcome] }
}

pub fn (task &SharedTask) result() ?TaskOutcome {
	mut cell := unsafe { task.capture.get() }
	cell.mutex.rlock()
	defer { cell.mutex.runlock() }
	if cell.result.len == 0 { return none }
	return cell.result[0].clone()
}

fn (mut state State) cancel_unshared_jobs() {
	mut index := state.jobs.len
	for index > 0 {
		index--
		if state.jobs[index].task.capture.strong_count() == 1 && !state.detached[state.jobs[index].task.id()] {
			state.jobs[index].task.complete(TaskOutcome{ failed: true, error: 'Task was cancelled' })
			state.jobs.delete(index)
		}
	}
}

// V's current ownership lowering can omit the cleanup of popped coroutine
// frames. Explicit completion/cancellation closes this real owner idempotently.
@[markused]
fn (mut job StateJob) drop() {
	if job.closed { return }
	job.closed = true
	job.task.capture.drop()
	job.io = []Operation{}
	job.tokens = []TokenJob{}
	job.oauth = []OAuthJob{}
	job.catalog = []CatalogJob{}
	job.waiting = []SharedTask{}
	job.credentials = []CodexCredentials{}
	job.error = ''
}
