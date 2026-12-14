// SPDX-License-Identifier: GPL-3.0-or-later
module lmstudioprovider

import modules.llm.providers.googlecompletion as core
import modules.llm.providers.openaiclient as wire

pub interface KeyFuture {
mut:
	poll() TaskOutcome
	drop()
}

pub interface KeyBackend {
	snapshot() KeySnapshot
	key(url &string) ?string
	store(url &string, key ?string) KeyFuture
	load_if_needed(url &string, disabled bool) KeyFuture
	handle_url_change(url &string)
mut:
	drop()
}

pub struct ModelsPoll implements Owned {
pub:
	outcome TaskOutcome
	models  []ModelEntry
}

pub interface ModelsFuture {
mut:
	poll() ModelsPoll
	drop()
}

pub interface ScheduledTask {
mut:
	drop()
}

pub interface Subscription {
mut:
	drop()
}

pub struct ResponsePoll implements Owned {
pub:
	eof         bool
	event       wire.ResponseStreamEvent
	error_value ?TaskError
}

pub interface ResponseStream {
mut:
	next() ResponsePoll
	drop()
}

pub interface EventStream {
mut:
	next() ?core.CompletionEvent
	drop()
}

pub struct SettingsPatch implements IClone {
pub:
	api_url        string
	create_missing bool
}

// Imported operations are required. The scheduler owns each supplied job,
// drives poll on its executor, and drops it on completion/cancellation.
pub interface Services {
	initial_key_state(url &string, env_name &string, state WeakCell[State]) ApiKeyState
	observe_settings(state WeakCell[State]) Subscription
	observe_state(state WeakCell[State], view WeakCell[ConfigurationView])
	schedule_fetch(job FetchJob) ScheduledTask
	detach_fetch(job DetachedFetchTask)
	detach_key(job KeyTask)
	detach_key_change(job KeyChangeTask)
	begin_get_models(url &string, key ?string, headers &map[string]string) ModelsFuture
	notify()
	log_error(problem &TaskError)
	update_settings_file(patch SettingsPatch)
	open_url(url &string)
	new_limiter_registry() u64
	drop_limiter_registry(id u64)
	limiter_for_model(registry u64, id &string) u64
	drop_limiter(id u64)
	acquire_limiter(id u64) !u64
	release_limiter(permit u64)
	open_stream(url &string, key ?string, request ChatCompletionRequest, headers &map[string]string) !ResponseStream
	map_chat_completion_stream(stream ResponseStream) EventStream
}
