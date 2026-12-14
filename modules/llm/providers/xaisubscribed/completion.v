// SPDX-License-Identifier: GPL-3.0-or-later
module xaisubscribed

import modules.llm.languagemodelcore as core
import modules.llm.providers.openaiclient as wire
import sync.arc

pub struct CompletionStream implements Drop {
mut:
	streams  []arc.Arc[Resource]
	permits  []arc.Arc[Resource]
	released bool
}

pub fn (mut stream CompletionStream) poll_next(mut host Host) EventPoll {
	if stream.released || stream.streams.len == 0 { return EventPoll{ state: .ended } }
	return host.poll_stream(&stream.streams[0])
}

// Imported stream adapters retain this entire owner while polling the native
// stream. In particular, RateLimitGuard keeps its permit after an EOF poll and
// releases it when the stream owner is dropped.
pub fn (stream &'a CompletionStream) native_stream['a]() &'a Resource {
	if stream.released || stream.streams.len == 0 { panic('completion stream has been released') }
	return stream.streams[0].get()
}

@[markused]
pub fn (mut stream CompletionStream) drop() {
	if stream.released { return }
	stream.released = true
	release_resources(mut stream.streams)
	release_resources(mut stream.permits)
	unsafe {
		stream.streams.free()
		stream.permits.free()
	}
}

struct CompletionResult implements Drop {
mut:
	busy    arc.Atomic[bool]
	state   PollState
	streams []CompletionStream
	errors  []core.LanguageModelCompletionError
}

@[markused]
fn (mut result CompletionResult) drop() {
	for result.streams.len > 0 {
		mut stream := result.streams.pop()
		stream.drop()
	}
	unsafe {
		result.streams.free()
		result.errors.free()
	}
	result.busy.drop()
}

pub struct CompletionPoll {
pub:
	state       PollState
	error_value core.LanguageModelCompletionError
pub mut:
	streams []CompletionStream
}

pub struct CompletionFuture implements Drop {
mut:
	result     arc.Arc[CompletionResult]
	native     []arc.Arc[Resource]
	executors  []arc.Arc[Resource]
	map_events bool
	done       bool
	released   bool
}

pub struct CompletionWork implements Drop {
mut:
	result      arc.Arc[CompletionResult]
	target      StateWeak
	clients     []arc.Arc[Resource]
	limiters    []arc.Arc[Resource]
	requests    []wire.Request
	credentials []Credentials
	fresh       []FreshCredentialsFuture
	operations  []arc.Arc[Resource]
	permits     []arc.Arc[Resource]
	phase       int
	done        bool
	released    bool
}

fn (mut work CompletionWork) finish_error(problem core.LanguageModelCompletionError) {
	mut cell := unsafe { work.result.get() }
	if !cell.busy.compare_and_swap(false, true) {
		panic('SuperGrok completion is already borrowed')
	}
	cell.errors << problem
	cell.state = .failed
	cell.busy.store(false)
	work.done = true
}

fn (mut work CompletionWork) finish_stream(stream arc.Arc[Resource]) {
	mut cell := unsafe { work.result.get() }
	if !cell.busy.compare_and_swap(false, true) {
		panic('SuperGrok completion is already borrowed')
	}
	mut permits := []arc.Arc[Resource]{}
	for work.permits.len > 0 { permits << work.permits.pop() }
	cell.streams << CompletionStream{ streams: [stream], permits: permits }
	cell.state = .ready
	cell.busy.store(false)
	work.done = true
}

pub fn stream_open_ai_completion(state &StateHandle, request_limiter &arc.Arc[Resource], request wire.Request, mut host Host) CompletionFuture {
	mut cell := acquire(state)
	client := cell.value.http_client()
	cell.release()
	output := arc.new(CompletionResult{ busy: arc.new_atomic(false) })
	native := host.spawn_completion(CompletionWork{ result: output.clone(), target: state.downgrade(), clients: [client], limiters: [request_limiter.clone()], requests: [request] })
	return CompletionFuture{ result: output, native: [native] }
}

/// Streams a completion of `request` from the SuperGrok model `model`, using
/// `state`'s credentials, which are refreshed as needed.
pub fn stream_completion(model SuperGrokModel, state &StateHandle, request_limiter &arc.Arc[Resource], request LanguageModelRequest, mut host Host) CompletionFuture {
	effort := reasoning_effort_for_request(&request, model)
	models := RuntimeModels{ host: &host }
	converted := host.convert_openai(request, RequestConversion{ model: model.id(), parallel_tools: model.supports_parallel_tool_calls(&models), max_output_tokens: model.max_output_tokens(&models), parameter: .max_completion_tokens, reasoning_effort: effort }) or {
		problem := if err is core.LanguageModelCompletionError {
			core.LanguageModelCompletionError{ kind: err.kind, provider: err.provider.clone(), status: err.status, raw_code: if code := err.raw_code {
				code.clone()
			} else {
				none
			}, message: err.message.clone(), retry_after: err.retry_after, category: err.category, model_name: err.model_name.clone(), host: err.host.clone(), cause: err.cause.clone() }
		} else {
			other_error(err.msg())
		}
		return CompletionFuture{ result: arc.new(CompletionResult{ busy: arc.new_atomic(false), state: .failed, errors: [problem] }) }
	}
	mut future := stream_open_ai_completion(state, request_limiter, converted, mut host)
	future.executors << host.background_executor()
	future.map_events = true
	return future
}

pub fn (mut work CompletionWork) poll(mut host Host) bool {
	if work.done { return true }
	if work.phase == 0 {
		work.fresh << get_fresh_credentials(&work.target, &work.clients[0])
		work.phase = 1
	}
	if work.phase == 1 {
		mut result := work.fresh[0].poll(mut host)
		if result.state == .pending { return false }
		if result.state == .failed {
			work.finish_error(result.error_value.clone())
			return true
		}
		work.credentials << result.values.pop()
		for work.fresh.len > 0 {
			mut value := work.fresh.pop()
			value.drop()
		}
		work.operations << host.acquire_limiter(&work.limiters[0])
		work.phase = 2
	}
	if work.phase == 2 {
		mut result := host.poll_permit(&work.operations[0])
		if result.state == .pending { return false }
		if result.state == .failed {
			work.finish_error(other_error(result.error_value.msg()))
			return true
		}
		release_resources(mut work.operations)
		mut granted := result.values.pop()
		for granted.permits.len > 0 { work.permits << granted.permits.pop() }
		request := work.requests.pop()
		work.operations << host.start_openai_stream(&work.clients[0], &provider_name, &xai_api_url, &work.credentials[0].access_token, request, map[string]string{})
		work.phase = 3
	}
	mut result := host.poll_openai_stream(&work.operations[0])
	if result.state == .pending { return false }
	release_resources(mut work.operations)
	if result.state == .failed {
		work.finish_error(map_completion_error(result.error_value.clone()))
		return true
	}
	work.finish_stream(result.streams.pop())
	return true
}

pub fn (mut future CompletionFuture) poll(mut host Host) CompletionPoll {
	if future.done { return CompletionPoll{} }
	mut cell := unsafe { future.result.get() }
	if !cell.busy.compare_and_swap(false, true) {
		panic('SuperGrok completion is already borrowed')
	}
	status := cell.state
	if status == .pending {
		cell.busy.store(false)
		return CompletionPoll{}
	}
	future.done = true
	if status == .failed {
		problem := cell.errors[0].clone()
		cell.busy.store(false)
		return CompletionPoll{ state: .failed, error_value: problem }
	}
	mut stream := cell.streams.pop()
	cell.busy.store(false)
	if future.map_events {
		// The mapper owns the rate-limited stream, and the background producer
		// owns that mapper. The returned receiver does not retain the permit.
		mapped := host.map_chat_events(stream)
		receiver := host.stream_in_background(mapped, future.executors.pop())
		return CompletionPoll{ state: .ready, streams: [CompletionStream{ streams: [receiver] }] }
	}
	return CompletionPoll{ state: .ready, streams: [stream] }
}

@[markused]
pub fn (mut future CompletionFuture) drop() {
	if future.released { return }
	future.released = true
	release_resources(mut future.native)
	release_resources(mut future.executors)
	unsafe {
		future.native.free()
		future.executors.free()
	}
	future.result.drop()
}

@[markused]
pub fn (mut work CompletionWork) drop() {
	if work.released { return }
	work.released = true
	if !work.done { work.finish_error(other_error('task was cancelled')) }
	work.result.drop()
	work.target.drop()
	release_resources(mut work.clients)
	release_resources(mut work.limiters)
	release_resources(mut work.operations)
	release_resources(mut work.permits)
	for work.fresh.len > 0 {
		mut value := work.fresh.pop()
		value.drop()
	}
	clear_credentials(mut work.credentials)
	unsafe {
		work.clients.free()
		work.limiters.free()
		work.operations.free()
		work.permits.free()
		work.fresh.free()
		work.credentials.free()
		work.requests.free()
	}
}
