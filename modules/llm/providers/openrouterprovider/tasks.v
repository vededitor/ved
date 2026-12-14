// SPDX-License-Identifier: GPL-3.0-or-later
module openrouterprovider

import sync.arc
import modules.llm.languagemodelcore as core

pub struct KeyTask implements Owned {
	state            WeakCell[State]
	key_owner        ApiKeyState
	restart_on_error bool
mut:
	pending []KeyFuture
	outcome TaskOutcome
}

pub fn (mut task KeyTask) poll() TaskOutcome {
	if task.outcome.status != .pending { return task.outcome.clone() }
	result := task.pending[0].poll()
	if result.status == .pending { return result }
	task.pending.clear()
	task.outcome = result.clone()
	if result.status == .success || task.restart_on_error {
		if mut owner := task.state.upgrade() {
			defer { owner.drop() }
			state_restart_fetch_models(&owner)
		}
	}
	return task.outcome.clone()
}

pub struct FetchJob implements Owned {
	services arc.Arc[ServiceBox]
	state    WeakCell[State]
	api_url  string
	api_key  ?string
	headers  map[string]string
mut:
	pending      []ModelsFuture
	outcome      TaskOutcome
	record_error bool
}

pub fn (mut job FetchJob) poll() TaskOutcome {
	if job.outcome.status != .pending { return job.outcome.clone() }
	if job.pending.len == 0 {
		if key := job.api_key {
			job.pending << job.services.get().api.begin_list_models(&job.api_url, &key, &job.headers)
		} else {
			failure := core.LanguageModelCompletionError{ kind: .no_api_key, provider: provider_name }
			job.finish(TaskOutcome{ status: .failure, problem: failure.msg(), completion_error: failure })
			return job.outcome.clone()
		}
	}
	result := job.pending[0].poll()
	if result.outcome.status == .pending { return result.outcome.clone() }
	mut outcome := result.outcome.clone()
	if outcome.status == .success {
		if mut owner := job.state.upgrade() {
			defer { owner.drop() }
			mut guard := write_recover(&owner)
			mut state := unsafe { guard.get() }
			state.available_models = result.models
			guard.drop()
			job.services.get().api.notify()
		} else {
			failure := core.LanguageModelCompletionError{ kind: .other, message: 'entity has been released' }
			outcome = TaskOutcome{ status: .failure, problem: failure.msg(), completion_error: failure }
		}
	}
	job.pending.clear()
	job.finish(outcome)
	return job.outcome.clone()
}

fn (mut job FetchJob) finish(outcome TaskOutcome) {
	if job.record_error {
		if mut owner := job.state.upgrade() {
			defer { owner.drop() }
			mut guard := write_recover(&owner)
			mut state := unsafe { guard.get() }
			state.last_fetch_models_error = if outcome.status == .failure {
				?string(outcome.problem.clone())
			} else {
				none
			}
			guard.drop()
		}
		if outcome.status == .failure { job.services.get().api.log_error(&outcome.problem) }
	}
	job.outcome = outcome
}
