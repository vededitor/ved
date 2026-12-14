// SPDX-License-Identifier: GPL-3.0-or-later
module editfileeval

import modules.extensions.wasmhostv080 as api
import strconv

pub struct AssertionTask implements Owned {
mut:
	assertion EvalAssertion
	sample    EvalSample
	judges    []Model
	custom    []api.Job[AssertionOutcome]
	retries   []RetryTask
	streams   []api.Handle
	output    string
	started   bool
	done      bool
}

pub fn (assertion &EvalAssertion) run(sample &EvalSample, judge Model) AssertionTask {
	return AssertionTask{ assertion: assertion.clone(), sample: sample.clone(), judges: [judge] }
}

pub fn (mut task AssertionTask) poll(mut host Host) api.NativePoll[AssertionOutcome] {
	assert !task.done
	data := task.assertion.data.get()
	if data.kind == .exact_diffs {
		task.done = true
		mut matches := false
		for expected_diff in data.expected_diffs {
			expected := host.apply_diff_patch(&task.sample.text_before, &expected_diff) or { continue }
			if strip_empty_lines(&expected) == strip_empty_lines(&task.sample.text_after) {
				matches = true
				break
			}
		}
		return api.native_ready[AssertionOutcome](AssertionOutcome{
			score: if matches {
				uint(100)
			} else {
				uint(0)
			}
		})
	}
	if data.kind == .custom {
		if !task.started {
			task.started = true
			task.custom << host.begin_custom_assertion(data.callbacks[0].clone(), task.sample.clone(), task.judges.pop())
		}
		mut result := task.custom[0].poll()
		if result.state == .pending { return result }
		task.done = true
		task.custom = []
		return result
	}
	if !task.started {
		task.started = true
		prompt := host.render_diff_judge(&DiffJudgeTemplate{ diff: task.sample.diff.clone(), assertions: data.assertions.clone() }, &diff_judge_template_name) or {
			task.done = true
			return api.native_failed[AssertionOutcome](host.with_context(api.failure_from(err), 'Failed to render diff judge template'))
		}
		judge := task.judges.pop()
		mut effort := ?string(none)
		if value := judge.effort { effort = value.clone() }
		request := Request{ messages: [message(.user, [text(prompt)])], thinking_allowed: true, thinking_effort: effort }
		provider := host.provider_for_model(&judge) or {
			task.done = true
			return api.native_failed[AssertionOutcome](api.failure_from(err))
		}
		task.retries << retry_on_rate_limit(.judge_stream, judge, request, [provider])
	}
	if task.retries.len > 0 {
		mut result := task.retries[0].poll(mut host)
		if result.state == .pending { return api.native_pending[AssertionOutcome]() }
		task.retries = []
		if result.state == .failed {
			task.done = true
			return api.native_failed[AssertionOutcome](result.take_error())
		}
		value := result.take()
		if value is StreamValue {
			task.streams << value.stream
		} else {
			panic('judge completion returned an edit input')
		}
	}
	for {
		mut result := host.poll_text(&task.streams[0])
		if result.state == .pending { return api.native_pending[AssertionOutcome]() }
		if result.state == .failed {
			task.done = true
			task.streams = []
			return api.native_failed[AssertionOutcome](result.take_error())
		}
		chunk := result.take()
		if chunk.end {
			task.done = true
			task.streams = []
			pattern := r'<score>(\d+)</score>'
			capture := host.regex_capture(&pattern, &task.output) or {
				return api.native_failed[AssertionOutcome](host.with_context(api.failure_from(err), 'Failed to compile score regex'))
			}
			if digits := capture.first {
				score := strconv.parse_uint(digits, 10, int(sizeof(uint) * 8)) or { u64(0) }
				return api.native_ready[AssertionOutcome](AssertionOutcome{ score: uint(score), message: task.output.clone() })
			}
			return api.native_failed[AssertionOutcome](api.failure('No score found in response. Raw output: ${task.output}'))
		}
		task.output += chunk.text
	}
	return api.native_pending[AssertionOutcome]()
}
