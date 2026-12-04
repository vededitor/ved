// SPDX-License-Identifier: GPL-3.0-or-later
module llamacpp

struct TaskState {
mut:
	ready   bool
	failure []Failure
}

pub struct Task implements IClone {
	state SharedCell[TaskState]
}

fn pending_task() Task { return Task{ state: shared_cell(TaskState{}) } }

fn ready_task(failure []Failure) Task {
	return Task{ state: shared_cell(TaskState{ ready: true, failure: failure }) }
}

pub fn (task &Task) clone() Task { return Task{ state: task.state.clone() } }

fn (task &Task) complete(failure []Failure) {
	mut guard := write_recover(&task.state)
	defer { guard.drop() }
	mut value := unsafe { guard.get() }
	if !value.ready {
		value.ready = true
		value.failure = failure
	}
}

pub struct TaskPoll implements IClone {
pub:
	pending bool
	failure []Failure
}

pub fn (task &Task) poll() TaskPoll {
	mut guard := read_recover(&task.state)
	defer { guard.drop() }
	value := guard.get()
	return TaskPoll{ pending: !value.ready, failure: value.failure.clone() }
}

pub struct State implements Owned {
pub mut:
	api_key_state           ApiKeyState
	fetched_models          []Model
	settings_value          Settings
	ai_disabled             bool
	last_fetch_models_error ?string
pub:
	credentials_provider CredentialsProvider
	http_client          HttpClient
	capability_cells     SharedCell[map[string]LiveCapabilities]
	loading_progress     SharedCell[map[string]string]
mut:
	fetch_jobs   []FetchJob
	model_events []EventLoop
	key_jobs     []KeyFrame
}

pub fn (state &State) is_authenticated() bool { return state.fetched_models.len > 0 }

fn api_key_for(state &ApiKeyState, url &string) ?string {
	if state.url != *url && !state.from_env { return none }
	return copy_option(state.key)
}

fn operation_request(state &State, kind OperationKind) NativeRequest {
	url := api_url(&state.settings_value)
	return NativeRequest{ kind: kind, api_url: url.clone(), api_key: api_key_for(&state.api_key_state, &url), headers: state.settings_value.custom_headers.clone() }
}

fn clear_progress(progress &SharedCell[map[string]string]) {
	mut guard := write_recover(progress)
	defer { guard.drop() }
	mut values := unsafe { guard.get() }
	values.clear()
}

fn key_start(mut state State, kind OperationKind, key ?string, host &Host) !KeyOperation {
	url := api_url(&state.settings_value)
	return host.key_operation(&state.credentials_provider, state.api_key_state.clone(), NativeRequest{ kind: kind, api_url: url, key_value: key })!
}

pub fn (mut state State) set_api_key(key ?string, host &Host) Task {
	ticket := pending_task()
	mut frame := KeyFrame{ ticket: ticket.clone(), store: true }
	if started := key_start(mut state, .key_store, key, host) {
		state.api_key_state = started.state.clone()
		frame.operations = [Operation{ owner: started.operation.owner.clone(), index: started.operation.index }]
	} else {
		frame.failures = [failure_from(err)]
	}
	state.fetched_models = []Model{}
	state.model_events = []EventLoop{}
	clear_progress(&state.loading_progress)
	state.key_jobs << frame
	return ticket
}

pub fn (mut state State) authenticate(host &Host) Task {
	ticket := pending_task()
	mut frame := KeyFrame{ ticket: ticket.clone() }
	if started := key_start(mut state, .key_load, none, host) {
		state.api_key_state = started.state.clone()
		frame.operations = [Operation{ owner: started.operation.owner.clone(), index: started.operation.index }]
	} else {
		frame.failures = [failure_from(err)]
	}
	if state.is_authenticated() { return ready_task([]Failure{}) }
	state.key_jobs << frame
	return ticket
}

struct KeyFrame implements Owned, Drop {
mut:
	closed     bool
	ticket     Task
	store      bool
	loaded     bool
	operations []Operation
	failures   []Failure
	fetches    []Task
}

fn (mut state State) poll_key_frame(mut frame KeyFrame, host &Host) bool {
	if !frame.loaded {
		if frame.operations.len > 0 {
			result := frame.operations[0].poll()
			value := &result
			if value.status == .pending { return false }
			if failure := copy_option(value.failure) { frame.failures = [failure] }
			if key := copy_option(value.key_state) { state.api_key_state = key }
		}
		frame.loaded = true
		if frame.store {
			state.restart_fetch_models_task(host)
			frame.ticket.complete(frame.failures.clone())
			return true
		}
		if frame.failures.len > 0 && frame.failures[0].kind != .credentials_not_found {
			message := 'failed to load llama.cpp API key: ${frame.failures[0].message}'
			host.log(&message)
		}
		frame.fetches = [state.start_fetch_models(host)]
	}
	value := frame.fetches[0].poll()
	if value.pending { return false }
	if value.failure.len > 0 {
		failure := &value.failure[0]
		frame.ticket.complete([Failure{
			kind:                        if failure.connection_refused_in_chain || failure.kind == .connection_refused {
				.connection_refused
			} else {
				.other
			}
			message:                     failure.message.clone()
			connection_refused_in_chain: failure.connection_refused_in_chain
		}])
	} else {
		frame.ticket.complete([]Failure{})
	}
	return true
}

fn failure_from(failure IError) Failure {
	if failure is Failure {
		return Failure{ kind: failure.kind, message: failure.message.clone(), connection_refused_in_chain: failure.connection_refused_in_chain }
	}
	return Failure{ kind: .other, message: failure.msg() }
}

struct PropsProbe implements Owned {
mut:
	entry     ModelEntry
	operation Operation
}

enum FetchPhase {
	entries
	props
}

struct FetchJob implements Owned, Drop {
mut:
	closed      bool
	ticket      Task
	client      HttpClient
	request     NativeRequest
	phase       FetchPhase
	operations  []Operation
	failures    []Failure
	entries     []ModelEntry
	next_entry  int
	probes      []PropsProbe
	models      []Model
	loading_ids map[string]bool
	router      bool
}

@[markused]
fn (mut job FetchJob) drop() {
	if job.closed { return }
	job.closed = true
	// Dropping the source oneshot sender resolves its receiver as Ok(()).
	job.ticket.complete([]Failure{})
	job.ticket.state.drop()
	job.client.owner.drop()
	job.request = NativeRequest{}
	job.operations = []Operation{}
	job.failures = []Failure{}
	job.entries = []ModelEntry{}
	job.probes = []PropsProbe{}
	job.models = []Model{}
	job.loading_ids = map[string]bool{}
}

struct DiscoveryPoll implements IClone {
	pending     bool
	failures    []Failure
	models      []Model
	loading_ids map[string]bool
	router      bool
}

pub fn (state &State) fetch_models(host &Host) FetchJob {
	request := operation_request(state, .models)
	ticket := pending_task()
	mut job := FetchJob{ ticket: ticket, client: state.http_client.clone(), request: request.clone() }
	if started := host.begin(&state.http_client, request) {
		job.operations = [started]
	} else {
		job.failures = [failure_from(err)]
	}
	return job
}

fn (mut job FetchJob) poll(host &Host) DiscoveryPoll {
	if job.failures.len > 0 { return DiscoveryPoll{ failures: job.failures.clone() } }
	if job.phase == .entries {
		result := job.operations[0].poll()
		value := &result
		if value.status == .pending { return DiscoveryPoll{ pending: true } }
		if failure := copy_option(value.failure) { return DiscoveryPoll{ failures: [failure] } }
		job.entries = value.entries.clone()
		for entry in value.entries {
			if entry.router { job.router = true }
			if entry.loading { job.loading_ids[entry.id.clone()] = true }
		}
		job.operations = []Operation{}
		job.phase = .props
		if !job.router {
			request := NativeRequest{ kind: .props, api_url: job.request.api_url.clone(), api_key: copy_option(job.request.api_key), headers: job.request.headers.clone() }
			if started := host.begin(&job.client, request) {
				job.operations = [started]
			} else {
				message := err.msg()
				host.log(&message)
				return job.finish_without_props()
			}
		}
	}
	if !job.router {
		result := job.operations[0].poll()
		value := &result
		if value.status == .pending { return DiscoveryPoll{ pending: true } }
		if failure := copy_option(value.failure) { host.log(&failure.message) }
		mut models := []Model{}
		for entry in job.entries {
			if value.failure == none {
				if props := copy_option(value.props) {
					models << model_from_entry(&entry, &props)
				} else {
					models << model_from_entry(&entry, none)
				}
			} else {
				models << model_from_entry(&entry, none)
			}
		}
		return DiscoveryPoll{ models: models, loading_ids: job.loading_ids.clone() }
	}
	// At most five loaded-model probes are in flight. Unloaded models never
	// issue /props, so listing cannot trigger an expensive router load.
	for job.next_entry < job.entries.len && job.probes.len < 5 {
		entry := job.entries[job.next_entry].clone()
		job.next_entry++
		if !entry.loaded {
			job.models << model_from_entry(&entry, none)
			continue
		}
		request := NativeRequest{ kind: .props, api_url: job.request.api_url.clone(), api_key: copy_option(job.request.api_key), headers: job.request.headers.clone(), model: entry.id.clone() }
		if started := host.begin(&job.client, request) {
			job.probes << PropsProbe{ entry: entry, operation: started }
		} else {
			message := err.msg()
			host.log(&message)
			job.models << model_from_entry(&entry, none)
		}
	}
	count := job.probes.len
	for _ in 0 .. count {
		mut probe := job.probes.pop_left()
		result := probe.operation.poll()
		value := &result
		if value.status == .pending {
			job.probes << probe
			continue
		}
		if failure := copy_option(value.failure) { host.log(&failure.message) }
		if value.failure == none {
			if props := copy_option(value.props) {
				job.models << model_from_entry(&probe.entry, &props)
			} else {
				job.models << model_from_entry(&probe.entry, none)
			}
		} else {
			job.models << model_from_entry(&probe.entry, none)
		}
		probe.operation.owner.drop()
	}
	if job.next_entry < job.entries.len || job.probes.len > 0 {
		return DiscoveryPoll{ pending: true }
	}
	return DiscoveryPoll{ models: job.models.clone(), loading_ids: job.loading_ids.clone(), router: true }
}

fn (job &FetchJob) finish_without_props() DiscoveryPoll {
	mut models := []Model{}
	for entry in job.entries { models << model_from_entry(&entry, none) }
	return DiscoveryPoll{ models: models, loading_ids: job.loading_ids.clone(), router: job.router }
}

pub fn (mut state State) start_fetch_models(host &Host) Task {
	if state.ai_disabled {
		state.fetch_jobs = []FetchJob{}
		state.model_events = []EventLoop{}
		return ready_task([]Failure{})
	}
	job := state.fetch_models(host)
	ticket := job.ticket.clone()
	state.fetch_jobs = [job]
	return ticket
}

pub fn (mut state State) restart_fetch_models_task(host &Host) {
	_ = state.start_fetch_models(host)
}

struct EventLoop implements Owned, Drop {
mut:
	closed       bool
	client       HttpClient
	request      NativeRequest
	operations   []Operation
	waiting      bool
	reconnect_at u64
}

pub fn (mut state State) start_model_event_stream() {
	state.model_events = [EventLoop{ client: state.http_client.clone(), request: operation_request(state, .events) }]
}

fn (mut state State) poll_events(mut stream EventLoop, host &Host) bool {
	if stream.operations.len == 0 {
		if stream.waiting && host.monotonic_ms() < stream.reconnect_at { return false }
		if state.ai_disabled { return true }
		stream.waiting = false
		if started := host.begin(&stream.client, stream.request.clone()) {
			stream.operations = [started]
		} else {
			message := 'llama.cpp model event stream unavailable: ${err.msg()}'
			host.log(&message)
			stream.waiting = true
			stream.reconnect_at = host.monotonic_ms() + model_event_reconnect_interval_ms
			return false
		}
	}
	for {
		result := stream.operations[0].poll()
		value := &result
		if value.status == .pending { return false }
		if value.status == .done {
			stream.operations = []Operation{}
			stream.waiting = true
			stream.reconnect_at = host.monotonic_ms() + model_event_reconnect_interval_ms
			return false
		}
		if failure := copy_option(value.failure) {
			host.log(&failure.message)
			continue
		}
		if code := value.event.load_failure {
			message := 'llama.cpp model ${value.event.model} failed to load (exit code ${code})'
			host.log(&message)
		}
		if progress := copy_option(value.event.load_progress) {
			set_progress(&state.loading_progress, &value.event.model, progress)
			host.notify()
			continue
		}
		if !value.event.changes_model_state { continue }
		remove_progress(&state.loading_progress, &value.event.model)
		state.restart_fetch_models_task(host)
	}
	return false
}

fn set_progress(progress &SharedCell[map[string]string], id &string, label string) {
	mut guard := write_recover(progress)
	defer { guard.drop() }
	mut values := unsafe { guard.get() }
	(*values)[id.clone()] = label
}

fn remove_progress(progress &SharedCell[map[string]string], id &string) {
	mut guard := write_recover(progress)
	defer { guard.drop() }
	mut values := unsafe { guard.get() }
	values.delete(*id)
}

fn prune_progress(progress &SharedCell[map[string]string], loading_ids &map[string]bool) {
	mut guard := write_recover(progress)
	defer { guard.drop() }
	mut values := unsafe { guard.get() }
	for key in values.keys() { if !loading_ids[key] { values.delete(key) } }
}

pub fn (mut state State) poll(host &Host) {
	key_count := state.key_jobs.len
	for _ in 0 .. key_count {
		mut frame := state.key_jobs.pop_left()
		if !state.poll_key_frame(mut frame, host) {
			state.key_jobs << frame
		} else {
			frame.drop()
		}
	}
	if state.fetch_jobs.len > 0 {
		mut job := state.fetch_jobs.pop()
		result := job.poll(host)
		value := &result
		if value.pending {
			state.fetch_jobs = [job]
		} else {
			state.last_fetch_models_error = if value.failures.len > 0 {
				?string(value.failures[0].message.clone())
			} else {
				none
			}
			job.ticket.complete(value.failures.clone())
			if value.failures.len == 0 {
				state.fetched_models = value.models.clone()
				effective := compute_effective_models(&state.fetched_models, &state.settings_value)
				sync_capability_cells(&state.capability_cells, &effective)
				prune_progress(&state.loading_progress, &value.loading_ids)
				if value.router {
					if state.model_events.len == 0 { state.start_model_event_stream() }
				} else {
					state.model_events = []EventLoop{}
				}
				host.notify()
			} else if job.ticket.state.core.strong_count() == 1 {
				host.log(&value.failures[0].message)
			}
			job.drop()
		}
	}
	if state.model_events.len > 0 {
		mut events := state.model_events.pop()
		if !state.poll_events(mut events, host) {
			state.model_events = [events]
		} else {
			events.drop()
		}
	}
}

@[markused]
fn (mut frame KeyFrame) drop() {
	if frame.closed { return }
	frame.closed = true
	frame.ticket.complete([Failure{ kind: .other, message: 'GPUI State entity was dropped or task cancelled' }])
	frame.ticket.state.drop()
	frame.operations = []Operation{}
	frame.failures = []Failure{}
	frame.fetches = []Task{}
}

@[markused]
fn (mut events EventLoop) drop() {
	if events.closed { return }
	events.closed = true
	events.client.owner.drop()
	events.operations = []Operation{}
	events.request = NativeRequest{}
}
