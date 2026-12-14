// SPDX-License-Identifier: GPL-3.0-or-later
module openaisubscribed

import sync.arc

pub struct RateLimiter implements IClone {
pub:
	resource arc.Arc[ServiceResource]
}

pub fn rate_limiter(resource ServiceResource) RateLimiter {
	return RateLimiter{ resource: arc.new(resource) }
}

pub struct CompactedContext implements IClone {
pub:
	payload_json string
}

pub struct TokenUsage implements IClone {
pub:
	input_tokens                u64
	output_tokens               u64
	cache_creation_input_tokens u64
	cache_read_input_tokens     u64
}

pub enum CompletionEventKind {
	other
	compaction_finished
	usage_update
}

pub struct CompletionEvent implements IClone {
pub:
	kind         CompletionEventKind
	context      CompactedContext
	usage        TokenUsage
	payload_json string
}

pub struct StreamPoll implements IClone {
pub:
	pending bool
	done    bool
	failure ?string
	event   CompletionEvent
}

pub struct OpeningPoll implements IClone {
pub:
	pending bool
	failure ?string
}

pub struct StreamResource implements Drop {
pub:
	handle  uint
	fixture string
	ready   fn (&StreamResource, int) OpeningPoll = unavailable_ready
	poll    fn (&StreamResource, int) StreamPoll  = unavailable_stream_poll
	release fn (&StreamResource)                  = no_stream_release
}

fn no_stream_release(_ &StreamResource) {}

pub fn (mut resource StreamResource) drop() {
	resource.release(&resource)
	unsafe { resource.fixture.free() }
}

fn unavailable_ready(_ &StreamResource, _ int) OpeningPoll {
	return OpeningPoll{ failure: 'openaisubscribed: Responses stream opening is unavailable' }
}

fn unavailable_stream_poll(_ &StreamResource, _ int) StreamPoll {
	return StreamPoll{ failure: 'openaisubscribed: Responses event mapper is unavailable' }
}

pub struct StreamOpening implements Owned {
pub:
	resource arc.Arc[StreamResource]
pub mut:
	index int
}

pub fn stream_opening(resource StreamResource) StreamOpening {
	return StreamOpening{ resource: arc.new(resource) }
}

pub struct CompletionStream implements Owned {
pub:
	resource arc.Arc[StreamResource]
pub mut:
	index int
}

pub fn (mut stream CompletionStream) poll() StreamPoll {
	value := stream.resource.get().poll(stream.resource.get(), stream.index)
	stream.index++
	return value
}

pub struct CompactionResult implements IClone {
pub:
	context CompactedContext
	usage   TokenUsage
}

pub struct CompletionJob implements Owned {
mut:
	compact     bool
	client      Client
	limiter     RateLimiter
	requests    []ResponseRequest
	waiting     []SharedTask
	opening     []StreamOpening
	streams     []CompletionStream
	credentials []CodexCredentials
	contexts    []CompactedContext
	usage       TokenUsage
	finished    bool
}

pub struct CompletionJobPoll implements Owned {
pub:
	pending    bool
	failed     bool
	no_api_key bool
	error      string
	streams    []CompletionStream
	compaction []CompactionResult
}

pub fn compact(model &ChatGptModel, state &State, limiter &RateLimiter, request LanguageModelRequest, host &Host) !CompletionJob {
	mut converted := codex_responses_request(model, request, host)!
	converted.context_management = none
	converted.input << ResponseInputItem{ compaction_trigger: true }
	return CompletionJob{ compact: true, client: state.http_client.clone(), limiter: limiter.clone(), requests: [converted] }
}

pub fn stream_completion(model &ChatGptModel, state &State, limiter &RateLimiter, request LanguageModelRequest, host &Host) !CompletionJob {
	converted := codex_responses_request(model, request, host)!
	return CompletionJob{ client: state.http_client.clone(), limiter: limiter.clone(), requests: [converted] }
}

pub fn (mut job CompletionJob) poll(mut state State, host &Host) CompletionJobPoll {
	if job.finished {
		return CompletionJobPoll{ failed: true, error: 'Completion future was already consumed' }
	}
	if job.credentials.len == 0 {
		if job.waiting.len == 0 {
			fresh := get_fresh_credentials(mut state, host)
			if fresh.failed {
				job.finished = true
				return CompletionJobPoll{ failed: true, no_api_key: fresh.no_api_key, error: fresh.error.clone() }
			}
			job.waiting = fresh.tasks.clone()
			job.credentials = fresh.credentials.clone()
		}
		if job.waiting.len > 0 {
			if value := state.task_result(&job.waiting[0]) {
				if value.failed {
					job.finished = true
					return CompletionJobPoll{ failed: true, error: value.error.clone() }
				}
				job.credentials = value.credentials.clone()
				job.waiting = []SharedTask{}
			} else {
				return CompletionJobPoll{ pending: true }
			}
		}
	}
	if job.opening.len == 0 && job.streams.len == 0 {
		request := job.requests.pop()
		headers := response_headers(&request, &job.credentials[0])
		name := provider_name
		url := codex_base_url
		opening := host.open_stream(&job.client, &job.limiter, &name, &url, &job.credentials[0].access_token, request, &headers) or {
			job.finished = true
			return CompletionJobPoll{ failed: true, error: err.msg() }
		}
		job.opening = [opening]
	}
	if job.opening.len > 0 {
		mut opening := job.opening.pop()
		ready := opening.resource.get().ready(opening.resource.get(), opening.index)
		opening.index++
		if ready.pending {
			job.opening = [opening]
			return CompletionJobPoll{ pending: true }
		}
		if failure := copy_option(ready.failure) {
			job.finished = true
			return CompletionJobPoll{ failed: true, error: failure.clone() }
		}
		job.streams = [CompletionStream{ resource: opening.resource.clone() }]
	}
	if !job.compact {
		job.finished = true
		return CompletionJobPoll{ streams: [job.streams.pop()] }
	}
	for {
		value := job.streams[0].poll()
		result := &value
		if result.pending { return CompletionJobPoll{ pending: true } }
		if failure := copy_option(result.failure) {
			job.finished = true
			return CompletionJobPoll{ failed: true, error: failure.clone() }
		}
		if result.done {
			job.finished = true
			if job.contexts.len == 0 {
				return CompletionJobPoll{ failed: true, error: 'ChatGPT subscription compaction returned no replacement context' }
			}
			return CompletionJobPoll{ compaction: [CompactionResult{ context: job.contexts[0].clone(), usage: job.usage }] }
		}
		match result.event.kind {
			.compaction_finished {
				if job.contexts.len > 0 {
					job.finished = true
					return CompletionJobPoll{ failed: true, error: 'ChatGPT subscription compaction returned multiple replacement contexts' }
				}
				job.contexts = [result.event.context.clone()]
			}
			.usage_update { job.usage = result.event.usage.clone() }
			.other {}
		}
	}
	return CompletionJobPoll{ pending: true }
}

fn response_headers(request &ResponseRequest, credentials &CodexCredentials) []Header {
	if value := copy_option(request.prompt_cache_key) {
		return codex_extra_headers(credentials, &value)
	}
	return codex_extra_headers(credentials, none)
}
