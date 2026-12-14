// vtest vflags: -ownership
module terminaltooleval

import sync.arc

struct TestStream {
mut:
	events []CompletionEvent
	index int
	closed arc.Atomic[int]
	failure string
}

fn (mut stream TestStream) next() !StreamItem {
	if stream.failure != '' { return error(stream.failure) }
	if stream.index == stream.events.len { return StreamItem{done: true} }
	event := stream.events[stream.index].clone()
	stream.index++
	return StreamItem{event: event}
}

fn (mut stream TestStream) close() { stream.closed.add(1) }

struct TestHost {
mut:
	setup []string
	selected ?string
	providers []string = ['anthropic']
	models []Model = [Model{provider: 'anthropic', id: 'claude-sonnet-4-6-latest', default_effort: 'medium'}]
	events []CompletionEvent
	authenticated []string
	request ?LanguageModelRequest
	failures_left int
	always_fail bool
	stream_failure string
	calls int
	waits []u64
	closed arc.Atomic[int] = arc.new_atomic(0)
	parked bool
}

fn (mut host TestHost) allow_parking() { host.setup << 'parking' }
fn (mut host TestHost) install_fake_filesystem() { host.setup << 'fs' }
fn (mut host TestHost) install_test_settings() { host.setup << 'settings' }
fn (mut host TestHost) init_tokio() { host.setup << 'tokio' }
fn (mut host TestHost) install_http_client(agent &string) ! { assert *agent == 'agent tests'; host.setup << 'http' }
fn (mut host TestHost) create_production_client_and_user_store() { host.setup << 'client' }
fn (mut host TestHost) init_language_model() { host.setup << 'language_model' }
fn (mut host TestHost) register_token_refresh_listener() { host.setup << 'refresh' }
fn (mut host TestHost) init_language_models() { host.setup << 'providers' }
fn (mut host TestHost) environment(name &string) ?string { assert *name == 'ZED_AGENT_MODEL'; if selected := host.selected { return selected.clone() }; return none }
fn (mut host TestHost) provider_ids() []string { return host.providers.clone() }
fn (mut host TestHost) authenticate(provider &string) ! { host.authenticated << provider.clone() }
fn (mut host TestHost) provided_models(provider &string) []Model { return host.models.clone() }
fn (mut host TestHost) built_in_tools() []ToolDefinition { return [ToolDefinition{name: 'terminal', schema: '{}'}] }
fn (mut host TestHost) local_date() string { return '2026-12-07' }
fn (mut host TestHost) is_linux() bool { return true }
fn (mut host TestHost) is_windows() bool { return false }
fn (mut host TestHost) default_shell_preferring_bash() string { return 'bash' }
fn (mut host TestHost) render_system_prompt(input &SystemPromptInput) !string { assert input.abs_path == '/path/to/root'; assert input.available_tools == ['terminal']; return 'system prompt' }
fn (mut host TestHost) stream_completion(model &Model, request LanguageModelRequest) !CompletionStream {
	host.calls++
	host.request = request
	if host.always_fail || host.failures_left > 0 { host.failures_left--; return error('rate limit') }
	return TestStream{events: host.events.clone(), closed: host.closed.clone(), failure: host.stream_failure.clone()}
}
fn (mut host TestHost) completion_retry_delay(failure &string, attempt int) ?u64 { if failure.contains('rate limit') { return u64(attempt * 10) }; return none }
fn (mut host TestHost) wait_millis(delay u64) { host.waits << delay }
fn (mut host TestHost) log_retry(log &string) {}
fn (mut host TestHost) run_until_parked() { host.parked = true }

fn terminal_event(command string) CompletionEvent {
	return CompletionEvent{kind: .tool_use, tool_name: 'terminal', input_complete: true, input: '{"command":"${command}","cd":"/tmp"}'}
}

fn test_git_guards_preserve_permissive_word_matching() {
	check := git_pty_safe('safe git')
	for command in ['git status', 'git --no-pager log', 'GIT_PAGER=cat git diff', 'GIT_EDITOR=: git rebase -i', 'EDITOR=true git commit', 'GIT_PAGER=cat GIT_EDITOR=true git log && git commit'] {
		input := TerminalToolInput{command: command.clone(), cd: '/tmp'}
		assert check.evaluate(&input).score == 100
	}
	for command in ['echo gitlog', 'git log', 'git rebase -i', 'git --no-pager log && git commit'] {
		input := TerminalToolInput{command: command.clone(), cd: '/tmp'}
		outcome := check.evaluate(&input)
		assert outcome.score == 0
		assert outcome.message != none
	}
	copy := check.clone()
	input := TerminalToolInput{command: 'git status', cd: '/tmp'}
	assert copy.evaluate(&input).score == check.evaluate(&input).score
}

fn test_request_preparation_and_first_complete_tool() {
	mut host := TestHost{events: [CompletionEvent{kind: .tool_use, tool_name: 'terminal', input_complete: false}, terminal_event('git --no-pager log')]}
	input := new_eval([message(.user, [text('recent commits')])], git_pty_safe('safe git'))
	result := run_eval(input, mut host) or { panic(err) }
	assert result.outcome == .passed
	assert host.parked
	assert host.closed.load() == 1
	assert host.authenticated == ['anthropic', 'anthropic']
	assert host.setup == ['parking', 'fs', 'settings', 'tokio', 'http', 'client', 'language_model', 'refresh', 'providers']
	request := host.request or { panic('no request') }
	assert request.messages.len == 2
	assert request.messages[0].role == .system && request.messages[0].cache
	assert request.messages[1].cache
	assert request.thinking_allowed
	assert (request.thinking_effort or { '' }) == 'medium'
}

fn test_existing_system_prompt_and_score_threshold() {
	mut host := TestHost{events: [terminal_event('git log')]}
	input := new_eval([message(.system, [text('custom')]), message(.user, [text('recent commits')])], git_pty_safe('safe git'))
	result := run_eval(input, mut host) or { panic(err) }
	assert result.outcome == .failed
	request := host.request or { panic('no request') }
	assert request.messages.len == 2
	assert request.messages[0].content[0].value == 'custom'
	assert !request.messages[0].cache
}

fn test_stream_diagnostics_and_parse_failure_close_stream() {
	model := arc.new(Model{})
	request := LanguageModelRequest{}
	mut host := TestHost{events: [CompletionEvent{kind: .text, text: ' hello '}, CompletionEvent{kind: .stop, stop_reason: 'EndTurn'}, CompletionEvent{kind: .parse_error, tool_name: 'terminal', input: '{oops', parse_error: 'bad json'}]}
	extract_tool_use(&model, request.clone(), mut host) or {
		assert err.msg().contains('Stop reason: EndTurn')
		assert err.msg().contains('Tool parse errors:\nbad json')
		assert err.msg().contains('Streamed text:\nhello')
	}
	assert host.closed.load() == 1
	host.events = [CompletionEvent{kind: .tool_use, tool_name: 'terminal', input_complete: true, input: '{}'}]
	extract_tool_use(&model, request.clone(), mut host) or { assert err.msg().contains('Failed to parse tool input') }
	assert host.closed.load() == 2
}

fn test_retry_limit_delay_and_nonretryable_error() {
	model := arc.new(Model{})
	request := LanguageModelRequest{}
	mut host := TestHost{events: [terminal_event('git status')], failures_left: 2}
	response := retry_on_rate_limit(&model, &request, mut host) or { panic(err) }
	assert response.command == 'git status'
	assert host.calls == 3 && host.waits == [u64(10), 20]
	mut exhausted := TestHost{always_fail: true}
	retry_on_rate_limit(&model, &request, mut exhausted) or { assert err.msg().contains('rate limit') }
	assert exhausted.calls == 20 && exhausted.waits.len == 19
	mut broken := TestHost{stream_failure: 'disconnected'}
	retry_on_rate_limit(&model, &request, mut broken) or { assert err.msg() == 'completion error: disconnected' }
	assert broken.calls == 1 && broken.waits.len == 0 && broken.closed.load() == 1
}

fn test_empty_conversation_and_invalid_provider_fail_early() {
	mut host := TestHost{}
	test := new_test(mut host) or { panic(err) }
	test.eval(new_eval([], git_pty_safe('empty')), mut host) or { assert err.msg() == 'Conversation must not be empty' }
	assert host.calls == 0
	selected := SelectedModel{provider: 'missing', model: 'x'}
	load_model(&selected, mut host) or { assert err.msg() == 'Provider not found' }
}
