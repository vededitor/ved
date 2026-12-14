// SPDX-License-Identifier: GPL-3.0-or-later
module editfileeval

import modules.agent.editfiletool as edit
import modules.extensions.wasmhostv080 as api

enum EvalStage {
	prepare
	insert
	extract
	edit
	assert_result
	done
}

pub struct EvalTask implements Owned {
mut:
	test        EditToolTest
	inputs      []EvalInput
	stage       EvalStage
	insert_jobs []api.Job[api.Unit]
	retries     []RetryTask
	tool_inputs []edit.Input
	edit_jobs   []api.Job[EditOutcome]
	threads     []api.Handle
	samples     []EvalSample
	assertions  []AssertionTask
	errors      []api.Failure
}

pub fn (test &EditToolTest) eval(input EvalInput, mut host Host) EvalTask {
	mut value := input
	if value.conversation.len == 0 {
		return EvalTask{ test: test.clone(), inputs: [value], errors: [api.failure('Conversation must not be empty')] }
	}
	value.conversation[value.conversation.len - 1].cache = true
	mut jobs := []api.Job[api.Unit]{}
	mut stage := EvalStage.prepare
	// Populate the FakeFs so `resolve_path` / `entry_for_path` can find
	// the file in the worktree.
	if content := value.input_content {
		root := '/root'
		prefix := 'root'
		path := host.input_absolute_path(&root, &prefix, &value.input_file_path)
		jobs << host.begin_insert_file(test.fs.clone(), path, content.clone())
		stage = .insert
	}
	return EvalTask{ test: test.clone(), inputs: [value], stage: stage, insert_jobs: jobs }
}

fn prepare_request(mut input EvalInput, test &EditToolTest, mut host Host) !Request {
	tools := host.built_in_tools()
	mut tool_names := []string{}
	for tool in tools { tool_names << tool.name.clone() }
	mut is_linux := false
	mut is_windows := false
	$if linux {
		is_linux = true
	}
	$if windows {
		is_windows = true
	}
	template := SystemPrompt{ worktrees: [WorktreeContext{ root_name: 'root', abs_path: '/path/to/root' }], available_tools: tool_names, date: host.current_date(), is_linux: is_linux, is_windows: is_windows, shell: host.default_shell() }
	system_prompt := host.render_system_prompt(&template)!
	has_system := input.conversation.len > 0 && input.conversation[0].role == .system
	mut messages := []Message{}
	if !has_system {
		messages << Message{ role: .system, content: [TextContent{ value: system_prompt }], cache: true }
	}
	for input.conversation.len > 0 { messages << input.conversation.pop_left() }
	mut effort := ?string(none)
	if value := test.model_thinking_effort { effort = value.clone() }
	return Request{ messages: messages, tools: tools, thinking_allowed: true, thinking_effort: effort }
}

pub fn (mut task EvalTask) poll(mut host Host) api.NativePoll[EvalOutput] {
	assert task.stage != .done
	if task.errors.len > 0 {
		task.stage = .done
		return api.native_failed[EvalOutput](task.errors.pop())
	}
	for {
		match task.stage {
			.insert {
				mut result := task.insert_jobs[0].poll()
				if result.state == .pending { return api.native_pending[EvalOutput]() }
				task.insert_jobs = []
				if result.state == .failed {
					task.stage = .done
					return api.native_failed[EvalOutput](result.take_error())
				}
				// Wait for the worktree to pick up the new file.
				host.run_until_parked()
				task.stage = .prepare
			}
			.prepare {
				request := prepare_request(mut task.inputs[0], &task.test, mut host) or {
					task.stage = .done
					return api.native_failed[EvalOutput](api.failure_from(err))
				}
				// The model will call the tool as "edit_file" (the production-visible
				// name), but the schema is from EditFileTool.
				task.retries << retry_on_rate_limit(.extract, task.test.model.clone(), request, [])
				task.stage = .extract
			}
			.extract {
				mut result := task.retries[0].poll(mut host)
				if result.state == .pending { return api.native_pending[EvalOutput]() }
				task.retries = []
				if result.state == .failed {
					task.stage = .done
					return api.native_failed[EvalOutput](result.take_error())
				}
				value := result.take()
				if value is InputValue {
					task.tool_inputs << value.input
				} else {
					panic('edit completion returned a text stream')
				}
				languages := host.project_languages(&task.test.project)
				registry := host.new_context_registry(host.context_server_store(&task.test.project))
				agent_thread := host.new_thread(task.test.project.clone(), registry, task.test.model.clone(), [], true)
				action_log := host.thread_action_log(&agent_thread)
				tool := host.new_edit_tool(task.test.project.clone(), agent_thread.downgrade(), action_log, languages)
				task.threads << agent_thread
				task.edit_jobs << host.begin_edit_tool(tool, task.tool_inputs[0].clone(), host.test_event_stream())
				task.stage = .edit
			}
			.edit {
				mut result := task.edit_jobs[0].poll()
				if result.state == .pending { return api.native_pending[EvalOutput]() }
				task.edit_jobs = []
				if result.state == .failed {
					task.stage = .done
					failure := result.take_error()
					return api.native_failed[EvalOutput](api.failure('Tool returned error: ${failure.display}'))
				}
				output := result.take()
				if output.kind != .success {
					task.stage = .done
					return api.native_failed[EvalOutput](api.failure('Tool returned error output: ${output.display}'))
				}
				before := if text := task.inputs[0].input_content {
					text.clone()
				} else {
					''.to_owned()
				}
				diff := host.unified_diff(&before, &output.text)
				sample := EvalSample{ tool_input: task.tool_inputs.pop(), diff: diff, text_before: before, text_after: output.text.clone() }
				task.assertions << task.inputs[0].assertion.run(&sample, task.test.judge_model.clone())
				task.samples << sample
				task.stage = .assert_result
			}
			.assert_result {
				mut result := task.assertions[0].poll(mut host)
				if result.state == .pending { return api.native_pending[EvalOutput]() }
				task.assertions = []
				task.stage = .done
				if result.state == .failed {
					return api.native_failed[EvalOutput](result.take_error())
				}
				return api.native_ready[EvalOutput](EvalOutput{ sample: task.samples.pop(), assertion: result.take() })
			}
			.done { panic('polled completed evaluation') }
		}
	}
	return api.native_pending[EvalOutput]()
}

pub enum OutcomeKind {
	failed
	passed
}

pub struct RunOutput {
pub:
	kind   OutcomeKind
	output EvalOutput
}

pub struct RunEvalTask implements Owned {
mut:
	inputs      []EvalInput
	setup       []NewTestTask
	evaluations []EvalTask
	done        bool
}

pub fn run_eval(input EvalInput, mut host Host) RunEvalTask {
	return RunEvalTask{ inputs: [input], setup: [new_edit_tool_test(mut host)] }
}

pub fn (mut task RunEvalTask) poll(mut host Host) api.NativePoll[RunOutput] {
	assert !task.done
	if task.setup.len > 0 {
		mut initialized := task.setup[0].poll(mut host)
		if initialized.state == .pending { return api.native_pending[RunOutput]() }
		task.setup = []
		if initialized.state == .failed {
			task.done = true
			return api.native_failed[RunOutput](initialized.take_error())
		}
		test := initialized.take()
		task.evaluations << test.eval(task.inputs.pop(), mut host)
		drop_owned(test)
	}
	mut evaluated := task.evaluations[0].poll(mut host)
	if evaluated.state == .pending { return api.native_pending[RunOutput]() }
	// Drop the test and its native project before draining executor work.
	task.evaluations = []
	host.run_until_parked()
	task.done = true
	if evaluated.state == .failed { return api.native_failed[RunOutput](evaluated.take_error()) }
	output := evaluated.take()
	kind := if output.assertion.score < 80 { OutcomeKind.failed } else { OutcomeKind.passed }
	return api.native_ready[RunOutput](RunOutput{ kind: kind, output: output })
}
