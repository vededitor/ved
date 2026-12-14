// SPDX-License-Identifier: GPL-3.0-or-later
// Production support from crates/agent/src/tools/evals/edit_file.rs.
module editfileeval

import modules.agent.editfiletool as edit
import modules.extensions.wasmhostv080 as api
import sync.arc

// Rust str::trim follows Unicode White_Space, including non-ASCII separators.
const eval_rust_whitespace = '\t\n\v\f\r \u0085\u00a0\u1680\u2000\u2001\u2002\u2003\u2004\u2005\u2006\u2007\u2008\u2009\u200a\u2028\u2029\u202f\u205f\u3000'

pub enum Role {
	system
	user
	assistant
}

pub struct TextContent implements IClone {
pub:
	value string
}

pub struct ToolUseContent implements IClone {
pub:
	id                arc.Arc[string]
	name              arc.Arc[string]
	raw_input         string
	input             api.JsonValue
	is_input_complete bool
	thought_signature ?string
}

pub struct ToolResultContent implements IClone {
pub:
	id       arc.Arc[string]
	name     arc.Arc[string]
	is_error bool
	content  []arc.Arc[string]
}

pub type MessageContent = TextContent | ToolUseContent | ToolResultContent

pub struct Message implements IClone {
pub:
	role              Role
	content           []MessageContent
	reasoning_details ?string
pub mut:
	cache bool
}

pub struct ToolDefinition implements IClone {
pub:
	name   string
	schema api.JsonValue
}

pub struct Request implements IClone {
pub:
	messages         []Message
	tools            []ToolDefinition
	thinking_allowed bool
	thinking_effort  ?string
}

pub struct Model implements IClone {
pub:
	native api.Handle
	id     string
	effort ?string
}

pub fn (model &'a Model) native_lease['a]() &'a api.NativeLease { return model.native.lease() }

pub struct SelectedModel implements IClone {
pub:
	provider string
	model    string
}

pub struct DiffJudgeTemplate {
pub:
	diff       string
	assertions string
}

pub const diff_judge_template_name = 'diff_judge.hbs'

pub struct EvalInput implements IClone {
pub mut:
	conversation []Message
pub:
	input_file_path string
	input_content   ?string
	assertion       EvalAssertion
}

pub fn new_eval_input(conversation []Message, input_file_path string, input_content ?string, assertion EvalAssertion) EvalInput {
	return EvalInput{ conversation: conversation, input_file_path: input_file_path, input_content: input_content, assertion: assertion }
}

pub struct EvalSample implements IClone {
pub:
	text_before string
	text_after  string
	tool_input  edit.Input
	diff        string
}

pub struct AssertionOutcome implements IClone {
pub:
	score   uint
	message ?string
}

pub struct EvalOutput implements IClone {
pub:
	sample    EvalSample
	assertion AssertionOutcome
}

enum AssertionKind {
	exact_diffs
	judge
	custom
}

struct AssertionData {
	kind           AssertionKind
	expected_diffs []string
	assertions     string
	callbacks      []api.Handle
}

pub struct EvalAssertion implements Owned, IClone {
	data arc.Arc[AssertionData]
}

pub fn (assertion &EvalAssertion) clone() EvalAssertion {
	return EvalAssertion{ data: assertion.data.clone() }
}

pub fn new_assertion(callback api.Handle) EvalAssertion {
	return EvalAssertion{ data: arc.new(AssertionData{ kind: .custom, callbacks: [callback] }) }
}

pub fn assert_diff_any(expected_diffs []string) EvalAssertion {
	return EvalAssertion{ data: arc.new(AssertionData{ kind: .exact_diffs, expected_diffs: expected_diffs }) }
}

pub fn judge_diff(assertions string) EvalAssertion {
	return EvalAssertion{ data: arc.new(AssertionData{ kind: .judge, assertions: assertions }) }
}

pub struct EditToolTest implements IClone {
pub:
	fs                    api.Handle
	project               api.Handle
	model                 Model
	judge_model           Model
	model_thinking_effort ?string
}

pub struct WorktreeContext implements IClone {
pub:
	root_name  string
	abs_path   string
	rules_file ?string
}

pub struct SystemPrompt {
pub:
	worktrees       []WorktreeContext
	available_tools []string
	model_name      ?string
	date            string
	user_agents_md  ?string
	sandboxing      bool
	is_linux        bool
	is_windows      bool
	shell           string
}

pub struct SettingsOptions implements Copy {
pub:
	ensure_final_newline_on_save bool
	format_on_save_off           bool
}

pub enum CompletionKind {
	text
	tool_use
	stop
	parse_error
	other
	end
}

pub struct CompletionEvent implements IClone {
pub:
	kind           CompletionKind
	text           string
	tool_name      string
	input_complete bool
	input_json     string
	stop_debug     string
	raw_input      string
	parse_error    string
}

pub struct TextChunk implements IClone {
pub:
	end  bool
	text string
}

pub enum EditOutcomeKind {
	success
	output_error
}

pub struct EditOutcome {
pub:
	kind    EditOutcomeKind
	text    string
	display string
}

pub struct RegexCapture {
pub:
	first ?string
}

// Missing native modules expose only the imported primitives used by this
// source. Every begin_* owns its moved captures, registers wakes and returns
// an actual native future; its release callback cancels unfinished work.
pub interface Host {
mut:
	allow_parking()
	new_fake_fs() api.Handle
	set_global_fs(fs api.Handle)
	install_test_settings(options SettingsOptions)
	init_tokio()
	new_http_client(user_agent &string) !api.Handle
	set_http_client(client api.Handle)
	production_client() api.Handle
	new_user_store(client api.Handle) api.Handle
	init_language_model()
	register_token_listener(client api.Handle, user_store api.Handle)
	init_language_models(user_store api.Handle, client api.Handle)
	begin_insert_tree(fs api.Handle, root string, encoded_json string) api.Job[api.Unit]
	begin_project(fs api.Handle, roots []string) api.Job[api.Handle]
	environment(key &string) ?string
	parse_selected_model(text &string) !SelectedModel
	providers() []api.Handle
	provider(id &string) ?api.Handle
	begin_authenticate(provider api.Handle) api.Job[api.Unit]
	provided_models(provider &api.Handle) []Model
	provider_for_model(model &Model) !api.Handle
	begin_completion(provider api.Handle, model Model, request Request) api.Job[api.Handle]
	begin_text_completion(provider api.Handle, model Model, request Request) api.Job[api.Handle]
	poll_event(stream &api.Handle) api.NativePoll[CompletionEvent]
	poll_text(stream &api.Handle) api.NativePoll[TextChunk]
	completion_retry_delay(error &api.Failure, attempt int) ?u64
	begin_timer(milliseconds u64) api.Job[api.Unit]
	log_retry(attempt int, milliseconds u64)
	begin_insert_file(fs api.Handle, path string, content string) api.Job[api.Unit]
	// Imported Path::strip_prefix and Path::join preserve native path semantics.
	input_absolute_path(root &string, prefix &string, path &string) string
	run_until_parked()
	built_in_tools() []ToolDefinition
	current_date() string
	default_shell() string
	render_system_prompt(template &SystemPrompt) !string
	render_diff_judge(template &DiffJudgeTemplate, name &string) !string
	project_languages(project &api.Handle) api.Handle
	context_server_store(project &api.Handle) api.Handle
	new_context_registry(store api.Handle) api.Handle
	new_thread(project api.Handle, registry api.Handle, model Model, project_context []WorktreeContext, templates_default bool) api.Handle
	thread_action_log(agent_thread &api.Handle) api.Handle
	new_edit_tool(project api.Handle, agent_thread api.WeakHandle, action_log api.Handle, languages api.Handle) api.Handle
	test_event_stream() api.Handle
	begin_edit_tool(tool api.Handle, input edit.Input, events api.Handle) api.Job[EditOutcome]
	unified_diff(before &string, after &string) string
	apply_diff_patch(before &string, patch &string) !string
	begin_custom_assertion(callback api.Handle, sample EvalSample, judge Model) api.Job[AssertionOutcome]
	regex_capture(pattern &string, text &string) !RegexCapture
	debug_string(text &string) string
	pretty_json(value &api.JsonValue) !string
	pretty_tool_input(value &edit.Input) string
	with_context(error api.Failure, context string) api.Failure
}

pub fn message(role Role, contents []MessageContent) Message {
	return Message{ role: role, content: contents }
}

pub fn text(value string) MessageContent { return TextContent{ value: value } }

pub fn tool_use(id arc.Arc[string], name arc.Arc[string], input api.JsonValue, mut host Host) MessageContent {
	raw_input := host.pretty_json(&input) or { panic(err.msg()) }
	return ToolUseContent{ id: id, name: name, raw_input: raw_input, input: input, is_input_complete: true }
}

pub fn tool_result(id arc.Arc[string], name arc.Arc[string], result arc.Arc[string]) MessageContent {
	return ToolResultContent{ id: id, name: name, content: [result] }
}

// Rust str::lines drops the final empty terminator and strips CR only in CRLF.
fn source_lines(input &string) []string {
	if input.len == 0 { return []string{} }
	mut result := input.split('\n')
	if input.ends_with('\n') { result.delete_last() }
	for i in 0 .. result.len {
		if result[i].ends_with('\r') && (i < result.len - 1 || input.ends_with('\n')) {
			result[i] = result[i][..result[i].len - 1]
		}
	}
	return result
}

pub fn lines(input &string, start int, end int) string {
	assert start >= 0 && end >= start
	values := source_lines(input)
	mut selected := []string{}
	for i in start .. end {
		if i >= values.len { break }
		selected << values[i].clone()
	}
	return selected.join('\n')
}

pub fn strip_empty_lines(text &string) string {
	values := source_lines(text)
	mut selected := []string{}
	for value in values { if value.trim(eval_rust_whitespace).len > 0 { selected << value } }
	return selected.join('\n')
}

pub fn (output &EvalOutput) format(mut host Host) string {
	mut result := 'Score: ${output.assertion.score}\n'
	if value := output.assertion.message { result += 'Message: ${value}\n' }
	result += 'Diff:\n${output.sample.diff}\n'
	result += 'Tool Input:\n${host.pretty_tool_input(&output.sample.tool_input)}\n'
	return result
}

fn model_effort(model &Model) ?string {
	if value := model.effort { return value.clone() }
	return none
}
