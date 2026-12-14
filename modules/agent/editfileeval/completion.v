// SPDX-License-Identifier: GPL-3.0-or-later
module editfileeval

import modules.agent.editfiletool as edit
import modules.extensions.wasmhostv080 as api

pub struct ExtractionTask implements Owned {
mut:
	start_jobs    []api.Job[api.Handle]
	streams       []api.Handle
	errors        []api.Failure
	streamed_text string
	stop_reason   ?string
	parse_errors  []string
	done          bool
}

/// Stream the model completion and extract the first complete tool use
/// whose name matches `EditFileTool::NAME`, parsed as `EditFileToolInput`.
pub fn (test &EditToolTest) extract_tool_use(request Request, mut host Host) ExtractionTask {
	return begin_extraction(test.model.clone(), request, mut host)
}

fn begin_extraction(model Model, request Request, mut host Host) ExtractionTask {
	provider := host.provider_for_model(&model) or { return ExtractionTask{ errors: [api.failure('completion error: ${err.msg()}')] } }
	job := host.begin_completion(provider, model, request)
	return ExtractionTask{ start_jobs: [job] }
}

pub fn (mut task ExtractionTask) poll(mut host Host) api.NativePoll[edit.Input] {
	assert !task.done
	if task.errors.len > 0 {
		task.done = true
		return api.native_failed[edit.Input](task.errors.pop())
	}
	if task.start_jobs.len > 0 {
		mut start := task.start_jobs[0].poll()
		if start.state == .pending { return api.native_pending[edit.Input]() }
		task.start_jobs = []api.Job[api.Handle]{}
		if start.state == .failed {
			task.done = true
			failure := start.take_error()
			return api.native_failed[edit.Input](api.failure('completion error: ${failure.display}'))
		}
		task.streams << start.take()
	}
	for {
		mut next := host.poll_event(&task.streams[0])
		if next.state == .pending { return api.native_pending[edit.Input]() }
		if next.state == .failed {
			task.done = true
			failure := next.take_error()
			task.streams = []
			return api.native_failed[edit.Input](api.failure('completion error: ${failure.display}'))
		}
		event := next.take()
		match event.kind {
			.tool_use {
				if event.input_complete && event.tool_name == edit.name {
					task.done = true
					task.streams = []
					input := edit.input_deserialize_value(&event.input_json) or {
						return api.native_failed[edit.Input](host.with_context(api.failure_from(err), 'Failed to parse tool input as EditFileToolInput'))
					}
					return api.native_ready[edit.Input](input)
				}
			}
			.text {
				if task.streamed_text.len < 2000 { task.streamed_text += event.text }
			}
			.stop { task.stop_reason = event.stop_debug.clone() }
			.parse_error {
				if event.tool_name == edit.name {
					task.parse_errors << '${event.parse_error}\nRaw input:\n${host.debug_string(&event.raw_input)}'
				}
			}
			.end {
				task.done = true
				task.streams = []
				trimmed := task.streamed_text.trim(eval_rust_whitespace)
				text_suffix := if trimmed.len == 0 { '' } else { '\nStreamed text:\n${trimmed}' }
				stop_suffix := if reason := task.stop_reason {
					'\nStop reason: ${reason}'
				} else {
					''
				}
				parse_suffix := if task.parse_errors.len == 0 {
					''
				} else {
					'\nTool parse errors:\n${task.parse_errors.join('\n')}'
				}
				return api.native_failed[edit.Input](api.failure('Stream ended without an edit_file tool use${stop_suffix}${parse_suffix}${text_suffix}'))
			}
			.other {}
		}
	}
	return api.native_pending[edit.Input]()
}

pub enum RetryKind {
	extract
	judge_stream
}

pub struct InputValue {
pub:
	input edit.Input
}

pub struct StreamValue {
pub:
	stream api.Handle
}

pub type RetryValue = InputValue | StreamValue

pub struct RetryTask implements Owned {
mut:
	kind               RetryKind
	model              Model
	request            Request
	providers          []api.Handle
	extractors         []ExtractionTask
	streams            []api.Job[api.Handle]
	timers             []api.Job[api.Unit]
	completed_attempts int
	done               bool
}

// The source's generic async retry has two concrete result types in this file.
// Both variants retain the same owned request factory and timer semantics.
pub fn retry_on_rate_limit(kind RetryKind, model Model, request Request, providers []api.Handle) RetryTask {
	return RetryTask{ kind: kind, model: model, request: request, providers: providers }
}

fn (mut task RetryTask) start_attempt(mut host Host) {
	if task.kind == .extract {
		task.extractors << begin_extraction(task.model.clone(), task.request.clone(), mut host)
	} else {
		assert task.providers.len == 1
		task.streams << host.begin_text_completion(task.providers[0].clone(), task.model.clone(), task.request.clone())
	}
}

fn (mut task RetryTask) poll_attempt(mut host Host) api.NativePoll[RetryValue] {
	if task.kind == .extract {
		mut result := task.extractors[0].poll(mut host)
		if result.state == .pending { return api.native_pending[RetryValue]() }
		task.extractors = []
		if result.state == .failed { return api.native_failed[RetryValue](result.take_error()) }
		return api.native_ready[RetryValue](InputValue{ input: result.take() })
	}
	mut result := task.streams[0].poll()
	if result.state == .pending { return api.native_pending[RetryValue]() }
	task.streams = []
	if result.state == .failed { return api.native_failed[RetryValue](result.take_error()) }
	return api.native_ready[RetryValue](StreamValue{ stream: result.take() })
}

pub fn (mut task RetryTask) poll(mut host Host) api.NativePoll[RetryValue] {
	assert !task.done
	for {
		if task.timers.len > 0 {
			mut timer := task.timers[0].poll()
			if timer.state == .pending { return api.native_pending[RetryValue]() }
			task.timers = []
			if timer.state == .failed {
				task.done = true
				return api.native_failed[RetryValue](timer.take_error())
			}
		}
		if task.extractors.len == 0 && task.streams.len == 0 { task.start_attempt(mut host) }
		mut response := task.poll_attempt(mut host)
		if response.state == .pending { return response }
		task.completed_attempts++
		if task.completed_attempts >= 20 {
			task.done = true
			return response
		}
		if response.state == .failed {
			if delay := host.completion_retry_delay(&response.errors[0], task.completed_attempts) {
				host.log_retry(task.completed_attempts, delay)
				task.timers << host.begin_timer(delay)
				continue
			}
		}
		task.done = true
		return response
	}
	return api.native_pending[RetryValue]()
}
