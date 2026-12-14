// vtest vflags: -ownership
module evalcli

import modules.project.lsplogstore as native
import x.json2

fn release_native(_ u64) {}

fn entity(id u64) native.Entity { return native.new_entity(id, release_native) }

fn fixture_model(provider string, id string, thinking bool) Model {
	return Model{ provider: provider, id: id, supports_thinking: thinking, native_owner: entity(1000) }
}

struct TestHost {
mut:
	environment         map[string]string
	files               map[string]string
	input               string = 'task'
	settings            []string
	models              []Model
	provider_list       []Provider
	default_models      []Model
	clock               i64
	counter             u64 = 10
	timers              map[u64]i64
	kinds               map[u64]string
	calls               []string
	printed             []string
	newline_flags       []bool
	flags               []string
	staff               bool
	exit_codes          []int
	termination         []Termination
	printenv_count      int
	send_ready          bool = true
	send_error          string
	stop_kind           StopKind
	stop_error          ?string
	stop_debug          string = 'EndTurn'
	has_thread          bool   = true
	local_worktree      bool   = true
	cancel_error        string
	worktree_error      string
	settings_error      string
	write_error         string
	serialization_error string
	db_messages         []DbMessage
	usage               TokenUsage
	fallback            ?TokenUsage
	db_calls            int
	entry_values        []ThreadEntry
	handlers            []ThreadEventHandler
}

fn (mut host TestHost) next(kind string) native.Entity {
	host.counter++
	host.kinds[host.counter] = kind
	return entity(host.counter)
}

fn (mut host TestHost) print_env() { host.printenv_count++ }

fn (mut host TestHost) init_logger() { host.calls << 'logger' }

fn (mut host TestHost) install_signal_handler(value Termination) ! { host.termination << value }

fn (mut host TestHost) read_stdin() !string { return host.input.clone() }

fn (mut host TestHost) read_file(path &string) !string {
	return (host.files[*path] or { return error('missing file') }).clone()
}

fn (mut host TestHost) canonicalize(path &string) !string {
	if *path == '.' { return '/repo' }
	return path.clone()
}

fn (mut host TestHost) create_dir_all(path &string) ! { host.calls << 'mkdir:${*path}' }

fn (mut host TestHost) write_file(path &string, value &string) ! {
	if host.write_error.len > 0 { return error(host.write_error.clone()) }
	host.files[*path] = value.clone()
}

fn (mut host TestHost) env(name &string) ?string {
	if value := host.environment[*name] { return value.clone() }
	return none
}

fn (mut host TestHost) headless_init() native.Entity {
	host.calls << 'init'
	return host.next('app')
}

fn (mut host TestHost) set_staff(value bool) { host.staff = value }

fn (mut host TestHost) update_flags(staff bool, flags []string) {
	host.staff = staff
	host.flags = flags
}

fn (mut host TestHost) set_user_settings(settings &string) ! {
	if host.settings_error.len > 0 { return error(host.settings_error.clone()) }
	host.settings << settings.clone()
	host.calls << 'settings'
}

fn (mut host TestHost) providers() []Provider { return host.provider_list.clone() }

fn (mut host TestHost) available_models() []Model {
	mut result := []Model{}
	for i in 0 .. host.models.len { result << host.models[i].clone() }
	return result
}

fn (mut host TestHost) start_authentication(provider_id &string) native.Entity {
	host.calls << 'auth:${*provider_id}'
	return host.next('auth')
}

fn (mut host TestHost) poll_authentication(_ &native.Entity) PollState { return .ready }

fn (mut host TestHost) set_default_model(value Model) { host.default_models << value }

fn (mut host TestHost) now_ms() i64 { return host.clock }

fn (mut host TestHost) now_ns() i64 { return host.clock * 1_000_000 }

fn (mut host TestHost) start_timer(milliseconds u64) native.Entity {
	result := host.next('timer')
	host.timers[result.id()] = host.clock + i64(milliseconds)
	return result
}

fn (mut host TestHost) start_timeout(seconds u64) native.Entity {
	return host.start_timer(seconds * 1000)
}

fn (mut host TestHost) poll_timer(timer &native.Entity) PollState {
	return if host.clock >= host.timers[timer.id()] { .ready } else { .pending }
}

fn (mut host TestHost) create_project(_ &native.Entity, trust bool) native.Entity {
	assert !trust
	return host.next('project')
}

fn (mut host TestHost) create_worktree(_ &native.Entity, path &string, visible bool) native.Entity {
	assert visible
	host.calls << 'worktree:${*path}'
	return host.next('worktree')
}

fn (mut host TestHost) poll_native(task &native.Entity) NativePoll {
	kind := host.kinds[task.id()]
	if kind == 'worktree' {
		if host.worktree_error.len > 0 {
			return NativePoll{ state: .ready, error_message: host.worktree_error.clone() }
		}
		return NativePoll{ state: .ready, values: [host.next('worktree_value')] }
	}
	if kind == 'session' { return NativePoll{ state: .ready, values: [host.next('acp_thread')] } }
	if kind == 'cancel' {
		return NativePoll{ state: .ready, error_message: host.cancel_error.clone() }
	}
	return NativePoll{ state: .ready }
}

fn (mut host TestHost) is_local_worktree(_ &native.Entity) bool { return host.local_worktree }

fn (mut host TestHost) scan_complete(_ &native.Entity) native.Entity { return host.next('scan') }

fn (mut host TestHost) create_agent(_ &native.Entity) native.Entity { return host.next('agent') }

fn (mut host TestHost) create_connection(_ &native.Entity) native.Entity {
	return host.next('connection')
}

fn (mut host TestHost) new_session(_ &native.Entity, _ &native.Entity, _ &string) native.Entity {
	return host.next('session')
}

fn (mut host TestHost) subscribe_thread(_ &native.Entity, handler ThreadEventHandler) native.Entity {
	host.handlers << handler
	return host.next('subscription')
}

fn (mut host TestHost) send_and_wait(_ &native.Entity, _ &native.Entity, instruction string) native.Entity {
	host.calls << 'send:${instruction}'
	return host.next('send')
}

fn (mut host TestHost) poll_send(_ &native.Entity) SendPoll {
	stop_error := if value := host.stop_error { ?string(value.clone()) } else { none }
	return SendPoll{ state: if host.send_ready { .ready } else { .pending }, error_message: host.send_error.clone(), stop_kind: host.stop_kind, stop_error: stop_error, stop_debug: host.stop_debug.clone() }
}

fn (mut host TestHost) cancel_thread(_ &native.Entity) native.Entity {
	host.calls << 'cancel'
	return host.next('cancel')
}

fn (mut host TestHost) thread_for_session(_ &native.Entity, _ &native.Entity) ?native.Entity {
	if !host.has_thread { return none }
	return host.next('thread')
}

fn (mut host TestHost) to_db(_ &native.Entity) native.Entity {
	host.db_calls++
	return host.next('db')
}

fn (mut host TestHost) poll_db(_ &native.Entity) DbPoll {
	return DbPoll{ state: .ready, values: [DbSnapshot{ owner: host.next('snapshot'), messages: host.db_messages.clone(), cumulative_token_usage: host.usage }] }
}

fn (mut host TestHost) serialize_db(_ &DbSnapshot) !string {
	if host.serialization_error.len > 0 { return error(host.serialization_error.clone()) }
	return '{"thread":true}'
}

fn (mut host TestHost) to_markdown(_ &native.Entity) string { return '# thread' }

fn (mut host TestHost) acp_usage(_ &native.Entity) ?TokenUsage { return host.fallback }

fn (mut host TestHost) entries(_ &native.Entity) []ThreadEntry { return host.entry_values.clone() }

fn (mut host TestHost) stderr(text &string, newline bool) {
	host.printed << text.clone()
	host.newline_flags << newline
}

fn (mut host TestHost) quit(code int) { host.exit_codes << code }

fn prepared_host() TestHost {
	return TestHost{ models: [fixture_model('anthropic', 'claude-sonnet-4-6', true)], provider_list: [Provider{ id: 'anthropic', authenticated: true }] }
}

fn drive_run(mut run AgentRun, mut host TestHost) {
	for _ in 0 .. 100 { if run.poll(mut host) == .ready { return } }
	assert false, 'run did not complete'
}

fn run_fixture(timeout ?u64, output ?string) AgentRun {
	return run_agent(entity(1), new_termination(), '/repo', 'task', 'anthropic/claude-sonnet-4-6-latest', timeout, none, none, output, none, none)
}

fn test_instruction_explicit_stdin_suffix_and_empty_errors() {
	mut host := TestHost{ input: ' stdin \n', files: {
		'suffix': '\u2003extra\n'
	} }
	assert read_instruction(&Args{}, mut host)! == ' stdin \n'
	assert read_instruction(&Args{ instruction: 'base ', instruction_suffix_file: 'suffix' }, mut host)! == 'base \n\nextra'
	if _ := read_instruction(&Args{ instruction: '\u2003' }, mut host) {
		assert false
	} else {
		assert err.msg() == 'instruction is empty'
	}
	host.files['suffix'] = '\n'
	if _ := read_instruction(&Args{ instruction: 'base', instruction_suffix_file: 'suffix' }, mut host) {
		assert false
	} else {
		assert err.msg() == 'instruction suffix file is empty'
	}
}

fn test_argument_defaults_and_hyphen_instruction() {
	args := parse_args(&['--instruction', '--look-here', '--thinking=false', '--timeout', '0',
		'--no-staff'])!
	assert args.instruction? == '--look-here' && args.timeout? == 0
	assert !args.thinking? && args.no_staff
	assert args.workdir == '.' && args.output_dir == '.'
	assert args.model == 'anthropic/claude-sonnet-4-6-latest'
	if _ := parse_args(&['--thinking', 'yes']) {
		assert false
	}
}

fn test_anthropic_alias_order_date_and_exact_provider() {
	available := 'claude-sonnet-4-6-20260518'
	selected := 'claude-sonnet-4-6-1m-context-thinking-latest'
	assert anthropic_model_ids_match(&available, &selected)
	borrowed_literal_1 := 'other'
	assert !model_id_matches_selected(&borrowed_literal_1, &available, &selected)
	borrowed_literal_2 := 'a-2026051x'
	borrowed_literal_3 := 'a'
	assert !anthropic_dated_model_id_matches_base(&borrowed_literal_2, &borrowed_literal_3)
	borrowed_literal_4 := 'a-thinking-latest'
	assert anthropic_model_alias_base(&borrowed_literal_4) == 'a'
	borrowed_literal_5 := 'a-latest-thinking'
	assert anthropic_model_alias_base(&borrowed_literal_5) == 'a-latest'
	borrowed_literal_6 := '/model'
	if _ := selected_model(&borrowed_literal_6) {
		assert false
	}
}

fn test_model_exact_preference_then_lexicographic_alias() {
	mut host := prepared_host()
	host.models << fixture_model('anthropic', 'claude-sonnet-4-6-20260520', true)
	host.models << fixture_model('anthropic', 'claude-sonnet-4-6-20260519', true)
	selected := SelectedModel{ provider: 'anthropic', model: 'claude-sonnet-4-6-latest' }
	assert find_available_model(&selected, mut host)?.id == 'claude-sonnet-4-6-20260520'
	host.models << fixture_model('anthropic', 'claude-sonnet-4-6-latest', true)
	assert find_available_model(&selected, mut host)?.id == 'claude-sonnet-4-6-latest'
}

fn test_discovery_wait_timeout_and_authentication_errors() {
	mut host := prepared_host()
	mut wait := wait_for_model(SelectedModel{ provider: 'anthropic', model: 'missing' })
	assert wait.poll(mut host) == .pending
	host.clock = 30_000
	assert wait.poll(mut host) == .ready
	assert wait.error_message.starts_with('Model anthropic/missing not found.')
	host.provider_list = [Provider{ id: 'other', authenticated: false }]
	mut unauthenticated := wait_for_model(SelectedModel{ provider: 'other', model: 'missing' })
	assert unauthenticated.poll(mut host) == .ready
	assert unauthenticated.error_message == 'Provider other is not authenticated'
	host.provider_list = [Provider{ id: 'other', authenticated: true }]
	host.models = [fixture_model('other', 'existing', false)]
	mut immediate := wait_for_model(SelectedModel{ provider: 'other', model: 'missing' })
	assert immediate.poll(mut host) == .ready
	assert immediate.error_message.contains('other/existing')
}

fn test_agent_settings_preserve_provider_blocks_and_filter_tools() {
	selected := SelectedModel{ provider: 'anthropic', model: 'a' }
	current := fixture_model('anthropic', 'a-20260518', true)
	borrowed_literal_7 := 'fetch, search_web'
	settings := agent_settings(&selected, &current, none, none, '{"custom":{}}', '[{"name":"a"}]', &borrowed_literal_7)
	_ = json2.decode[json2.Any](settings)!
	assert settings.contains('"model": "a-20260518"')
	assert settings.contains('"effort": "high"')
	assert settings.contains('"openai_compatible": {"custom":{}}')
	assert !settings.contains('"fetch": true') && !settings.contains('"search_web": true')
	assert settings.contains('"terminal": true') && settings.contains('"default_profile": "eval"')
	borrowed_literal_8 := ''
	disabled := agent_settings(&selected, &current, false, 'low', none, none, &borrowed_literal_8)
	assert disabled.contains('"effort": null') && !disabled.contains('"default_profile"')
}

fn test_application_settings_order_and_result_output() {
	mut host := prepared_host()
	host.environment[openai_compatible_providers_env] = '{"custom":{}}'
	host.environment[anthropic_available_models_env] = '[{"name":"a"}]'
	host.environment['ZED_EVAL_ENABLE_FLAGS'] = 'first, second, '
	mut app := main_entry(Args{ instruction: 'task', output_dir: '/out' }, mut host)
	for _ in 0 .. 100 { if app.poll(mut host) == .ready { break } }
	assert app.done && app.exit_code == 0 && host.staff
	assert host.flags == ['first', 'second']
	assert host.settings.len == 3
	assert host.settings[2].contains('"openai_compatible": {"custom":{}}')
	assert host.settings[2].contains('"anthropic": {"available_models": [{"name":"a"}]}')
	first_auth := host.calls.index('auth:anthropic')
	assert host.calls[..first_auth].filter(it == 'settings').len == 2
	assert '/out/result.json' in host.files && '/out/thread.md' in host.files && '/out/thread.json' in host.files
	assert host.db_calls == 2
	_ = json2.decode[json2.Any](host.files['/out/result.json'])!
}

fn test_printenv_and_instruction_failure_short_circuit() {
	mut host := prepared_host()
	app := main_entry(Args{ printenv: true }, mut host)
	assert app.done && host.printenv_count == 1 && host.calls.len == 0
	mut second := prepared_host()
	failed := main_entry(Args{ instruction: '' }, mut second)
	assert failed.done && failed.exit_code == 1
	assert second.printed[0] == 'Error reading instruction: instruction is empty'
}

fn test_worktree_path_components_and_scan_failure() {
	borrowed_literal_9 := '/repo/out'
	borrowed_literal_10 := '/repo'
	assert path_is_within(&borrowed_literal_9, &borrowed_literal_10)
	borrowed_literal_11 := '/repository/out'
	borrowed_literal_12 := '/repo'
	assert !path_is_within(&borrowed_literal_11, &borrowed_literal_12)
	mut host := prepared_host()
	mut run := run_fixture(none, '/repo/out')
	drive_run(mut run, mut host)
	assert host.calls.filter(it.starts_with('worktree:')).len == 1
	mut failed_host := prepared_host()
	failed_host.local_worktree = false
	mut failed := run_fixture(none, none)
	drive_run(mut failed, mut failed_host)
	assert failed.outcome.error_message == 'expected local worktree'
}

fn test_biased_completion_wins_signal_and_timeout() {
	mut host := prepared_host()
	mut run := run_fixture(0, none)
	run.termination.terminate()
	drive_run(mut run, mut host)
	assert run.outcome.kind == .completed
	assert 'cancel' !in host.calls
}

fn test_signal_wins_timeout_and_cancellation_error() {
	mut host := prepared_host()
	host.send_ready = false
	mut run := run_fixture(0, none)
	run.termination.terminate()
	drive_run(mut run, mut host)
	assert run.outcome.kind == .interrupted
	mut failed_host := prepared_host()
	failed_host.send_ready = false
	failed_host.cancel_error = 'cannot cancel'
	mut failed := run_fixture(0, none)
	drive_run(mut failed, mut failed_host)
	assert failed.outcome.error_message == 'cancelling agent after timeout: cannot cancel'
}

fn test_timeout_stop_errors_and_fallback_without_native_thread() {
	mut host := prepared_host()
	host.send_ready = false
	host.has_thread = false
	host.fallback = TokenUsage{ input_tokens: 3, output_tokens: 4, cache_read_input_tokens: 99 }
	mut run := run_fixture(0, none)
	drive_run(mut run, mut host)
	assert run.outcome.kind == .timeout && run.outcome.seconds == 0
	assert run.stats.token_usage?.input_tokens == 3 && run.stats.token_usage?.cache_read_input_tokens == 0
	mut token_host := prepared_host()
	token_host.stop_kind = .max_tokens
	mut token_run := run_fixture(none, none)
	drive_run(mut token_run, mut token_host)
	assert token_run.outcome.error_message == 'Model hit maximum token limit'
}

fn test_stats_tool_counts_usage_precedence_and_json_omission() {
	snapshot := DbSnapshot{ owner: entity(1), messages: [DbMessage{ is_agent: false },
		DbMessage{ is_agent: true, requests: [RequestMessage{ content: [
			RequestContent{ tool_use: true, tool_name: 'z' },
			RequestContent{ tool_use: true, tool_name: 'a' },
			RequestContent{},
		] }] },
		DbMessage{ is_agent: true, requests: [RequestMessage{ content: [RequestContent{ tool_use: true, tool_name: 'z' }] }] }], cumulative_token_usage: TokenUsage{ input_tokens: 20, output_tokens: 10, cache_read_input_tokens: 5 } }
	stats := collect_stats(&snapshot, TokenUsage{ input_tokens: 1 })
	assert stats.step_count? == 2 && stats.tool_call_count? == 3
	assert stats.token_usage?.input_tokens == 20
	result, code := eval_result(&AgentOutcome{}, &stats, 1.5, &Args{})
	assert code == 0
	json := result_json(&result)
	assert !json.contains('cache_creation_input_tokens') && json.contains('cache_read_input_tokens')
	assert !json.contains('"error"') && !json.contains('timeout_secs')
	assert json.index('"a": 1')? < json.index('"z": 2')?
}

fn test_output_errors_preserve_outcome_and_thread_event_logging() {
	mut host := prepared_host()
	host.write_error = 'disk full'
	host.serialization_error = 'serialize'
	mut run := run_fixture(none, '/out')
	drive_run(mut run, mut host)
	assert run.outcome.kind == .completed
	assert host.printed.any(it == 'Error writing thread.md: disk full')
	assert host.printed.any(it == 'Error serializing thread.json: serialize')
	host.entry_values = [ThreadEntry{ kind: .assistant_message, chunks: [
		AssistantChunk{ message: true, markdowns: ['hello', ''] },
		AssistantChunk{ message: false, markdowns: ['ignored'] },
	] }]
	owner := entity(1)
	log_acp_thread_event(&owner, &AcpEvent{ kind: .new_entry }, mut host)
	assert host.printed[host.printed.len - 1] == 'hello' && !host.newline_flags[host.newline_flags.len - 1]
	host.entry_values = [ThreadEntry{ kind: .tool_call, tool_name: 'read_file', tool_status: .completed }]
	log_acp_thread_event(&owner, &AcpEvent{ kind: .entry_updated }, mut host)
	assert host.printed[host.printed.len - 1] == '[tool] read_file ✓'
}
