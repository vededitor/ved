// SPDX-License-Identifier: GPL-3.0-or-later
module openrouterprovider

import modules.llm.languagemodelcore as core

pub interface KeyFuture {
mut:
	poll() TaskOutcome
	drop()
}

pub interface KeyBackend {
	snapshot() KeySnapshot
	key(url &string) ?string
	store(url &string, key ?string) KeyFuture
	load_if_needed(url &string) KeyFuture
mut:
	drop()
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

pub interface ResponseStream {
mut:
	next() !core.CompletionEventOption
	drop()
}

pub interface EventStream {
mut:
	next() !core.CompletionEventOption
	drop()
}

// GPUI/executor, credentials, HTTP, chat mapper and rate limiter integration.
// Each imported scheduler must own and drive its job and destroy it exactly
// once on completion or cancellation. No local algorithm is delegated here.
pub interface Services {
	initial_key_state(url &string, env_name &string, state WeakCell[State]) ApiKeyState
	observe_settings(state WeakCell[State]) Subscription
	detach_key(task KeyTask)
	schedule_fetch(job FetchJob) ScheduledTask
	begin_list_models(url &string, key &string, headers &map[string]string) ModelsFuture
	notify()
	log_error(problem &string)
	new_limiter_registry() u64
	drop_limiter_registry(id u64)
	limiter_for_model(registry u64, id &string) u64
	drop_limiter(id u64)
	acquire_limiter(id u64) !u64
	release_limiter(id u64)
	open_stream(url &string, key &string, request Request, headers &map[string]string) !ResponseStream
	map_chat_completion_stream(stream ResponseStream) EventStream
	stream_in_background(stream EventStream) EventStream
}
