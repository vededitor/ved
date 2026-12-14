// SPDX-License-Identifier: GPL-3.0-or-later
module lmstudioprovider

import sync.arc

struct ResultState implements Owned {
mut:
	sender_alive   bool = true
	receiver_alive bool = true
	outcome        TaskOutcome
}

struct ResultSender implements Owned, Drop {
	state SharedCell[ResultState]
}

pub struct FetchReceipt implements Owned, Drop {
	state SharedCell[ResultState]
}

struct ResultPair implements Owned {
mut:
	sender   []ResultSender
	receiver []FetchReceipt
}

fn result_pair() ResultPair {
	cell := shared_cell(ResultState{})
	return ResultPair{ sender: [ResultSender{ state: cell.clone() }], receiver: [FetchReceipt{ state: cell }] }
}

fn ready_fetch() FetchReceipt {
	return FetchReceipt{ state: shared_cell(ResultState{ sender_alive: false, outcome: TaskOutcome{ status: .success } }) }
}

fn (sender &ResultSender) send(outcome TaskOutcome) bool {
	mut guard := write_recover(&sender.state)
	defer { guard.drop() }
	mut state := unsafe { guard.get() }
	state.outcome = outcome
	state.sender_alive = false
	return state.receiver_alive
}

fn (mut sender ResultSender) drop() {
	mut guard := write_recover(&sender.state)
	mut state := unsafe { guard.get() }
	state.sender_alive = false
	guard.drop()
	sender.state.drop()
}

pub fn (receipt &FetchReceipt) poll() TaskOutcome {
	mut guard := read_recover(&receipt.state)
	defer { guard.drop() }
	state := guard.get()
	if !state.sender_alive && state.outcome.status == .pending {
		return TaskOutcome{ status: .success }
	}
	return state.outcome.clone()
}

pub fn (mut receipt FetchReceipt) drop() {
	mut guard := write_recover(&receipt.state)
	mut state := unsafe { guard.get() }
	state.receiver_alive = false
	guard.drop()
	receipt.state.drop()
}

pub struct FetchJob implements Owned {
	services arc.Arc[ServiceBox]
	state    WeakCell[State]
	api_url  string
	api_key  ?string
	headers  map[string]string
	sender   ResultSender
mut:
	pending  []ModelsFuture
	finished bool
}

pub fn (mut job FetchJob) poll() bool {
	if job.finished { return true }
	if job.pending.len == 0 {
		job.pending << job.services.get().api.begin_get_models(&job.api_url, clone_optional(job.api_key), &job.headers)
	}
	result := job.pending[0].poll()
	if result.outcome.status == .pending { return false }
	mut outcome := result.outcome.clone()
	if outcome.status == .success {
		mut models := []Model{}
		for model in result.models {
			if model.model_type == .embeddings { continue }
			limit := model.loaded_context_length or { model.max_context_length or { u64(2048) } }
			models << Model{ name: model.id.clone(), max_tokens: limit, supports_tool_calls: 'tool_use' in model.capabilities, supports_images: 'vision' in model.capabilities || model.model_type == .vlm }
		}
		models.sort(a.name < b.name)
		if models_owner := job.state.upgrade() {
			mut models_guard := write_recover(&models_owner)
			mut models_state := unsafe { models_guard.get() }
			models_state.available_models = models
			models_guard.drop()
			job.services.get().api.notify()
			drop_owned(models_owner)
		} else {
			outcome = TaskOutcome{ status: .failure, error_value: TaskError{ message: 'entity has been released' } }
		}
	}
	if error_owner := job.state.upgrade() {
		mut guard := write_recover(&error_owner)
		mut state := unsafe { guard.get() }
		state.last_fetch_models_error = if outcome.status == .failure {
			?string(outcome.error_value.chain_message())
		} else {
			none
		}
		guard.drop()
		drop_owned(error_owner)
	}
	if !job.sender.send(outcome.clone()) && outcome.status == .failure {
		job.services.get().api.log_error(&outcome.error_value)
	}
	job.pending.clear()
	job.finished = true
	return true
}

pub struct DetachedFetchTask implements Owned {
	services arc.Arc[ServiceBox]
	receipt  FetchReceipt
}

pub fn (task &DetachedFetchTask) poll() bool {
	outcome := task.receipt.poll()
	if outcome.status == .pending { return false }
	if outcome.status == .failure { task.services.get().api.log_error(&outcome.error_value) }
	return true
}

pub struct KeyTask implements Owned {
mut:
	pending []KeyFuture
	outcome TaskOutcome
}

pub fn (mut task KeyTask) poll() TaskOutcome {
	if task.outcome.status != .pending { return task.outcome.clone() }
	result := task.pending[0].poll()
	if result.status == .pending { return result }
	task.outcome = result.clone()
	task.pending.clear()
	return task.outcome.clone()
}

pub struct AuthenticateTask implements Owned {
	state WeakCell[State]
mut:
	load   []KeyTask
	fetch  []FetchReceipt
	result AuthenticationOutcome
}

pub fn (mut task AuthenticateTask) poll() AuthenticationOutcome {
	if task.result.status != .pending { return task.result.clone() }
	if task.load.len > 0 {
		loaded := task.load[0].poll()
		if loaded.status == .pending { return AuthenticationOutcome{} }
		task.load.clear()
		if loaded.status == .failure {
			task.result = AuthenticationOutcome{ status: .failure, error_value: loaded.error_value.clone() }
			return task.result.clone()
		}
		loaded_owner := task.state.upgrade() or {
			task.result = AuthenticationOutcome{ status: .failure, error_value: TaskError{ message: 'entity has been released' } }
			return task.result.clone()
		}
		task.fetch << state_start_fetch_models(&loaded_owner)
		drop_owned(loaded_owner)
	}
	result := task.fetch[0].poll()
	if result.status == .pending { return AuthenticationOutcome{} }
	task.result = if result.status == .success {
		AuthenticationOutcome{ status: .success }
	} else {
		AuthenticationOutcome{
			status:      if result.error_value.connection_refused {
				AuthenticationStatus.connection_refused
			} else {
				AuthenticationStatus.failure
			}
			error_value: result.error_value.clone()
		}
	}
	task.fetch.clear()
	return task.result.clone()
}

pub struct KeyChangeTask implements Owned {
	state SharedCell[State]
	key   ?string
mut:
	pending []KeyTask
}

pub fn (mut task KeyChangeTask) poll() bool {
	if task.pending.len == 0 {
		task.pending << state_set_api_key(&task.state, clone_optional(task.key))
	}
	result := task.pending[0].poll()
	if result.status == .pending { return false }
	if result.status == .failure {
		mut guard := read_recover(&task.state)
		service := guard.get().services.clone()
		guard.drop()
		service.get().api.log_error(&result.error_value)
	}
	task.pending.clear()
	return true
}
