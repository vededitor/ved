// SPDX-License-Identifier: GPL-3.0-or-later
// Translation of crates/agent/src/tools/evals/terminal_tool.rs.
module terminaltooleval

import sync.arc

pub enum Role { system user assistant tool }

pub struct MessageContent implements IClone {
pub:
	value string
}

pub struct Message implements IClone {
pub:
	role Role
	content []MessageContent
	reasoning_details ?string
pub mut:
	cache bool
}

pub struct TerminalToolInput implements IClone {
pub:
	command string @[required]
	cd string @[required]
	timeout_ms ?u64
	head_lines ?u64
	tail_lines ?u64
}

pub struct EvalAssertionOutcome implements IClone {
pub:
	score u64
	message ?string
}

pub type AssertionFn = fn (input &TerminalToolInput) EvalAssertionOutcome

struct AssertionCallable {
	check AssertionFn @[required]
}

pub struct CommandAssertion {
pub:
	description string
	check arc.Arc[AssertionCallable]
}

pub fn new_assertion(description string, check AssertionFn) CommandAssertion {
	return CommandAssertion{description: description, check: arc.new(AssertionCallable{check: check})}
}

pub fn (assertion &CommandAssertion) clone() CommandAssertion {
	return CommandAssertion{description: assertion.description.clone(), check: assertion.check.clone()}
}

pub fn (assertion &CommandAssertion) evaluate(input &TerminalToolInput) EvalAssertionOutcome {
	return assertion.check.get().check(input)
}

pub struct EvalInput {
pub mut:
	conversation []Message
pub:
	assertion CommandAssertion
}

pub fn new_eval(conversation []Message, assertion CommandAssertion) EvalInput {
	return EvalInput{conversation: conversation, assertion: assertion}
}

pub struct EvalOutput {
pub:
	tool_input TerminalToolInput
	assertion EvalAssertionOutcome
	assertion_description string
}

pub struct Model implements IClone {
pub:
	provider string
	id string
	default_effort ?string
}

pub struct SelectedModel {
pub:
	provider string
	model string
}

pub struct ToolDefinition implements IClone {
pub:
	name string
	schema string
}

pub struct LanguageModelRequest implements IClone {
pub:
	messages []Message
	tools []ToolDefinition
	thinking_allowed bool
	thinking_effort ?string
}

pub struct SystemPromptInput {
pub:
	root_name string = 'root'
	abs_path string = '/path/to/root'
	rules_file ?string
	available_tools []string
	model_name ?string
	date string
	user_agents_md ?string
	sandboxing bool
	is_linux bool
	is_windows bool
	shell string
}

pub enum EventKind { tool_use text stop parse_error other }

pub struct CompletionEvent implements IClone {
pub:
	kind EventKind
	tool_name string
	input_complete bool
	input string
	text string
	stop_reason string
	parse_error string
}

pub struct StreamItem {
pub:
	done bool
	event CompletionEvent
}

// A retained asynchronous completion stream. next waits for one completion
// event; close cancels it on early success or error, as dropping the Rust stream
// does. Concrete adapters can retain their model/provider in arc.Arc fields.
pub interface CompletionStream {
mut:
	next() !StreamItem
	close()
}

// GPUI, provider registry, prompt templates and the retry-delay classifier are
// external siblings. These typed hooks expose those operations individually;
// request construction, stream reduction and retry control stay in this module.
pub interface Host {
mut:
	allow_parking()
	install_fake_filesystem()
	install_test_settings()
	init_tokio()
	install_http_client(user_agent &string) !
	create_production_client_and_user_store()
	init_language_model()
	register_token_refresh_listener()
	init_language_models()
	environment(name &string) ?string
	provider_ids() []string
	authenticate(provider &string) !
	provided_models(provider &string) []Model
	built_in_tools() []ToolDefinition
	local_date() string
	is_linux() bool
	is_windows() bool
	default_shell_preferring_bash() string
	render_system_prompt(input &SystemPromptInput) !string
	stream_completion(model &Model, request LanguageModelRequest) !CompletionStream
	completion_retry_delay(message &string, attempt int) ?u64
	wait_millis(delay u64)
	log_retry(message &string)
	run_until_parked()
}

pub struct TerminalToolTest {
	model arc.Arc[Model]
	model_thinking_effort ?string
}

pub enum OutcomeKind { passed failed }

pub struct RunOutput {
pub:
	outcome OutcomeKind
	output EvalOutput
}
