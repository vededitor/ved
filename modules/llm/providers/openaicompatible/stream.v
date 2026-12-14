// SPDX-License-Identifier: GPL-3.0-or-later
module openaicompatible

import modules.llm.providers.openaicompletion as completion
import sync.arc

struct RequestContext {
	http_client arc.Arc[Resource]
	provider arc.Arc[string]
	api_key ?string
	api_url string
	headers []Header
}
pub struct StreamTask {
	context RequestContext
	limiter arc.Arc[Resource]
mut:
	requests []WireRequest
	permits []arc.Arc[Resource]
	operations []arc.Arc[Resource]
	finished bool
}
pub struct LimitedStream { mut: owners []arc.Arc[Resource] }
pub struct StreamPoll { pub: ready bool pub mut: streams []LimitedStream }

pub fn (provider &OpenAiCompatibleLanguageModelProvider) stream_chat_completion(request_limiter &arc.Arc[Resource], request completion.ChatRequest, mut host Host) StreamTask {
	return provider.stream_task(request_limiter, WireRequest(request), mut host)
}
pub fn (provider &OpenAiCompatibleLanguageModelProvider) stream_response(request_limiter &arc.Arc[Resource], request completion.ResponseRequest, mut host Host) StreamTask {
	return provider.stream_task(request_limiter, WireRequest(request), mut host)
}
fn (provider &OpenAiCompatibleLanguageModelProvider) stream_task(request_limiter &arc.Arc[Resource], request WireRequest, mut host Host) StreamTask {
	snapshot := host.state_snapshot(&provider.state)
	return StreamTask{
		context: RequestContext{ http_client: provider.http_client.clone(), provider: provider.provider_name.clone(),
			api_key: if value := snapshot.get().api_key { value.clone() } else { none },
			api_url: snapshot.get().settings.api_url_value.clone(), headers: snapshot.get().settings.custom_headers.clone() }
		limiter: request_limiter.clone()
		requests: [request]
	}
}
fn release_resources(mut values []arc.Arc[Resource]) {
	for values.len > 0 { mut native := values.pop(); native.drop() }
}
fn (mut task StreamTask) fail_stream() {
	task.finished = true
	release_resources(mut task.operations)
	release_resources(mut task.permits)
}
pub fn (mut task StreamTask) poll(mut host Host) !StreamPoll {
	if task.finished { return error('completion future has already finished') }
	if task.permits.len == 0 {
		mut grant := host.acquire_stream_permit(task.limiter.get()) or { task.fail_stream(); return err }
		if grant.state == .pending { return StreamPoll{} }
		if grant.owners.len != 1 { task.fail_stream(); return error('limiter adapter did not return one permit') }
		task.permits << grant.owners.pop()
	}
	if task.operations.len == 0 {
		api_key := task.context.api_key or {
			task.fail_stream()
			return CompletionError{ kind: .no_api_key, provider: task.context.provider.get().clone() }
		}
		request := task.requests.pop()
		operation := start_wire_request(&task.context, &api_key, request, mut host) or { task.fail_stream(); return err }
		task.operations << operation
	}
	mut result := host.poll_operation(task.operations[0].get()) or {
		task.fail_stream()
		return err
	}
	if result.state == .pending { return StreamPoll{} }
	if result.streams.len != 1 {
		task.fail_stream()
		return error('HTTP adapter did not return one response stream')
	}
	task.finished = true
	release_resources(mut task.operations)
	return StreamPoll{ ready: true, streams: [LimitedStream{ owners: [result.streams.pop(), task.permits.pop()] }] }
}

pub struct CompletionTask {
	kind WireKind
mut:
	tasks []StreamTask
	compaction_owners []arc.Arc[string]
	executors []arc.Arc[Resource]
	failure ?CompletionError
	finished bool
}
pub struct CompletionStream { mut: owners []arc.Arc[Resource] }
pub struct CompletionPoll { pub: ready bool pub mut: streams []CompletionStream }
fn failed_task(err IError) CompletionTask {
	if err is CompletionError { return CompletionTask{ failure: CompletionError{ kind: err.kind, provider: err.provider.clone(), model: err.model.clone(), message: err.message.clone() } } }
	return CompletionTask{ failure: CompletionError{ kind: .other, message: err.msg() } }
}
fn release_tasks(mut tasks []StreamTask) { for tasks.len > 0 { drop_owned(tasks.pop()) } }
pub fn (mut task CompletionTask) poll(mut host Host) !CompletionPoll {
	if task.finished { return error('completion future has already finished') }
	if failure := task.failure { task.finished = true; return failure }
	mut result := task.tasks[0].poll(mut host) or {
		task.finished = true
		release_tasks(mut task.tasks)
		release_resources(mut task.executors)
		for task.compaction_owners.len > 0 { drop_owned(task.compaction_owners.pop()) }
		return err
	}
	if !result.ready { return CompletionPoll{} }
	mut raw := take_limited(mut result)
	permit := raw.owners.pop()
	stream := raw.owners.pop()
	mapped := match task.kind {
		.chat { host.map_chat_stream(stream) }
		.responses { host.map_response_stream(stream, task.compaction_owners.pop()) }
	}
	background := host.stream_in_background(mapped, task.executors.pop())
	release_tasks(mut task.tasks)
	task.finished = true
	return CompletionPoll{ ready: true, streams: [CompletionStream{ owners: [background, permit] }] }
}

pub fn (provider &OpenAiCompatibleLanguageModelProvider) stream_completion(model &LanguageModel, request completion.LanguageModelRequest, mut host Host) CompletionTask {
	config := provider.config(model, mut host) or { return failed_task(err) }
	mut request_limiter := host.limiter_for_model(provider.request_limiters.get(), &model.id)
	defer { request_limiter.drop() }
	// `speed` can leak in from a parent thread's model; this provider never
	// supports fast mode, and arbitrary compatible endpoints reject `service_tier`.
	adjusted := adjust_request(request, true, false)
	if config.capabilities.chat_completions {
		reasoning_effort := chat_completion_reasoning_effort(&adjusted, &config)
		wire := completion.into_open_ai(adjusted, &config.name, config.capabilities.parallel_tool_calls,
			config.capabilities.prompt_cache_key, config.max_output_tokens, chat_completion_max_tokens_parameter(&config),
			reasoning_effort, config.capabilities.interleaved_reasoning) or { return failed_task(err) }
		completions := provider.stream_chat_completion(&request_limiter, wire, mut host)
		return CompletionTask{ kind: .chat, tasks: [completions], executors: [host.background_executor()] }
	}
	response_request := disable_response_thinking_for_none_effort(adjusted, &config)
	wire := completion.into_open_ai_response(response_request, &config.name, config.capabilities.parallel_tool_calls,
		config.capabilities.prompt_cache_key, config.max_output_tokens, default_thinking_reasoning_effort(&config),
		supports_none_reasoning_effort(&config), provider.provider_id.get()) or { return failed_task(err) }
	completions := provider.stream_response(&request_limiter, wire, mut host)
	return CompletionTask{ kind: .responses, tasks: [completions], compaction_owners: [provider.provider_id.clone()], executors: [host.background_executor()] }
}

fn start_wire_request(context &RequestContext, api_key &string, request WireRequest, mut host Host) !arc.Arc[Resource] {
 match request {
 completion.ChatRequest { return host.start_chat(context.http_client.get(), context.provider.get(), &context.api_url, api_key, request, &context.headers)! }
 completion.ResponseRequest { return host.start_response(context.http_client.get(), context.provider.get(), &context.api_url, api_key, request, &context.headers)! }
 }
}
pub fn (stream &'a CompletionStream) native['a]() &'a Resource { return stream.owners[0].get() }

fn take_limited(mut result StreamPoll) LimitedStream { return result.streams.pop() }
pub fn (mut result CompletionPoll) take_stream() CompletionStream { return result.streams.pop() }
