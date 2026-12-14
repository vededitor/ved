// SPDX-License-Identifier: GPL-3.0-or-later
module opencodeprovider

import modules.llm.languagemodelcore as core
import modules.llm.providers.openaiclient as wire
import sync.arc

pub struct InjectHeaderClient implements Owned {
pub:
	inner arc.Arc[Resource]
	name string
	value []u8
}

pub fn (client &InjectHeaderClient) user_agent(mut host Host) Text { return host.user_agent(&client.inner) }
pub fn (client &InjectHeaderClient) proxy(mut host Host) Text { return host.proxy(&client.inner) }
pub fn (client &'a InjectHeaderClient) borrowed_inner['a]() &'a Resource { return client.inner.get() }

pub fn (client &InjectHeaderClient) send(request HttpRequest, mut host Host) arc.Arc[Resource] {
	mut owned := request
	mut headers := []wire.Header{}
	for header in owned.headers {
		if header.name.to_lower() != client.name { headers << header.clone() }
	}
	headers << wire.Header{ name: client.name.clone(), value: client.value.clone() }
	owned.headers = headers
	return host.send_http(&client.inner, owned)
}

// Standalone requests do not have a conversation ID, but OpenCode requires a
// non-empty session header.
pub fn opencode_session_header_value(thread_id &Text, mut host Host) []u8 {
	if thread_id.present && thread_id.value.len > 0 {
		bytes := thread_id.value.bytes()
		if bytes.all((it >= 32 && it != 127) || it == 9) { return bytes }
	}
	return host.random_u64().str().bytes()
}

pub struct CompletionStream implements Drop {
mut:
	streams []arc.Arc[Resource]
	permits []arc.Arc[Resource]
	released bool
}

pub fn (stream &'a CompletionStream) native_stream['a]() ?&'a Resource {
	if stream.released || stream.streams.len != 1 { return none }
	return stream.streams[0].get()
}

pub fn (mut stream CompletionStream) poll_next(mut host Host) EventPoll {
	if stream.released || stream.streams.len == 0 { return EventPoll{ state: .ended } }
	// RateLimitGuard retains its permit through EOF until the wrapper is dropped.
	return host.poll_stream(owner_at(&stream.streams))
}

@[markused]
pub fn (mut stream CompletionStream) drop() {
	if stream.released { return }
	stream.released = true
	release_resources(mut stream.streams)
	release_resources(mut stream.permits)
	unsafe { stream.streams.free(); stream.permits.free() }
}

pub struct CompletionPoll {
pub:
	state PollState
	error_value core.LanguageModelCompletionError
pub mut:
	streams []CompletionStream
}

pub struct CompletionFuture implements Drop {
mut:
	clients []arc.Arc[InjectHeaderClient]
	limiters []arc.Arc[Resource]
	executors []arc.Arc[Resource]
	operations []arc.Arc[Resource]
	permits []arc.Arc[Resource]
	keys []core.SharedString
	configs []ModelConfig
	requests []LanguageModelRequest
	errors []core.LanguageModelCompletionError
	extra_headers []wire.Header
	api_url string
	background bool
	phase int
	released bool
}

fn clone_completion_error(err IError) core.LanguageModelCompletionError {
	if err is core.LanguageModelCompletionError {
		return core.LanguageModelCompletionError{ kind: err.kind, provider: err.provider.clone(), status: err.status, raw_code: if code := err.raw_code { code.clone() } else { none }, message: err.message.clone(), retry_after: err.retry_after, category: err.category, model_name: err.model_name.clone(), host: err.host.clone(), cause: err.cause.clone() }
	}
	return core.LanguageModelCompletionError{ kind: .other, message: err.msg() }
}

pub fn (provider &Provider) stream_completion(model &LanguageModel, request LanguageModelRequest, mut host Host) CompletionFuture {
	config := provider.config(model, mut host) or { return CompletionFuture{ errors: [clone_completion_error(err)] } }
	limiter := host.limiter_for_model(&provider.request_limiters, &model.id)
	client := arc.new(InjectHeaderClient{ inner: provider.http_client.clone(), name: session_header_name, value: opencode_session_header_value(&request.thread_id, mut host) })
	headers := provider.custom_headers(mut host)
	url := provider.base_api_url(&config.model, config.subscription, mut host)
	mut key := provider.current_api_key(mut host)
	background := config.model.model.protocol != .google
	return CompletionFuture{ clients: [client], limiters: [limiter], executors: [host.background_executor()], keys: key.keys, configs: [config], requests: [request], extra_headers: headers, api_url: url, background: background }
}

pub fn (mut future CompletionFuture) poll(mut host Host) CompletionPoll {
	if future.released { return CompletionPoll{ state: .failed, error_value: core.LanguageModelCompletionError{ kind: .other, message: 'completion future has been consumed' } } }
	if future.errors.len > 0 {
		problem := future.errors[0].clone()
		future.drop()
		return CompletionPoll{ state: .failed, error_value: problem }
	}
	if future.keys.len == 0 {
		future.drop()
		return CompletionPoll{ state: .failed, error_value: core.LanguageModelCompletionError{ kind: .no_api_key, provider: provider_name } }
	}
	if future.phase == 0 {
		future.operations << host.acquire_limiter(owner_at(&future.limiters))
		future.phase = 1
	}
	if future.phase == 1 {
		mut result := host.poll_permit(owner_at(&future.operations))
		if result.state == .pending { return CompletionPoll{} }
		if result.state == .failed { panic('native rate limiter permit returned an error') }
		future.permits << result.values[0].owners.pop()
		release_resources(mut future.operations)
		config := CompletionConfig{ model: future.configs[0].model.clone(), api_url: future.api_url.clone(), api_key: future.keys[0].clone(), custom_headers: future.extra_headers.clone() }
		future.operations << host.start_completion(future.clients[0].clone(), config, future.requests.pop())
		future.phase = 2
	}
	if future.phase == 2 {
		mut result := host.poll_completion(owner_at(&future.operations))
		if result.state == .pending { return CompletionPoll{} }
		if result.state == .failed {
			problem := result.error_value.clone()
			future.drop()
			return CompletionPoll{ state: .failed, error_value: problem }
		}
		mut permits := []arc.Arc[Resource]{}
		for future.permits.len > 0 { permits << future.permits.pop() }
		limited := CompletionStream{ streams: [result.streams.pop()], permits: permits }
		if future.background {
			// The producer owns RateLimitGuard; draining the receiver must not
			// extend a completed producer's permit lifetime.
			receiver := host.stream_in_background(limited, future.executors.pop())
			future.drop()
			return CompletionPoll{ state: .ready, streams: [CompletionStream{ streams: [receiver] }] }
		}
		future.drop()
		return CompletionPoll{ state: .ready, streams: [limited] }
	}
	return CompletionPoll{}
}

@[markused]
pub fn (mut future CompletionFuture) drop() {
	if future.released { return }
	future.released = true
	for future.clients.len > 0 { mut client := future.clients.pop(); client.drop() }
	release_resources(mut future.limiters)
	release_resources(mut future.executors)
	release_resources(mut future.operations)
	release_resources(mut future.permits)
	for future.keys.len > 0 { drop_owned(future.keys.pop()) }
	for future.configs.len > 0 { drop_owned(future.configs.pop()) }
	for future.requests.len > 0 { drop_owned(future.requests.pop()) }
	for future.errors.len > 0 { drop_owned(future.errors.pop()) }
	for future.extra_headers.len > 0 { drop_owned(future.extra_headers.pop()) }
	unsafe { future.clients.free(); future.limiters.free(); future.executors.free(); future.operations.free(); future.permits.free(); future.keys.free(); future.configs.free(); future.requests.free(); future.errors.free(); future.extra_headers.free(); future.api_url.free() }
}
