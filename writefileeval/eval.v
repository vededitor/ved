// SPDX-License-Identifier: GPL-3.0-or-later
// Translation of crates/agent/src/tools/evals/write_file.rs at
// 1ee5d079e0c70319134f3579db345be210b808bb. Copyright Zed contributors.
module writefileeval

import encoding.utf8
import json2
import sync.arc

pub enum Role {
	system
	user
	assistant
}

pub struct TextContent implements IClone {
pub:
	value string
}

pub struct ToolUse implements IClone {
pub:
	id                arc.Arc[string]
	name              arc.Arc[string]
	raw_input         string
	input_json        string
	is_input_complete bool
	thought_signature ?string
}

pub struct ToolResult implements IClone {
pub:
	tool_use_id arc.Arc[string]
	tool_name   arc.Arc[string]
	is_error    bool
	content     []arc.Arc[string]
	output      ?string
}

pub type MessageContent = TextContent | ToolResult | ToolUse

pub struct Message implements IClone {
pub:
	role              Role
	content           []MessageContent
	reasoning_details ?string
pub mut:
	cache bool
}

pub struct EvalInput implements IClone {
pub:
	input_file_path         string
	input_content           ?string
	expected_output_content string
pub mut:
	conversation []Message
}

pub fn new_input(conversation []Message, input_file_path string, input_content ?string, expected_output_content string) EvalInput {
	return EvalInput{
		conversation:            conversation
		input_file_path:         input_file_path
		input_content:           input_content
		expected_output_content: expected_output_content
	}
}

pub struct WriteFileInput implements IClone {
pub:
	path    string @[required]
	content string @[required]
}

pub struct WriteEvalOutput implements IClone {
pub:
	tool_input WriteFileInput
	text_after string
}

pub fn (output &WriteEvalOutput) str() string {
	return 'Tool Input:\nWriteFileToolInput {\n    path: ${rust_debug_string(&output.tool_input.path)},\n    content: ${rust_debug_string(&output.tool_input.content)},\n}\nText After:\n${output.text_after}\n'
}

// A native resource owns exactly one host release operation. Arc supplies all
// shared ownership, while the host id only identifies the actual native object.
pub struct NativeHandle implements Drop {
pub:
	id      u64
	release fn (u64) @[required]
}

fn (mut resource NativeHandle) drop() { resource.release(resource.id) }

pub struct FakeFs {
pub:
	handle NativeHandle
}

pub struct Project {
pub:
	handle NativeHandle
	fs     arc.Arc[FakeFs]
}

pub struct LanguageRegistry {
pub:
	handle NativeHandle
}

pub struct ContextServerRegistry {
pub:
	handle NativeHandle
}

pub struct ThreadState {
pub:
	handle        NativeHandle
	configuration ThreadConfiguration
}

pub struct ActionLog {
pub:
	handle NativeHandle
}

pub struct NativeTool {
pub:
	handle      NativeHandle
	environment ToolEnvironment
}

pub struct Authentication {
pub:
	handle NativeHandle
}

pub struct Model {
pub:
	handle         NativeHandle
	provider       string
	id             string
	default_effort ?string
}

pub struct SelectedModel implements IClone {
pub:
	provider string
	model    string
}

pub fn parse_selected_model(value &string) !SelectedModel {
	separator := value.index('/') or { return error('Invalid selected model: ${*value}') }
	if separator == 0 || separator + 1 == value.len {
		return error('Invalid selected model: ${*value}')
	}
	return SelectedModel{ provider: (*value)[..separator], model: (*value)[separator + 1..] }
}

pub enum InitializationStep {
	set_global_fs
	test_settings_store
	update_user_settings
	gpui_tokio
	http_client
	production_client
	user_store
	language_model
	refresh_llm_token_listener
	language_models
}

pub struct SaveSettings {
pub:
	ensure_final_newline_on_save bool
	format_on_save               bool
}

pub struct ToolDefinition implements IClone {
pub:
	name              string
	description       string
	input_schema_json string
}

pub struct WorktreeContext implements IClone {
pub:
	root_name  string
	abs_path   string
	rules_file ?string
}

pub struct ProjectContext implements IClone {
pub:
	worktrees []WorktreeContext
}

pub struct PromptEnvironment implements IClone {
pub:
	date       string
	is_linux   bool
	is_windows bool
	shell      string
}

pub struct SystemPrompt implements IClone {
pub:
	project         ProjectContext
	available_tools []string
	model_name      ?string
	date            string
	user_agents_md  ?string
	sandboxing      bool
	is_linux        bool
	is_windows      bool
	shell           string
}

pub struct Request implements IClone {
pub:
	messages         []Message
	tools            []ToolDefinition
	thinking_allowed bool
	thinking_effort  ?string
}

pub struct TextEvent {
pub:
	text string
}

pub struct StopEvent {
pub:
	reason_debug string
}

pub struct ToolUseEvent {
pub:
	tool_use ToolUse
}

pub struct ToolParseErrorEvent {
pub:
	tool_name        string
	raw_input        string
	json_parse_error string
}

pub struct OtherEvent {}

pub type CompletionEvent = OtherEvent | StopEvent | TextEvent | ToolParseErrorEvent | ToolUseEvent

pub struct NextEvent {
pub:
	event ?CompletionEvent
}

// next awaits one event. Early success releases the remaining native stream;
// an adapter must not buffer its entire upstream stream before returning it.
pub interface CompletionStream {
mut:
	next() !NextEvent
	drop()
}

struct StreamOwner implements Drop {
mut:
	streams []CompletionStream
}

fn (mut owner StreamOwner) drop() {
	for owner.streams.len > 0 { drop_owned(owner.streams.pop()) }
	unsafe { owner.streams.free() }
}

pub struct ToolEnvironment {
pub:
	project           arc.Arc[Project]
	thread            arc.Weak[ThreadState]
	action_log        arc.Arc[ActionLog]
	language_registry arc.Arc[LanguageRegistry]
}

pub struct ThreadConfiguration {
pub:
	project                 arc.Arc[Project]
	context                 ProjectContext
	context_server_registry arc.Arc[ContextServerRegistry]
	use_default_templates   bool
	model                   arc.Arc[Model]
}

pub struct ToolInvocation {
pub:
	input             WriteFileInput
	test_event_stream bool
}

pub struct ToolOutput implements IClone {
pub:
	success  bool
	new_text string
	display  string
}

pub enum OutcomeKind {
	passed
	failed
}

pub struct EvalOutcome implements IClone {
pub:
	kind    OutcomeKind
	display string
}

// These methods are solely missing cross-module/native operations. All local
// selection, request construction, stream handling, retries and checks below
// remain implemented here. Async waits are performed by the host adapter.
pub interface Runtime {
mut:
	allow_parking() !
	create_fs() !arc.Arc[FakeFs]
	initialize(InitializationStep, &arc.Arc[FakeFs], &SaveSettings, &string) !
	insert_tree(&arc.Arc[FakeFs], &string) !
	create_project(arc.Arc[FakeFs], []string) !arc.Arc[Project]
	agent_model_env() ?string
	providers() ![]string
	begin_authentication(&string) !Authentication
	wait_authentication(&Authentication) !
	provided_models(&string) ![]arc.Arc[Model]
	insert_file(&arc.Arc[FakeFs], &string, &string) !
	run_until_parked() !
	built_in_tools() ![]ToolDefinition
	prompt_environment() !PromptEnvironment
	render_prompt(&SystemPrompt) !string
	stream_completion(arc.Arc[Model], Request) !CompletionStream
	language_registry(&arc.Arc[Project]) !arc.Arc[LanguageRegistry]
	context_server_registry(&arc.Arc[Project]) !arc.Arc[ContextServerRegistry]
	create_thread(ThreadConfiguration) !arc.Arc[ThreadState]
	action_log(&arc.Arc[ThreadState]) !arc.Arc[ActionLog]
	create_tool(ToolEnvironment) !arc.Arc[NativeTool]
	run_tool(arc.Arc[NativeTool], ToolInvocation) !ToolOutput
	completion_retry_delay(IError, int) ?i64
	wait_retry(i64) !
	log_retry(int, i64)
	complete_eval(EvalOutcome) !EvalOutcome
}

pub struct WriteToolTest {
pub:
	fs                    arc.Arc[FakeFs]
	project               arc.Arc[Project]
	model                 arc.Arc[Model]
	model_thinking_effort ?string
}

pub fn new_test(mut runtime Runtime) !WriteToolTest {
	runtime.allow_parking()!
	fs := runtime.create_fs()!
	settings := SaveSettings{ ensure_final_newline_on_save: false, format_on_save: false }
	user_agent := 'agent tests'
	for step in [InitializationStep.set_global_fs, .test_settings_store, .update_user_settings,
		.gpui_tokio, .http_client, .production_client, .user_store, .language_model,
		.refresh_llm_token_listener, .language_models] {
		runtime.initialize(step, &fs, &settings, &user_agent)!
	}
	root := '/root'
	runtime.insert_tree(&fs, &root)!
	project := runtime.create_project(fs.clone(), [root.clone()])!
	model_setting := runtime.agent_model_env() or { 'anthropic/claude-sonnet-4-6-latest'.to_owned() }
	selected := parse_selected_model(&model_setting)!
	providers := runtime.providers()!
	mut tasks := []Authentication{}
	for provider in providers { tasks << runtime.begin_authentication(&provider)! }
	for tasks.len > 0 {
		task := tasks.pop_left()
		runtime.wait_authentication(&task) or {}
	}
	model := load_model(&selected, mut runtime)!
	thinking := if effort := model.get().default_effort {
		?string(effort.clone())
	} else {
		?string(none)
	}
	return WriteToolTest{ fs: fs, project: project, model: model, model_thinking_effort: thinking }
}

pub fn load_model(selected &SelectedModel, mut runtime Runtime) !arc.Arc[Model] {
	providers := runtime.providers()!
	if selected.provider !in providers { panic('Provider not found') }
	authentication := runtime.begin_authentication(&selected.provider)!
	runtime.wait_authentication(&authentication)!
	mut models := runtime.provided_models(&selected.provider)!
	for models.len > 0 {
		model := models.pop_left()
		if model.get().id == selected.model { return model }
	}
	panic('Model ${selected.model} not found')
}

// POSIX Path::join replaces the root for absolute paths and strips precisely
// the leading component "root", not arbitrary matching prefixes such as root2.
pub fn input_absolute_path(path &string) string {
	if path.starts_with('/') { return path.clone() }
	mut relative := path.clone()
	if relative == 'root' {
		relative = ''
	} else if relative.starts_with('root/') {
		relative = relative[5..]
	}
	if *path == 'root' || path.starts_with('root/') {
		for relative.starts_with('/') || relative.starts_with('./') {
			if relative.starts_with('/') {
				relative = relative[1..]
			} else {
				relative = relative[2..]
			}
		}
		if relative == '.' { relative = '' }
	}
	if relative == '' { return '/root'.to_owned() }
	return '/root/${relative}'
}

// Path equality compares normalized components while preserving parent
// components and an initial relative current-directory component.
pub fn paths_equal(left &string, right &string) bool {
	return path_components(left) == path_components(right)
}

fn path_components(path &string) []string {
	mut components := []string{}
	if path.starts_with('/') { components << '/' }
	for part in path.split('/') {
		if part == '' { continue }
		if part == '.' {
			if components.len == 0 { components << '.' }
			continue
		}
		components << part.clone()
	}
	return components
}

pub fn (test &WriteToolTest) eval(input EvalInput, mut runtime Runtime) !WriteEvalOutput {
	mut eval := input
	defer { drop_owned(eval) }
	if eval.conversation.len == 0 { return error('Conversation must not be empty') }
	eval.conversation[eval.conversation.len - 1].cache = true
	if content := eval.input_content {
		abs_path := input_absolute_path(&eval.input_file_path)
		runtime.insert_file(&test.fs, &abs_path, &content)!
		runtime.run_until_parked()!
	}
	tools := runtime.built_in_tools()!
	mut tool_names := []string{}
	for tool in tools { tool_names << tool.name.clone() }
	environment := runtime.prompt_environment()!
	defer { drop_owned(environment) }
	system_template := SystemPrompt{
		project:         ProjectContext{ worktrees: [WorktreeContext{ root_name: 'root', abs_path: '/path/to/root' }] }
		available_tools: tool_names
		date:            environment.date.clone()
		sandboxing:      false
		is_linux:        environment.is_linux
		is_windows:      environment.is_windows
		shell:           environment.shell.clone()
	}
	defer { drop_owned(system_template) }
	system_prompt := runtime.render_prompt(&system_template)!
	mut messages := [Message{ role: .system, content: [text(system_prompt)], cache: true }]
	for eval.conversation.len > 0 { messages << eval.conversation.pop_left() }
	request := Request{
		messages:         messages
		tools:            tools
		thinking_allowed: true
		thinking_effort:  if effort := test.model_thinking_effort {
			?string(effort.clone())
		} else {
			?string(none)
		}
	}
	mut request_action := ExtractRequest{ test: test, request: request }
	defer { drop_owned(request_action) }
	tool_input := retry_on_rate_limit[WriteFileInput](mut request_action, mut runtime)!
	defer { drop_owned(tool_input) }
	languages := runtime.language_registry(&test.project)!
	defer { drop_owned(languages) }
	context_registry := runtime.context_server_registry(&test.project)!
	defer { drop_owned(context_registry) }
	conversation_thread := runtime.create_thread(ThreadConfiguration{
		project:                 test.project.clone()
		context:                 ProjectContext{}
		context_server_registry: context_registry.clone()
		use_default_templates:   true
		model:                   test.model.clone()
	})!
	defer { drop_owned(conversation_thread) }
	action_log := runtime.action_log(&conversation_thread)!
	defer { drop_owned(action_log) }
	tool := runtime.create_tool(ToolEnvironment{
		project:           test.project.clone()
		thread:            conversation_thread.downgrade()
		action_log:        action_log.clone()
		language_registry: languages.clone()
	})!
	defer { drop_owned(tool) }
	output := runtime.run_tool(tool.clone(), ToolInvocation{ input: tool_input.clone(), test_event_stream: true }) or {
		return error('Tool returned error: ${err.msg()}')
	}
	defer { drop_owned(output) }
	if !output.success { return error('Tool returned error output: ${output.display}') }
	if !paths_equal(&tool_input.path, &eval.input_file_path) {
		return error('Tool path mismatch. Expected ${rust_debug_string(&eval.input_file_path)}, got ${rust_debug_string(&tool_input.path)}')
	}
	if output.new_text != eval.expected_output_content {
		return error('Output content mismatch. Expected ${rust_debug_string(&eval.expected_output_content)}, got ${rust_debug_string(&output.new_text)}')
	}
	return WriteEvalOutput{ tool_input: tool_input.clone(), text_after: output.new_text.clone() }
}

pub fn (test &WriteToolTest) extract_tool_use(request Request, mut runtime Runtime) !WriteFileInput {
	stream := runtime.stream_completion(test.model.clone(), request) or {
		return error('completion error: ${err.msg()}')
	}
	mut owner := StreamOwner{ streams: [stream] }
	defer { drop_owned(owner) }
	mut state := StreamAccumulation{}
	defer { drop_owned(state) }
	for {
		next := owner.streams[0].next() or { return error('completion error: ${err.msg()}') }
		event := next.event or { break }
		parsed := consume_completion_event(event, mut state)!
		if input := parsed.input { return input }
	}
	return error(missing_tool_message(&state.text, &state.stop, &state.parse_errors))
}

struct StreamAccumulation {
mut:
	text         string
	stop         StopDetails
	parse_errors []string
}

struct ParsedCompletion {
	input ?WriteFileInput
}

// A consuming free function gives each event a single owning scope, including
// partial/ignored events, while the outer method owns the native stream.
fn consume_completion_event(event CompletionEvent, mut state StreamAccumulation) !ParsedCompletion {
	defer { drop_owned(event) }
	return inspect_completion_event(&event, mut state)
}

fn inspect_completion_event(event &CompletionEvent, mut state StreamAccumulation) !ParsedCompletion {
	match event {
		ToolUseEvent {
			if event.tool_use.is_input_complete && *event.tool_use.name.get() == 'write_file' {
				input := json2.decode[WriteFileInput](event.tool_use.input_json.clone(), strict: true) or {
					return error('Failed to parse tool input as WriteFileToolInput: ${err.msg()}')
				}
				return ParsedCompletion{ input: input }
			}
		}
		TextEvent {
			if state.text.len < 2_000 { state.text = state.text + event.text }
		}
		StopEvent {
			state.stop.present = true
			state.stop.text = event.reason_debug.clone()
		}
		ToolParseErrorEvent {
			if event.tool_name == 'write_file' {
				state.parse_errors << '${event.json_parse_error}\nRaw input:\n${rust_debug_string(&event.raw_input)}'
			}
		}
		OtherEvent {}
	}
	return ParsedCompletion{}
}

struct StopDetails {
mut:
	present bool
	text    string
}

fn missing_tool_message(streamed_text &string, stop &StopDetails, parse_errors &[]string) string {
	// Rust str::trim uses Unicode whitespace. Keep the stream limit in bytes.
	runes := streamed_text.runes()
	mut start := 0
	mut end := runes.len
	for start < end && utf8.is_space(runes[start]) { start++ }
	for end > start && utf8.is_space(runes[end - 1]) { end-- }
	trimmed := runes[start..end].string()
	mut result := 'Stream ended without a write_file tool use'.to_owned()
	if stop.present { result += '\nStop reason: ${stop.text}' }
	if parse_errors.len > 0 {
		result += '\nTool parse errors:\n'
		for i, parse_error in parse_errors {
			if i > 0 { result += '\n' }
			result += *parse_error
		}
	}
	if trimmed != '' { result += '\nStreamed text:\n${trimmed}' }
	return result
}

pub interface RequestAction[T] {
mut:
	perform(mut Runtime) !T
}

struct ExtractRequest['a] {
	test    &'a WriteToolTest
	request Request
}

fn (mut action ExtractRequest) perform(mut runtime Runtime) !WriteFileInput {
	return action.test.extract_tool_use(action.request.clone(), mut runtime)
}

pub fn retry_on_rate_limit[T](mut request RequestAction[T], mut runtime Runtime) !T {
	mut completed_attempts := 0
	for {
		completed_attempts++
		response := request.perform(mut runtime) or {
			if completed_attempts >= 20 { return err }
			if delay := runtime.completion_retry_delay(err, completed_attempts) {
				runtime.log_retry(completed_attempts, delay)
				runtime.wait_retry(delay)!
				continue
			}
			return err
		}
		return response
	}
	return error('Unreachable retry loop exit')
}

fn evaluate_once(input EvalInput, mut runtime Runtime) !WriteEvalOutput {
	test := new_test(mut runtime)!
	return test.eval(input, mut runtime)
}

pub fn run_eval(input EvalInput, mut runtime Runtime) !EvalOutcome {
	output := evaluate_once(input, mut runtime) or {
		runtime.run_until_parked()!
		return runtime.complete_eval(EvalOutcome{ kind: .failed, display: err.msg() })
	}
	runtime.run_until_parked()!
	return runtime.complete_eval(EvalOutcome{ kind: .passed, display: output.str() })
}

pub fn message(role Role, content []MessageContent) Message {
	return Message{ role: role, content: content, cache: false }
}

pub fn text(value string) MessageContent { return TextContent{ value: value } }

pub fn tool_use[T](id string, name string, input T) MessageContent {
	return ToolUse{
		id:                arc.new[string](id)
		name:              arc.new[string](name)
		raw_input:         json2.encode(input, prettify: true, indent_string: '  ')
		input_json:        json2.encode(input)
		is_input_complete: true
	}
}

pub fn tool_result(id string, name string, result string) MessageContent {
	return ToolResult{
		tool_use_id: arc.new[string](id)
		tool_name:   arc.new[string](name)
		is_error:    false
		content:     [arc.new[string](result)]
	}
}

fn rust_debug_string(value &string) string {
	mut out := '"'
	for character in value.runes() {
		match character {
			`"` { out += '\\"' }
			`\\` { out += '\\\\' }
			`\n` { out += '\\n' }
			`\r` { out += '\\r' }
			`\t` { out += '\\t' }
			0 { out += '\\0' }
			else {
				if character < 32 || character == 127 {
					out += '\\u{${u32(character):x}}'
				} else {
					out += character.str()
				}
			}
		}
	}
	return out + '"'
}
