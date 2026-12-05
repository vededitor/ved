// SPDX-License-Identifier: GPL-3.0-or-later
module anthropicprovider

import sync.arc

struct HttpCapture implements Drop {
mut:
	http         arc.Arc[Resource]
	url          string
	key          ?string
	headers      CustomHeaders
	beta_headers []string
}

@[markused]
fn (mut capture HttpCapture) drop() {
	capture.http.drop()
	if capture.key != none { unsafe { capture.key.free() } }
	unsafe {
		capture.url.free()
		capture.headers.values.free()
		capture.beta_headers.free()
	}
}

fn (provider &Provider) capture_http(config &Model, runtime &Runtime) HttpCapture {
	url := api_url(runtime)
	configured := settings(runtime)
	cell := acquire(&provider.state)
	key := cell.value.keys[0].key(&url)
	cell.release()
	return HttpCapture{ http: provider.http.clone(), url: url, key: key, headers: configured.custom_headers.clone(), beta_headers: runtime.beta_headers(config) }
}

fn no_api_key() Failure { return Failure{ kind: .no_api_key, provider: provider_name.to_owned() } }

// Owned BoxFuture replacement: the request and HTTP captures live across every
// pending poll, and dropping the task cancels its native request future.
pub struct StreamRequestTask implements Drop {
mut:
	captures []HttpCapture
	requests []AnthropicRequest
	futures  []Job[StreamOpened]
	done     bool
}

pub fn (provider &Provider) stream_anthropic_request(config &Model, request AnthropicRequest, runtime &Runtime) StreamRequestTask {
	return StreamRequestTask{ captures: [provider.capture_http(config, runtime)], requests: [request] }
}

fn (mut task StreamRequestTask) clear() {
	for task.captures.len > 0 { drop_owned(task.captures.pop()) }
	for task.requests.len > 0 { drop_owned(task.requests.pop()) }
	for task.futures.len > 0 { drop_owned(task.futures.pop()) }
}

pub fn (mut task StreamRequestTask) poll(mut runtime Runtime) Poll[StreamOpened] {
	if task.done { return pending[StreamOpened]() }
	if task.futures.len == 0 {
		key := clone_text(task.captures[0].key) or {
			task.done = true
			task.clear()
			return failed[StreamOpened](no_api_key())
		}
		request := task.requests.pop()
		task.futures << runtime.stream_completion(task.captures[0].http.clone(), task.captures[0].url.clone(), key, request, task.captures[0].beta_headers.clone(), task.captures[0].headers.clone())
		for task.captures.len > 0 { drop_owned(task.captures.pop()) }
	}
	mut result := task.futures[0].poll()
	defer { drop_owned(result) }
	if result.state == .pending { return pending[StreamOpened]() }
	task.done = true
	task.clear()
	if result.state == .failed { return failed[StreamOpened](result.failure.clone()) }
	return ready[StreamOpened](result.take())
}

@[markused]
pub fn (mut task StreamRequestTask) drop() {
	task.clear()
	unsafe {
		task.captures.free()
		task.requests.free()
		task.futures.free()
	}
}

pub struct CompletionTask implements Drop {
mut:
	failures  []Failure
	limiters  []arc.Arc[Resource]
	executors []arc.Arc[Resource]
	requests  []StreamRequestTask
	acquiring []Job[PermitGranted]
	permits   []Permit
	mode      LimitMode
	done      bool
}

fn failed_completion(failure Failure) CompletionTask {
	return CompletionTask{ failures: [failure] }
}

fn limited_stream(limiter arc.Arc[Resource], executor arc.Arc[Resource], request StreamRequestTask, mode LimitMode) CompletionTask {
	return CompletionTask{ limiters: [limiter], executors: [executor], requests: [request], mode: mode }
}

fn (mut task CompletionTask) clear() {
	for task.requests.len > 0 { drop_owned(task.requests.pop()) }
	for task.acquiring.len > 0 { drop_owned(task.acquiring.pop()) }
	for task.permits.len > 0 { drop_owned(task.permits.pop()) }
	for task.executors.len > 0 { drop_owned(task.executors.pop()) }
	for task.limiters.len > 0 { drop_owned(task.limiters.pop()) }
}

fn (mut task CompletionTask) finish_error(failure Failure) Poll[CompletionOpened] {
	task.done = true
	task.clear()
	return failed[CompletionOpened](failure)
}

pub fn (mut task CompletionTask) poll(mut runtime Runtime) Poll[CompletionOpened] {
	if task.done { return pending[CompletionOpened]() }
	if task.failures.len > 0 { return task.finish_error(task.failures[0].clone()) }
	if task.permits.len == 0 {
		if task.acquiring.len == 0 {
			task.acquiring << runtime.acquire(task.limiters.pop(), task.mode)
		}
		mut acquired := task.acquiring[0].poll()
		defer { drop_owned(acquired) }
		if acquired.state == .pending { return pending[CompletionOpened]() }
		if acquired.state == .failed { return task.finish_error(acquired.failure.clone()) }
		mut grant := acquired.take()
		defer { drop_owned(grant) }
		assert grant.permits.len == 1
		task.permits << grant.permits.pop()
		for task.acquiring.len > 0 { drop_owned(task.acquiring.pop()) }
	}
	mut response := task.requests[0].poll(mut runtime)
	defer { drop_owned(response) }
	if response.state == .pending { return pending[CompletionOpened]() }
	if response.state == .failed { return task.finish_error(response.failure.clone()) }
	mut opened := response.take()
	defer { drop_owned(opened) }
	assert opened.streams.len == 1
	events := runtime.map_events(opened.streams.pop(), provider_name.to_owned(), provider_id.to_owned())
	background := runtime.stream_in_background(events, task.executors.pop())
	// The limiter's stream wrapper keeps its permit until the consumer drops
	// the response stream; it is not released when this future becomes ready.
	stream := CompletionStream{ streams: [background], permits: [task.permits.pop()] }
	task.done = true
	task.clear()
	return ready[CompletionOpened](CompletionOpened{ streams: [stream] })
}

@[markused]
pub fn (mut task CompletionTask) drop() {
	task.clear()
	unsafe {
		task.failures.free()
		task.limiters.free()
		task.executors.free()
		task.requests.free()
		task.acquiring.free()
		task.permits.free()
	}
}

pub fn (provider &Provider) stream_completion(model &LanguageModel, request LanguageModelRequest, mut runtime Runtime) CompletionTask {
	config := provider.config(model, &runtime) or {
		drop_owned(request)
		return failed_completion(failure_from(err))
	}
	limiter := runtime.model_limiter(&provider.request_limiters, &model.id)
	has_tools := request.tools.len > 0
	request_id := runtime.request_id(&config, has_tools)
	thinking := if request_id == config.id {
		clone_thinking(config.thinking_types)
	} else {
		?ThinkingTypes(none)
	}
	mut converted := runtime.convert_request(request, conversion(&config, request_id, thinking, &runtime)) or {
		drop_owned(limiter)
		return failed_completion(failure_from(err))
	}
	if !config.supports_speed { converted.speed = none }
	stream := provider.stream_anthropic_request(&config, converted, &runtime)
	executor := runtime.background_executor()
	return limited_stream(limiter, executor, stream, .stream)
}

pub struct CountTask implements Drop {
mut:
	failures            []Failure
	conversion_failures []Failure
	limiters            []arc.Arc[Resource]
	captures            []HttpCapture
	requests            []AnthropicRequest
	acquiring           []Job[PermitGranted]
	permits             []Permit
	futures             []Job[CountedTokens]
	done                bool
}

fn (mut task CountTask) clear() {
	for task.futures.len > 0 { drop_owned(task.futures.pop()) }
	for task.requests.len > 0 { drop_owned(task.requests.pop()) }
	for task.captures.len > 0 { drop_owned(task.captures.pop()) }
	for task.acquiring.len > 0 { drop_owned(task.acquiring.pop()) }
	for task.permits.len > 0 { drop_owned(task.permits.pop()) }
	for task.limiters.len > 0 { drop_owned(task.limiters.pop()) }
}

fn (mut task CountTask) finish_error(failure Failure) Poll[TokenCount] {
	task.done = true
	task.clear()
	return failed[TokenCount](failure)
}

pub fn (mut task CountTask) poll(mut runtime Runtime) Poll[TokenCount] {
	if task.done { return pending[TokenCount]() }
	if task.failures.len > 0 { return task.finish_error(task.failures[0].clone()) }
	if task.permits.len == 0 {
		if task.acquiring.len == 0 { task.acquiring << runtime.acquire(task.limiters.pop(), .run) }
		mut acquired := task.acquiring[0].poll()
		defer { drop_owned(acquired) }
		if acquired.state == .pending { return pending[TokenCount]() }
		if acquired.state == .failed { return task.finish_error(acquired.failure.clone()) }
		mut grant := acquired.take()
		defer { drop_owned(grant) }
		assert grant.permits.len == 1
		task.permits << grant.permits.pop()
		for task.acquiring.len > 0 { drop_owned(task.acquiring.pop()) }
	}
	if task.futures.len == 0 {
		// Rust evaluates request? and into_count_tokens_request inside the
		// limiter, before testing the key. Count requests retain their speed.
		if task.conversion_failures.len > 0 {
			return task.finish_error(task.conversion_failures[0].clone())
		}
		converted := runtime.into_count_tokens_request(task.requests.pop())
		key := clone_text(task.captures[0].key) or {
			drop_owned(converted)
			return task.finish_error(no_api_key())
		}
		task.futures << runtime.count_input_tokens(task.captures[0].http.clone(), task.captures[0].url.clone(), key, converted, task.captures[0].beta_headers.clone(), task.captures[0].headers.clone())
		for task.captures.len > 0 { drop_owned(task.captures.pop()) }
	}
	mut result := task.futures[0].poll()
	defer { drop_owned(result) }
	if result.state == .pending { return pending[TokenCount]() }
	if result.state == .failed { return task.finish_error(result.failure.clone()) }
	count := result.take()
	task.done = true
	task.clear()
	return ready[TokenCount](TokenCount{ value: count.value })
}

@[markused]
pub fn (mut task CountTask) drop() {
	task.clear()
	unsafe {
		task.failures.free()
		task.conversion_failures.free()
		task.limiters.free()
		task.captures.free()
		task.requests.free()
		task.acquiring.free()
		task.permits.free()
		task.futures.free()
	}
}

pub fn (provider &Provider) count_input_tokens(model &LanguageModel, request LanguageModelRequest, mut runtime Runtime) CountTask {
	config := provider.config(model, &runtime) or {
		drop_owned(request)
		return CountTask{ failures: [failure_from(err)] }
	}
	limiter := runtime.model_limiter(&provider.request_limiters, &model.id)
	request_id := runtime.request_id(&config, request.tools.len > 0)
	thinking := if request_id == config.id {
		clone_thinking(config.thinking_types)
	} else {
		?ThinkingTypes(none)
	}
	mut requests := []AnthropicRequest{}
	mut failures := []Failure{}
	if converted := runtime.convert_request(request, conversion(&config, request_id, thinking, &runtime)) {
		requests << converted
	} else {
		failures << failure_from(err)
	}
	return CountTask{ limiters: [limiter], captures: [provider.capture_http(&config, &runtime)], requests: requests, conversion_failures: failures }
}

pub struct CompactionTask implements Drop {
mut:
	failures []Failure
	requests []CompletionTask
	futures  []Job[CompactionResult]
	permits  []Permit
	done     bool
}

fn (mut task CompactionTask) clear() {
	for task.requests.len > 0 { drop_owned(task.requests.pop()) }
	for task.futures.len > 0 { drop_owned(task.futures.pop()) }
	for task.permits.len > 0 { drop_owned(task.permits.pop()) }
}

fn (mut task CompactionTask) finish_error(failure Failure) Poll[CompactionResult] {
	task.done = true
	task.clear()
	return failed[CompactionResult](failure)
}

pub fn (mut task CompactionTask) poll(mut runtime Runtime) Poll[CompactionResult] {
	if task.done { return pending[CompactionResult]() }
	if task.failures.len > 0 { return task.finish_error(task.failures[0].clone()) }
	if task.futures.len == 0 {
		mut response := task.requests[0].poll(mut runtime)
		defer { drop_owned(response) }
		if response.state == .pending { return pending[CompactionResult]() }
		if response.state == .failed { return task.finish_error(response.failure.clone()) }
		mut opened := response.take()
		defer { drop_owned(opened) }
		assert opened.streams.len == 1
		mut completion := opened.streams.pop()
		assert completion.streams.len == 1 && completion.permits.len == 1
		task.permits << completion.permits.pop()
		task.futures << runtime.collect_compaction_result(completion.streams.pop(), provider_name.to_owned())
		completion.drop()
		for task.requests.len > 0 { drop_owned(task.requests.pop()) }
	}
	mut result := task.futures[0].poll()
	defer { drop_owned(result) }
	if result.state == .pending { return pending[CompactionResult]() }
	if result.state == .failed { return task.finish_error(result.failure.clone()) }
	task.done = true
	task.clear()
	return ready[CompactionResult](result.take())
}

@[markused]
pub fn (mut task CompactionTask) drop() {
	task.clear()
	unsafe {
		task.failures.free()
		task.requests.free()
		task.futures.free()
		task.permits.free()
	}
}

pub fn (provider &Provider) compact(model &LanguageModel, request LanguageModelRequest, mut runtime Runtime) CompactionTask {
	config := provider.config(model, &runtime) or {
		drop_owned(request)
		return CompactionTask{ failures: [failure_from(err)] }
	}
	limiter := runtime.model_limiter(&provider.request_limiters, &model.id)
	if !config.supports_compaction {
		drop_owned(request)
		drop_owned(limiter)
		return CompactionTask{ failures: [Failure{ message: 'this Anthropic model does not support explicit compaction'.to_owned() }] }
	}
	request_id := runtime.request_id(&config, false)
	converted := runtime.convert_request(request, conversion(&config, request_id, clone_thinking(config.thinking_types), &runtime)) or {
		drop_owned(limiter)
		return CompactionTask{ failures: [failure_from(err)] }
	}
	mut compact_request := runtime.into_compact_request(converted)
	if !config.supports_speed { compact_request.speed = none }
	stream := provider.stream_anthropic_request(&config, compact_request, &runtime)
	executor := runtime.background_executor()
	return CompactionTask{ requests: [limited_stream(limiter, executor, stream, .run)] }
}
