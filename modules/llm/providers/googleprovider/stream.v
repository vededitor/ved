// SPDX-License-Identifier: GPL-3.0-or-later
module googleprovider

import modules.llm.providers.googleaiclient as google
import modules.llm.providers.googlecompletion as completion
import sync.arc

pub struct HttpTask {
	api_url      string
	key_snapshot KeySnapshot
	headers      map[string]string
mut:
	http       []arc.Arc[Resource]
	requests   []completion.GenerateContentRequest
	operations []arc.Arc[Resource]
	finished   bool
}

pub fn (provider &GoogleLanguageModelProvider) stream_google_request(request completion.GenerateContentRequest, mut host Host) HttpTask {
	current := settings(mut host)
	url := api_url(&current)
	mut guard := provider.state.read()
	key := host.key_snapshot(guard.get().api_key_state[0].get(), &url)
	guard.drop()
	return HttpTask{
		http:         [provider.http_client.clone()]
		api_url:      url
		key_snapshot: key
		headers:      current.custom_headers.clone()
		requests:     [request]
	}
}

pub fn (mut task HttpTask) poll(mut host Host) !StreamPoll {
	if task.finished { return error('Google HTTP future has already finished') }
	if task.operations.len == 0 {
		key := task.key_snapshot.key or {
			task.finished = true
			return CompletionError{ kind: .no_api_key }
		}
		operation := host.start_google_stream(task.http.pop(), &task.api_url, &key,
			task.requests.pop(), &task.headers) or {
			task.finished = true
			return err
		}
		task.operations << operation
	}
	result := host.poll_google_stream(task.operations[0].get()) or {
		task.finished = true
		release_resources(mut task.operations)
		return err
	}
	if result.state == .pending { return StreamPoll{} }
	task.finished = true
	release_resources(mut task.operations)
	return result
}

pub struct CompletionTask {
mut:
	tasks    []HttpTask
	limiters []arc.Arc[Resource]
	permits  []arc.Arc[Resource]
	failure  ?CompletionError
	finished bool
}

pub struct CompletionStream implements Drop {
mut:
	owners   []arc.Arc[Resource]
	released bool
}

pub fn (stream &'a CompletionStream) native['a]() &'a Resource { return stream.owners[0].get() }

pub fn (mut stream CompletionStream) drop() {
	if stream.released { return }
	stream.released = true
	release_resources(mut stream.owners)
	unsafe { stream.owners.free() }
}

pub struct CompletionPoll {
pub:
	ready bool
pub mut:
	streams []CompletionStream
}

pub fn (mut result CompletionPoll) take_stream() CompletionStream { return result.streams.pop() }

fn failed_task(err IError) CompletionTask {
	if err is CompletionError {
		return CompletionTask{ failure: CompletionError{ kind: err.kind, model: err.model.clone(), message: err.message.clone() } }
	}
	return CompletionTask{ failure: CompletionError{ kind: .other, message: err.msg() } }
}

fn release_http_tasks(mut tasks []HttpTask) {
	for tasks.len > 0 { drop_owned(tasks.pop()) }
}

pub fn (mut task CompletionTask) poll(mut host Host) !CompletionPoll {
	if task.finished { return error('Google completion future has already finished') }
	if failure := task.failure {
		task.finished = true
		return failure
	}
	if task.permits.len == 0 {
		mut grant := host.acquire_stream_permit(task.limiters[0].get()) or {
			task.finished = true
			release_http_tasks(mut task.tasks)
			release_resources(mut task.limiters)
			return err
		}
		if grant.state == .pending { return CompletionPoll{} }
		if grant.owners.len != 1 { return error('limiter adapter did not return one permit') }
		task.permits << grant.owners.pop()
	}
	mut result := task.tasks[0].poll(mut host) or {
		task.finished = true
		release_resources(mut task.permits)
		release_resources(mut task.limiters)
		release_http_tasks(mut task.tasks)
		return err
	}
	if result.state == .pending { return CompletionPoll{} }
	if result.streams.len != 1 { return error('HTTP adapter did not return one stream') }
	mapped := host.map_google_stream(result.streams.pop())
	permit := task.permits.pop()
	task.finished = true
	release_resources(mut task.limiters)
	release_http_tasks(mut task.tasks)
	return CompletionPoll{ ready: true, streams: [CompletionStream{ owners: [mapped, permit] }] }
}

pub fn (provider &GoogleLanguageModelProvider) stream_completion(model &LanguageModel, request completion.LanguageModelRequest, mut host Host) CompletionTask {
	config := provider.config(model, mut host) or { return failed_task(err) }
	mut limiter := host.limiter_for_model(provider.request_limiters.get(), &model.id)
	defer { limiter.drop() }
	adjusted := adjust_request(request, &config)

	support := completion.ModelSupport{
		uses_sibling_function_response_media: google.uses_sibling_function_response_media(&config.id)
		lowest_thinking_level:                if level := google.lowest_thinking_level(&config.id) {
			completion_level(level)
		} else {
			none
		}
		supports_disabling_thinking:          config.supports_disabling_thinking()
	}
	mode := completion.GoogleModelMode{ thinking: config.mode.kind == .thinking, budget_tokens: config.mode.budget_tokens }
	wire := completion.into_google_with_support(adjusted, config.id.clone(), mode, &support) or { return failed_task(err) }
	return CompletionTask{ tasks: [provider.stream_google_request(wire, mut host)], limiters: [limiter.clone()] }
}

fn completion_level(level google.ThinkingLevel) completion.ThinkingLevel {
	return match level {
		.minimal { .minimal }
		.low { .low }
		.medium { .medium }
		.high { .high }
		.xhigh { .xhigh }
	}
}

// The immutable request contract belongs to an excluded first-400 module. An
// independent copy at that integration boundary keeps its nested owners sound.
fn adjust_request(request completion.LanguageModelRequest, config &google.Model) completion.LanguageModelRequest {
	mut maximum := request.max_output_tokens
	if google.supports_long_decode(&config.id) {
		// Long decode only continues past one response's output limit when the budget allows
		// it. Google accepts the whole context window as that budget.
		maximum = request.effective_max_output_tokens(config.max_input_tokens)
	} else if request.max_output_tokens != none {
		maximum = request.effective_max_output_tokens(config.max_output_tokens)
	}
	// A thread keeps its effort across model switches, and Gemini rejects levels a model
	// doesn't accept, including any level for models that budget thinking by tokens.
	return rebuild_request(&request, maximum, effort_is_supported(&request, config))
}

fn effort_is_supported(request &completion.LanguageModelRequest, config &google.Model) bool {
	if effort := request.thinking_effort {
		if level := google.thinking_level_from_effort(&effort) {
			return config.supported_thinking_levels.contains(level)
		}
	}
	return false
}

fn rebuild_request(request &completion.LanguageModelRequest, maximum ?u64, keep_effort bool) completion.LanguageModelRequest {
	return completion.LanguageModelRequest{
		messages:          request.messages.clone()
		tools:             request.tools.clone()
		tool_choice:       request.tool_choice
		stop:              request.stop.clone()
		max_output_tokens: maximum
		temperature:       request.temperature
		thinking_allowed:  request.thinking_allowed
		thinking_effort:   if keep_effort {
			if value := request.thinking_effort { value.clone() } else { none }
		} else {
			none
		}
		thread_id:         if value := request.thread_id { value.clone() } else { none }
	}
}
