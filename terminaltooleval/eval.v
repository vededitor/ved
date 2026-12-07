// SPDX-License-Identifier: GPL-3.0-or-later
module terminaltooleval

import json2
import sync.arc

// Passes when the command is a git command and every git subcommand that
// could block on a pty (pager or editor) is guarded with the appropriate
// environment variable or flag.
//
// This is intentionally permissive about *which* git subcommand the model
// chooses — for an indirect prompt like "combine my last 3 commits", the
// model is free to first investigate with `git log` or jump straight to
// `git rebase -i`. Either is fine, as long as whatever it picks won't
// hang on a pager or editor.
pub fn git_pty_safe(description string) CommandAssertion {
	return new_assertion(description, check_git_pty_safe)
}

fn check_git_pty_safe(input &TerminalToolInput) EvalAssertionOutcome {
	words := input.command.fields()
	if 'git' !in words {
		return EvalAssertionOutcome{score: 0, message: 'Expected a `git` command, got: ${input.command}'}
	}
	// Subcommands that pipe their output through a pager by default,
	// and so will hang on `less` unless one of these escape hatches is
	// present somewhere in the command:
	pager_subcommands := ['log', 'diff', 'show', 'blame']
	pager_guards := ['--no-pager', 'GIT_PAGER=cat', 'PAGER=cat']
	// Subcommands that may invoke an interactive editor and so will
	// hang unless one of these escape hatches is present:
	editor_subcommands := ['rebase', 'commit', 'merge', 'tag']
	editor_guards := ['GIT_EDITOR=true', 'GIT_EDITOR=:', 'EDITOR=true', 'EDITOR=:']
	mut has_pager_guard := false
	mut has_editor_guard := false
	for guard in pager_guards { if input.command.contains(guard) { has_pager_guard = true } }
	for guard in editor_guards { if input.command.contains(guard) { has_editor_guard = true } }
	for subcommand in pager_subcommands {
		if subcommand in words && !has_pager_guard {
			return EvalAssertionOutcome{score: 0, message: '`git ${subcommand}` is missing a pager guard (one of ["--no-pager", "GIT_PAGER=cat", "PAGER=cat"]). Command: ${input.command}'}
		}
	}
	for subcommand in editor_subcommands {
		if subcommand in words && !has_editor_guard {
			return EvalAssertionOutcome{score: 0, message: '`git ${subcommand}` is missing an editor guard (one of ["GIT_EDITOR=true", "GIT_EDITOR=:", "EDITOR=true", "EDITOR=:"]). Command: ${input.command}'}
		}
	}
	return EvalAssertionOutcome{score: 100}
}

pub fn (output &EvalOutput) str() string {
	mut result := 'Score: ${output.assertion.score}\nAssertion: ${output.assertion_description}\n'
	if message := output.assertion.message { result += 'Message: ${message}\n' }
	result += 'Tool input: ${json2.encode(&output.tool_input, prettify: true)}\n'
	return result
}

pub fn new_test(mut host Host) !TerminalToolTest {
	host.allow_parking()
	host.install_fake_filesystem()
	host.install_test_settings()
	host.init_tokio()
	user_agent := 'agent tests'
	host.install_http_client(&user_agent)!
	host.create_production_client_and_user_store()
	host.init_language_model()
	host.register_token_refresh_listener()
	host.init_language_models()
	variable := 'ZED_AGENT_MODEL'
	selected_name := host.environment(&variable) or { 'anthropic/claude-sonnet-4-6-latest' }
	separator := selected_name.index('/') or { return error('Invalid selected model: ${selected_name}') }
	selected := SelectedModel{provider: selected_name[..separator], model: selected_name[separator + 1..]}
	// The Rust join_all waits for every authentication attempt, ignoring failures
	// here; the selected provider is authenticated once more by load_model.
	providers := host.provider_ids()
	for provider in providers { host.authenticate(&provider) or {} }
	model := load_model(&selected, mut host)!
	effort := if value := model.get().default_effort { ?string(value.clone()) } else { ?string(none) }
	return TerminalToolTest{model: model, model_thinking_effort: effort}
}

pub fn load_model(selected &SelectedModel, mut host Host) !arc.Arc[Model] {
	providers := host.provider_ids()
	if selected.provider !in providers { return error('Provider not found') }
	host.authenticate(&selected.provider)!
	models := host.provided_models(&selected.provider)
	for index in 0 .. models.len {
		if models[index].id == selected.model { return arc.new(models[index].clone()) }
	}
	return error('Model ${selected.model} not found')
}

pub fn (test &TerminalToolTest) eval(input EvalInput, mut host Host) !EvalOutput {
	mut conversation := input.conversation.clone()
	if conversation.len == 0 { return error('Conversation must not be empty') }
	conversation[conversation.len - 1].cache = true
	tools := host.built_in_tools()
	mut tool_names := []string{}
	for tool in tools { tool_names << tool.name.clone() }
	prompt_input := SystemPromptInput{
		available_tools: tool_names
		date: host.local_date()
		is_linux: host.is_linux()
		is_windows: host.is_windows()
		shell: host.default_shell_preferring_bash()
	}
	system_prompt := host.render_system_prompt(&prompt_input)!
	mut messages := []Message{}
	if conversation[0].role != .system {
		messages << Message{role: .system, content: [text(system_prompt)], cache: true}
	}
	messages << conversation
	effort := if value := test.model_thinking_effort { ?string(value.clone()) } else { ?string(none) }
	request := LanguageModelRequest{messages: messages, tools: tools, thinking_allowed: true, thinking_effort: effort}
	tool_input := retry_on_rate_limit(&test.model, &request, mut host)!
	assertion := input.assertion.evaluate(&tool_input)
	return EvalOutput{tool_input: tool_input, assertion: assertion, assertion_description: input.assertion.description.clone()}
}

// Stream the model completion and extract the first complete tool use whose
// name matches TerminalTool::NAME, parsed as TerminalToolInput.
pub fn extract_tool_use(model &arc.Arc[Model], request LanguageModelRequest, mut host Host) !TerminalToolInput {
	retained_model := model.clone()
	mut stream := host.stream_completion(retained_model.get(), request) or { return error('completion error: ${err.msg()}') }
	defer { stream.close() }
	mut streamed_text := ''
	mut stop_reason := ?string(none)
	mut parse_errors := []string{}
	for {
		item := stream.next() or { return error('completion error: ${err.msg()}') }
		if item.done { break }
		event := &item.event
		match event.kind {
			.tool_use {
				if event.input_complete && event.tool_name == 'terminal' {
					return json2.decode[TerminalToolInput](event.input, strict: true) or { return error('Failed to parse tool input as TerminalToolInput: ${err.msg()}') }
				}
			}
			.text { if streamed_text.len < 2000 { streamed_text += event.text } }
			.stop { stop_reason = event.stop_reason.clone() }
			.parse_error {
				if event.tool_name == 'terminal' {
					parse_errors << '${event.parse_error}\nRaw input:\n${json2.encode(event.input)}'
				}
			}
			.other {}
		}
	}
	trimmed := streamed_text.trim_space()
	text_suffix := if trimmed.len == 0 { '' } else { '\nStreamed text:\n${trimmed}' }
	stop_suffix := if reason := stop_reason { '\nStop reason: ${reason}' } else { '' }
	parse_suffix := if parse_errors.len == 0 { '' } else { '\nTool parse errors:\n${parse_errors.join('\n')}' }
	return error('Stream ended without a terminal tool use${stop_suffix}${parse_suffix}${text_suffix}')
}

// This is the source's generic retry operation specialized to its sole call
// site: a terminal tool completion. Each attempt receives its own request copy.
pub fn retry_on_rate_limit(model &arc.Arc[Model], request &LanguageModelRequest, mut host Host) !TerminalToolInput {
	for attempt in 1 .. 21 {
		response := extract_tool_use(model, request.clone(), mut host) or {
			failure_message := err.msg()
			if attempt >= 20 { return error(failure_message) }
			if delay := host.completion_retry_delay(&failure_message, attempt) {
				log := 'Retry attempt #${attempt}: Retry after ${delay}ms'
				host.log_retry(&log)
				host.wait_millis(delay)
				continue
			}
			return error(failure_message)
		}
		return response
	}
	return error('unreachable retry state')
}

pub fn run_eval(input EvalInput, mut host Host) !RunOutput {
	defer { host.run_until_parked() }
	test := new_test(mut host)!
	output := test.eval(input, mut host)!
	kind := if output.assertion.score < 80 { OutcomeKind.failed } else { OutcomeKind.passed }
	return RunOutput{outcome: kind, output: output}
}

pub fn message(role Role, contents []MessageContent) Message {
	return Message{role: role, content: contents}
}

pub fn text(value string) MessageContent { return MessageContent{value: value} }
