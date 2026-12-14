module writefileeval

import sync.arc
import json2

fn release_test_native(id u64) {
	assert id > 0
}

fn native() NativeHandle { return NativeHandle{ id: 1, release: release_test_native } }

struct StreamStatus {
mut:
	calls int
}

struct TestStream implements Drop {
mut:
	events    []CompletionEvent
	end_error string
	status    arc.Arc[StreamStatus]
	liveness  arc.Arc[string]
}

fn (mut stream TestStream) next() !NextEvent {
	unsafe {
		mut state := stream.status.get()
		state.calls++
	}
	if stream.events.len > 0 { return NextEvent{ event: stream.events.pop_left() } }
	if stream.end_error != '' { return error(stream.end_error.clone()) }
	return NextEvent{}
}

fn (mut stream TestStream) drop() {
	for stream.events.len > 0 { drop_owned(stream.events.pop()) }
	unsafe {
		stream.events.free()
		stream.end_error.free()
	}
	stream.status.drop()
	stream.liveness.drop()
}

struct TestRuntime {
mut:
	order               []string
	steps               []InitializationStep
	requests            []Request
	prompts             []SystemPrompt
	files               map[string]string
	event_batches       [][]CompletionEvent
	stream_failures     []string
	stream_end_error    string
	stream_statuses     []arc.Arc[StreamStatus]
	stream_weaks        []arc.Weak[string]
	fs_weaks            []arc.Weak[FakeFs]
	project_weaks       []arc.Weak[Project]
	model_weaks         []arc.Weak[Model]
	thread_weaks        []arc.Weak[ThreadState]
	tool_weaks          []arc.Weak[NativeTool]
	auth_count          int
	auth_wait_count     int
	first_auth_fails    bool
	selected_auth_fails bool
	model_setting       ?string
	output_success      bool   = true
	output_content      string = 'written'
	tool_error          string
	output_display      string = 'edit failed'
	park_count          int
	delays              []i64
	retry_attempts      []int
	classifications     int
	completed           []EvalOutcome
}

fn (mut host TestRuntime) allow_parking() ! { host.order << 'allow_parking' }

fn (mut host TestRuntime) create_fs() !arc.Arc[FakeFs] {
	host.order << 'create_fs'
	fs := arc.new[FakeFs](FakeFs{ handle: native() })
	host.fs_weaks << fs.downgrade()
	return fs
}

fn (mut host TestRuntime) initialize(step InitializationStep, fs &arc.Arc[FakeFs], settings &SaveSettings, user_agent &string) ! {
	assert fs.get().handle.id == 1
	assert !settings.ensure_final_newline_on_save && !settings.format_on_save
	assert *user_agent == 'agent tests'
	host.steps << step
	host.order << step.str()
}

fn (mut host TestRuntime) insert_tree(fs &arc.Arc[FakeFs], root &string) ! {
	assert fs.get().handle.id == 1
	assert *root == '/root'
	host.order << 'tree'
}

fn (mut host TestRuntime) create_project(fs arc.Arc[FakeFs], roots []string) !arc.Arc[Project] {
	assert roots == ['/root']
	host.order << 'project'
	project := arc.new[Project](Project{ handle: native(), fs: fs })
	host.project_weaks << project.downgrade()
	return project
}

fn (mut host TestRuntime) agent_model_env() ?string {
	return if value := host.model_setting { value.clone() } else { none }
}

fn (mut host TestRuntime) providers() ![]string { return ['anthropic', 'unused'] }

fn (mut host TestRuntime) begin_authentication(provider &string) !Authentication {
	host.auth_count++
	host.order << 'start:${*provider}'
	return Authentication{ handle: NativeHandle{ id: u64(host.auth_count), release: release_test_native } }
}

fn (mut host TestRuntime) wait_authentication(task &Authentication) ! {
	host.auth_wait_count++
	host.order << 'wait:${task.handle.id}'
	if (host.first_auth_fails && task.handle.id == 1) || (host.selected_auth_fails && task.handle.id == 3) {
		return error('authentication failed')
	}
}

fn (mut host TestRuntime) provided_models(provider &string) ![]arc.Arc[Model] {
	assert *provider == 'anthropic'
	model := arc.new[Model](Model{ handle: native(), provider: 'anthropic', id: 'claude-sonnet-4-6-latest', default_effort: 'high' })
	host.model_weaks << model.downgrade()
	return [
		arc.new[Model](Model{ handle: native(), provider: 'anthropic', id: 'other' }),
		model,
	]
}

fn (mut host TestRuntime) insert_file(fs &arc.Arc[FakeFs], path &string, content &string) ! {
	assert fs.get().handle.id == 1
	host.files[path.clone()] = content.clone()
}

fn (mut host TestRuntime) run_until_parked() ! { host.park_count++ }

fn (mut host TestRuntime) built_in_tools() ![]ToolDefinition {
	return [ToolDefinition{ name: 'write_file' }, ToolDefinition{ name: 'read_file' }]
}

fn (mut host TestRuntime) prompt_environment() !PromptEnvironment {
	return PromptEnvironment{ date: '2026-12-07', is_linux: true, shell: 'bash' }
}

fn (mut host TestRuntime) render_prompt(prompt &SystemPrompt) !string {
	host.prompts << prompt.clone()
	return 'system instructions'.to_owned()
}

fn (mut host TestRuntime) stream_completion(model arc.Arc[Model], request Request) !CompletionStream {
	defer { drop_owned(model) }
	assert model.get().id == 'claude-sonnet-4-6-latest'
	host.requests << request
	if host.stream_failures.len > 0 {
		failure := host.stream_failures.pop_left()
		if failure != '' { return error(failure) }
	}
	status := arc.new[StreamStatus](StreamStatus{})
	host.stream_statuses << status.clone()
	liveness := arc.new[string]('stream'.to_owned())
	host.stream_weaks << liveness.downgrade()
	events := if host.event_batches.len > 0 {
		host.event_batches.pop_left()
	} else {
		[]CompletionEvent{}
	}
	return TestStream{ events: events, end_error: host.stream_end_error.clone(), status: status, liveness: liveness }
}

fn (mut host TestRuntime) language_registry(project &arc.Arc[Project]) !arc.Arc[LanguageRegistry] {
	assert project.get().handle.id == 1
	return arc.new[LanguageRegistry](LanguageRegistry{ handle: native() })
}

fn (mut host TestRuntime) context_server_registry(project &arc.Arc[Project]) !arc.Arc[ContextServerRegistry] {
	assert project.get().handle.id == 1
	return arc.new[ContextServerRegistry](ContextServerRegistry{ handle: native() })
}

fn (mut host TestRuntime) create_thread(configuration ThreadConfiguration) !arc.Arc[ThreadState] {
	assert configuration.context.worktrees.len == 0
	assert configuration.use_default_templates
	state := arc.new[ThreadState](ThreadState{ handle: native(), configuration: configuration })
	host.thread_weaks << state.downgrade()
	return state
}

fn (mut host TestRuntime) action_log(state &arc.Arc[ThreadState]) !arc.Arc[ActionLog] {
	assert state.get().handle.id == 1
	return arc.new[ActionLog](ActionLog{ handle: native() })
}

fn (mut host TestRuntime) create_tool(environment ToolEnvironment) !arc.Arc[NativeTool] {
	tool := arc.new[NativeTool](NativeTool{ handle: native(), environment: environment })
	host.tool_weaks << tool.downgrade()
	return tool
}

fn (mut host TestRuntime) run_tool(tool arc.Arc[NativeTool], invocation ToolInvocation) !ToolOutput {
	defer { drop_owned(tool) }
	defer { drop_owned(invocation) }
	assert tool.get().handle.id == 1
	assert invocation.test_event_stream
	if host.tool_error != '' { return error(host.tool_error.clone()) }
	return ToolOutput{ success: host.output_success, new_text: host.output_content.clone(), display: host.output_display.clone() }
}

fn (mut host TestRuntime) completion_retry_delay(failure IError, attempt int) ?i64 {
	host.classifications++
	if failure.msg().contains('rate limit') { return i64(attempt * 10) }
	return none
}

fn (mut host TestRuntime) wait_retry(delay i64) ! { host.delays << delay }

fn (mut host TestRuntime) log_retry(attempt int, delay i64) {
	host.retry_attempts << attempt
	assert delay == attempt * 10
}

fn (mut host TestRuntime) complete_eval(outcome EvalOutcome) !EvalOutcome {
	host.completed << outcome.clone()
	return outcome
}

fn complete_tool(path string, content string) CompletionEvent {
	return ToolUseEvent{
		tool_use: ToolUse{
			id:                arc.new[string]('call')
			name:              arc.new[string]('write_file')
			raw_input:         ''
			input_json:        json2.encode(WriteFileInput{ path: path, content: content })
			is_input_complete: true
		}
	}
}

fn test_initialization_authentication_order_and_release() {
	mut host := TestRuntime{ first_auth_fails: true }
	{
		test := new_test(mut host) or { panic(err) }
		assert host.steps == [InitializationStep.set_global_fs, .test_settings_store,
			.update_user_settings, .gpui_tokio, .http_client, .production_client, .user_store,
			.language_model, .refresh_llm_token_listener, .language_models]
		assert host.order[14..] == ['start:anthropic', 'start:unused', 'wait:1', 'wait:2',
			'start:anthropic', 'wait:3']
		assert test.model.get().id == 'claude-sonnet-4-6-latest'
		assert test.model_thinking_effort or { '' } == 'high'
		assert host.auth_count == 3 && host.auth_wait_count == 3
	}
	assert host.fs_weaks[0].upgrade() == none
	assert host.project_weaks[0].upgrade() == none
	assert host.model_weaks[0].upgrade() == none
	mut denied := TestRuntime{ selected_auth_fails: true }
	if _ := new_test(mut denied) {
		assert false
	} else {
		assert err.msg() == 'authentication failed'
	}
}

fn test_complete_eval_request_context_and_native_weak_release() {
	mut host := TestRuntime{ event_batches: [[complete_tool('root/a', 'written')]] }
	input := new_input([message(.user, [text('write a'.to_owned())])], 'root/a'.to_owned(), 'old'.to_owned(), 'written'.to_owned())
	outcome := run_eval(input, mut host) or { panic(err) }
	assert outcome.kind == .passed
	assert outcome.display.contains('Text After:\nwritten\n')
	assert host.files['/root/a'] == 'old'
	assert host.park_count == 2
	assert host.requests.len == 1
	request := host.requests[0].clone()
	assert request.thinking_allowed && request.thinking_effort or { '' } == 'high'
	assert request.messages.len == 2
	assert request.messages[0].role == .system && request.messages[0].cache
	assert request.messages[1].role == .user && request.messages[1].cache
	prompt := host.prompts[0].clone()
	assert prompt.available_tools == ['write_file', 'read_file']
	assert prompt.project.worktrees[0].abs_path == '/path/to/root'
	assert prompt.date == '2026-12-07' && prompt.shell == 'bash'
	assert !prompt.sandboxing && prompt.is_linux && !prompt.is_windows
	assert prompt.model_name == none && prompt.user_agents_md == none
	assert host.thread_weaks[0].upgrade() == none
	assert host.tool_weaks[0].upgrade() == none
	assert host.stream_weaks[0].upgrade() == none
	assert host.model_weaks[0].upgrade() == none
}

fn test_stream_stops_immediately_and_releases_unread_events() {
	tool_name := arc.new[string]('write_file'.to_owned())
	name_weak := tool_name.downgrade()
	successful := CompletionEvent(ToolUseEvent{
		tool_use: ToolUse{
			id:                arc.new[string]('id')
			name:              tool_name
			input_json:        '{"path":"root/a","content":"written"}'
			is_input_complete: true
		}
	})
	mut host := TestRuntime{
		event_batches:    [[CompletionEvent(TextEvent{ text: 'thinking' }), successful,
			complete_tool('unread', 'other')]]
		stream_end_error: 'unread failure'
	}
	test := new_test(mut host) or { panic(err) }
	decoded_input := test.extract_tool_use(Request{}, mut host) or { panic(err) }
	assert decoded_input.path == 'root/a' && decoded_input.content == 'written'
	assert host.stream_statuses[0].get().calls == 2
	assert host.stream_weaks[0].upgrade() == none
	assert name_weak.upgrade() == none
	mut invalid := TestRuntime{
		event_batches: [[CompletionEvent(ToolUseEvent{
			tool_use: ToolUse{
				id:                arc.new[string]('id')
				name:              arc.new[string]('write_file')
				input_json:        '{"path":"root/a"}'
				is_input_complete: true
			}
		})]]
	}
	if _ := test.extract_tool_use(Request{}, mut invalid) {
		assert false
	} else {
		assert err.msg().starts_with('Failed to parse tool input as WriteFileToolInput:')
	}
	assert invalid.stream_weaks[0].upgrade() == none
}

fn test_exhaustion_diagnostics_and_full_text_chunk_threshold() {
	mut host := TestRuntime{
		event_batches: [[
			CompletionEvent(ToolUseEvent{ tool_use: ToolUse{ id: arc.new[string]('id'), name: arc.new[string]('write_file'), input_json: '{', is_input_complete: false } }),
			CompletionEvent(ToolParseErrorEvent{ tool_name: 'other', raw_input: 'ignored', json_parse_error: 'ignored' }),
			CompletionEvent(ToolParseErrorEvent{ tool_name: 'write_file', raw_input: 'bad\njson', json_parse_error: 'invalid json' }),
			CompletionEvent(TextEvent{ text: '  useful answer  ' }),
			CompletionEvent(StopEvent{ reason_debug: 'MaxTokens' }),
		]]
	}
	test := new_test(mut host) or { panic(err) }
	if _ := test.extract_tool_use(Request{}, mut host) {
		assert false
	} else {
		assert err.msg() == 'Stream ended without a write_file tool use\nStop reason: MaxTokens\nTool parse errors:\ninvalid json\nRaw input:\n"bad\\njson"\nStreamed text:\nuseful answer'
	}
	assert host.stream_weaks[0].upgrade() == none
	mut threshold := TestRuntime{
		event_batches: [[CompletionEvent(TextEvent{ text: 'x'.repeat(1_999) }),
			CompletionEvent(TextEvent{ text: 'XYZ' }),
			CompletionEvent(TextEvent{ text: 'not included' })]]
	}
	if _ := test.extract_tool_use(Request{}, mut threshold) {
		assert false
	} else {
		assert err.msg().ends_with('xXYZ')
		assert !err.msg().contains('not included')
	}
	mut failed := TestRuntime{ stream_end_error: 'disconnected' }
	if _ := test.extract_tool_use(Request{}, mut failed) {
		assert false
	} else {
		assert err.msg() == 'completion error: disconnected'
	}
	assert failed.stream_weaks[0].upgrade() == none
}

struct ScriptRequest {
	fail_until int
	fatal      bool
mut:
	calls int
}

fn (mut request ScriptRequest) perform(mut runtime Runtime) !int {
	_ = runtime
	request.calls++
	if request.calls <= request.fail_until {
		return error(if request.fatal { 'invalid request' } else { 'rate limit' })
	}
	return 42
}

fn test_retry_count_classification_and_terminal_attempt() {
	mut host := TestRuntime{}
	mut retry := ScriptRequest{ fail_until: 2 }
	assert retry_on_rate_limit[int](mut retry, mut host) or { panic(err) } == 42
	assert retry.calls == 3
	assert host.delays == [i64(10), 20] && host.retry_attempts == [1, 2]
	mut limited := TestRuntime{}
	mut exhausted := ScriptRequest{ fail_until: 100 }
	if _ := retry_on_rate_limit[int](mut exhausted, mut limited) {
		assert false
	} else {
		assert err.msg() == 'rate limit'
	}
	assert exhausted.calls == 20
	assert limited.classifications == 19 && limited.delays.len == 19
	mut fatal_host := TestRuntime{}
	mut fatal := ScriptRequest{ fail_until: 100, fatal: true }
	if _ := retry_on_rate_limit[int](mut fatal, mut fatal_host) {
		assert false
	} else {
		assert err.msg() == 'invalid request'
	}
	assert fatal.calls == 1 && fatal_host.delays.len == 0
}

struct FailureCase {
	success    bool = true
	tool_error string
	path       string = 'root/a'
	content    string = 'written'
	prefix     string
}

fn test_eval_output_failures_and_empty_conversation() {
	for failure in [
		FailureCase{ tool_error: 'native denied', prefix: 'Tool returned error: native denied' },
		FailureCase{ success: false, prefix: 'Tool returned error output: edit failed' },
		FailureCase{ path: 'root/b', prefix: 'Tool path mismatch. Expected "root/a", got "root/b"' },
		FailureCase{ content: 'different', prefix: 'Output content mismatch. Expected "written", got "different"' },
	] {
		mut host := TestRuntime{
			event_batches:  [[complete_tool(failure.path.clone(), 'written')]]
			output_success: failure.success
			output_content: failure.content.clone()
			tool_error:     failure.tool_error.clone()
		}
		input := new_input([message(.user, [text('write')])], 'root/a', none, 'written')
		outcome := run_eval(input, mut host) or { panic(err) }
		assert outcome.kind == .failed && outcome.display == failure.prefix
		assert host.park_count == 1
		assert host.tool_weaks[0].upgrade() == none && host.thread_weaks[0].upgrade() == none
	}
	mut empty := TestRuntime{}
	outcome := run_eval(new_input([], 'root/a', none, ''), mut empty) or { panic(err) }
	assert outcome.display == 'Conversation must not be empty'
	assert empty.requests.len == 0 && empty.park_count == 1
}

fn test_eval_retries_cloned_request_and_path_boundaries() {
	mut host := TestRuntime{ stream_failures: ['rate limit', ''], event_batches: [[complete_tool('root/a', 'written')]] }
	outcome := run_eval(new_input([message(.user, [text('write')])], 'root/a', none, 'written'), mut host) or { panic(err) }
	assert outcome.kind == .passed
	assert host.requests.len == 2
	assert host.requests[0].messages[1].cache && host.requests[1].messages[1].cache
	assert host.delays == [i64(10)]
	for pair in [['root/a', '/root/a'], ['root2/a', '/root/root2/a'], ['root', '/root'],
		['/tmp/a', '/tmp/a'], ['a', '/root/a']] {
		assert input_absolute_path(&pair[0]) == pair[1]
	}
	normalized_path := 'root//./a'
	ordinary_path := 'root/a'
	assert input_absolute_path(&normalized_path) == '/root/a'
	assert paths_equal(&normalized_path, &ordinary_path)
	initial_dot := './root/a'
	assert !paths_equal(&initial_dot, &ordinary_path)
	valid := 'anthropic/nested/model'
	selected := parse_selected_model(&valid) or { panic(err) }
	assert selected.provider == 'anthropic' && selected.model == 'nested/model'
	invalid := 'missing_separator'
	if _ := parse_selected_model(&invalid) {
		assert false
	} else {
		assert err.msg().contains('Invalid selected model')
	}
}

fn test_message_helpers_owned_json_and_output_format() {
	plain := message(.assistant, [text('hello'.to_owned())])
	assert plain.role == .assistant && !plain.cache && plain.reasoning_details == none
	call := tool_use('id'.to_owned(), 'write_file'.to_owned(), WriteFileInput{ path: 'root/a', content: 'line\n' })
	if call is ToolUse {
		assert *call.id.get() == 'id' && *call.name.get() == 'write_file'
		assert call.is_input_complete && call.thought_signature == none
		parsed := json2.decode[WriteFileInput](call.input_json) or { panic(err) }
		assert parsed.content == 'line\n'
		assert call.raw_input.contains('\n')
	} else {
		assert false
	}
	result := tool_result('id', 'write_file', 'done')
	if result is ToolResult {
		assert !result.is_error && result.output == none
		assert *result.content[0].get() == 'done'
	} else {
		assert false
	}
	out := WriteEvalOutput{ tool_input: WriteFileInput{ path: 'root/a', content: 'line\n' }, text_after: 'line\n' }
	assert out.str() == 'Tool Input:\nWriteFileToolInput {\n    path: "root/a",\n    content: "line\\n",\n}\nText After:\nline\n\n'
}

fn test_write_tool_rejects_non_string_fields_before_reading_next_event() {
	for raw in ['{"path":42,"content":"ok"}', '{"path":"root/a","content":false}',
		'{"path":"root/a","content":null}'] {
		event := CompletionEvent(ToolUseEvent{ tool_use: ToolUse{
			id: arc.new[string]('id')
			name: arc.new[string]('write_file')
			input_json: raw.clone()
			is_input_complete: true
		} })
		mut host := TestRuntime{ event_batches: [[event, complete_tool('unread', 'other')]] }
		test := new_test(mut host) or { panic(err) }
		if _ := test.extract_tool_use(Request{}, mut host) {
			assert false, raw
		} else {
			assert err.msg().starts_with('Failed to parse tool input as WriteFileToolInput')
		}
		assert host.stream_statuses[0].get().calls == 1
		assert host.stream_weaks[0].upgrade() == none
	}
}

fn test_missing_tool_diagnostics_trim_unicode_whitespace() {
	stop := StopDetails{}
	errors := []string{}
	blank := '\u00a0\u2003\u3000'
	answer := '\u2003first\u00a0second\u3000'
	base := 'Stream ended without a write_file tool use'
	assert missing_tool_message(&blank, &stop, &errors) == base
	assert missing_tool_message(&answer, &stop, &errors) == base + '\nStreamed text:\nfirst\u00a0second'
}
