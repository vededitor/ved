// vtest vflags: -ownership -no-skip-unused
module editfileeval

import modules.extensions.wasmhostv080 as api
import modules.agent.editfiletool as edit
import json2

#include "@VMODROOT/modules/extensions/wasmhostv080/runtime_fixture.h"

fn C.runtime_test_reset()
fn C.runtime_test_allocate(int, int, uint) u64
fn C.runtime_test_poll(u64) int
fn C.runtime_test_release(u64)
fn C.runtime_test_live() u32
fn C.runtime_test_cancelled() u32

fn fixture_release(id u64) { C.runtime_test_release(id) }

fn fixture_native(kind api.NativeKind, outcome int) api.Handle {
	return api.handle(C.runtime_test_allocate(int(kind == .future), outcome, 0), kind, fixture_release)
}

fn poll_unit(native &api.Handle) api.NativePoll[api.Unit] {
	return match C.runtime_test_poll(native.id()) {
		0 { api.native_pending[api.Unit]() }
		2 { api.native_failed[api.Unit](api.failure('rate limit')) }
		else { api.native_ready[api.Unit](api.Unit{}) }
	}
}

fn poll_handle(native &api.Handle) api.NativePoll[api.Handle] {
	return match C.runtime_test_poll(native.id()) {
		0 { api.native_pending[api.Handle]() }
		2 { api.native_failed[api.Handle](api.failure('rate limit')) }
		3 { api.native_failed[api.Handle](api.failure('invalid model')) }
		else { api.native_ready[api.Handle](fixture_native(.state, 0)) }
	}
}

fn poll_edit(native &api.Handle) api.NativePoll[EditOutcome] {
	return match C.runtime_test_poll(native.id()) {
		0 { api.native_pending[EditOutcome]() }
		2 { api.native_failed[EditOutcome](api.failure('write denied')) }
		3 {
			api.native_ready[EditOutcome](EditOutcome{ kind: .output_error, display: 'not applied' })
		}
		else { api.native_ready[EditOutcome](EditOutcome{ kind: .success, text: 'new text\n' }) }
	}
}

fn poll_assertion(native &api.Handle) api.NativePoll[AssertionOutcome] {
	result := C.runtime_test_poll(native.id())
	if result == 0 { return api.native_pending[AssertionOutcome]() }
	return api.native_ready[AssertionOutcome](AssertionOutcome{ score: uint(result) })
}

fn unit_job() api.Job[api.Unit] { return api.job[api.Unit](fixture_native(.future, 1), poll_unit) }

fn fixture_model(id string) Model {
	return Model{ native: fixture_native(.state, 0), id: id, effort: 'medium' }
}

fn fixture_test() EditToolTest {
	return EditToolTest{ fs: fixture_native(.state, 0), project: fixture_native(.state, 0), model: fixture_model('model'), judge_model: fixture_model('judge'), model_thinking_effort: 'medium' }
}

struct FixtureHost {
mut:
	events           []CompletionEvent
	event_index      int
	chunks           []TextChunk
	text_index       int
	requests         []Request
	edits            []edit.Input
	inserted_paths   []string
	inserted_text    []string
	timers           []u64
	retry_attempts   []int
	setup_events     []string
	selected_names   []string
	completion_calls int
	text_calls       int
	auth_calls       int
	park_calls       int
	failures         int
	always_fail      bool
	non_rate_failure bool
	retry_enabled    bool
	stream_failure   bool
	text_failure     bool
	system_failure   bool
	judge_failure    bool
	regex_failure    bool
	use_override     bool
	edit_outcome     int = 1
	custom_score     int = 100
}

fn (mut host FixtureHost) allow_parking() { host.setup_events << 'allow_parking' }

fn (mut host FixtureHost) new_fake_fs() api.Handle {
	host.setup_events << 'fake_fs'
	return fixture_native(.state, 0)
}

fn (mut host FixtureHost) set_global_fs(fs api.Handle) {
	host.setup_events << 'global_fs'
	drop_owned(fs)
}

fn (mut host FixtureHost) install_test_settings(options SettingsOptions) {
	assert !options.ensure_final_newline_on_save && options.format_on_save_off
	host.setup_events << 'settings'
}

fn (mut host FixtureHost) init_tokio() { host.setup_events << 'tokio' }

fn (mut host FixtureHost) new_http_client(user_agent &string) !api.Handle {
	assert *user_agent == 'agent tests'
	host.setup_events << 'http'
	return fixture_native(.state, 0)
}

fn (_ &FixtureHost) set_http_client(client api.Handle) { drop_owned(client) }

fn (_ &FixtureHost) production_client() api.Handle { return fixture_native(.state, 0) }

fn (_ &FixtureHost) new_user_store(client api.Handle) api.Handle {
	drop_owned(client)
	return fixture_native(.state, 0)
}

fn (mut host FixtureHost) init_language_model() { host.setup_events << 'language_model' }

fn (_ &FixtureHost) register_token_listener(client api.Handle, user_store api.Handle) {
	drop_owned(client)
	drop_owned(user_store)
}

fn (mut host FixtureHost) init_language_models(user_store api.Handle, client api.Handle) {
	host.setup_events << 'models'
	drop_owned(client)
	drop_owned(user_store)
}

fn (_ &FixtureHost) begin_insert_tree(fs api.Handle, root string, encoded_json string) api.Job[api.Unit] {
	assert root == '/root' && encoded_json == '{}'
	drop_owned(fs)
	return unit_job()
}

fn (_ &FixtureHost) begin_project(fs api.Handle, roots []string) api.Job[api.Handle] {
	assert roots == ['/root']
	drop_owned(fs)
	return api.job[api.Handle](fixture_native(.future, 1), poll_handle)
}

fn (host &FixtureHost) environment(_ &string) ?string {
	if host.use_override { return 'provider/model'.to_owned() }
	return none
}

fn (mut host FixtureHost) parse_selected_model(value &string) !SelectedModel {
	host.selected_names << value.clone()
	pos := value.index('/') or { return error('invalid selected model') }
	return SelectedModel{ provider: value[..pos], model: value[pos + 1..] }
}

fn (_ &FixtureHost) providers() []api.Handle {
	return [fixture_native(.state, 0), fixture_native(.state, 0)]
}

fn (_ &FixtureHost) provider(_ &string) ?api.Handle { return fixture_native(.state, 0) }

fn (mut host FixtureHost) begin_authenticate(provider api.Handle) api.Job[api.Unit] {
	host.auth_calls++
	drop_owned(provider)
	return unit_job()
}

fn (_ &FixtureHost) provided_models(_ &api.Handle) []Model {
	return [fixture_model('wrong'), fixture_model('model'), fixture_model('claude-sonnet-4-6-latest')]
}

fn (_ &FixtureHost) provider_for_model(_ &Model) !api.Handle { return fixture_native(.state, 0) }

fn (mut host FixtureHost) begin_completion(provider api.Handle, model Model, request Request) api.Job[api.Handle] {
	host.completion_calls++
	host.event_index = 0
	host.requests << request
	drop_owned(provider)
	drop_owned(model)
	mut outcome := 1
	if host.non_rate_failure {
		outcome = 3
	} else if host.always_fail || host.failures > 0 {
		outcome = 2
		host.failures--
	}
	return api.job[api.Handle](fixture_native(.future, outcome), poll_handle)
}

fn (mut host FixtureHost) begin_text_completion(provider api.Handle, model Model, request Request) api.Job[api.Handle] {
	host.text_calls++
	host.text_index = 0
	host.requests << request
	drop_owned(provider)
	drop_owned(model)
	mut outcome := 1
	if host.always_fail || host.failures > 0 {
		outcome = 2
		host.failures--
	}
	return api.job[api.Handle](fixture_native(.future, outcome), poll_handle)
}

fn (mut host FixtureHost) poll_event(_ &api.Handle) api.NativePoll[CompletionEvent] {
	if host.stream_failure {
		return api.native_failed[CompletionEvent](api.failure('stream broke'))
	}
	if host.event_index >= host.events.len {
		return api.native_ready[CompletionEvent](CompletionEvent{ kind: .end })
	}
	event := host.events[host.event_index].clone()
	host.event_index++
	return api.native_ready[CompletionEvent](event)
}

fn (mut host FixtureHost) poll_text(_ &api.Handle) api.NativePoll[TextChunk] {
	if host.text_failure { return api.native_failed[TextChunk](api.failure('text broke')) }
	if host.text_index >= host.chunks.len {
		return api.native_ready[TextChunk](TextChunk{ end: true })
	}
	chunk := host.chunks[host.text_index].clone()
	host.text_index++
	return api.native_ready[TextChunk](chunk)
}

fn (host &FixtureHost) completion_retry_delay(failure &api.Failure, _ int) ?u64 {
	if host.retry_enabled && failure.display.contains('rate limit') { return u64(10) }
	return none
}

fn (mut host FixtureHost) begin_timer(milliseconds u64) api.Job[api.Unit] {
	host.timers << milliseconds
	return unit_job()
}

fn (mut host FixtureHost) log_retry(attempt int, _ u64) { host.retry_attempts << attempt }

fn (mut host FixtureHost) begin_insert_file(fs api.Handle, path string, content string) api.Job[api.Unit] {
	drop_owned(fs)
	host.inserted_paths << path
	host.inserted_text << content
	return unit_job()
}

fn (_ &FixtureHost) input_absolute_path(root &string, prefix &string, path &string) string {
	if path.starts_with('/') { return path.clone() }
	lead := '${*prefix}/'
	return if path.starts_with(lead) { '${*root}/${path[lead.len..]}' } else { '${*root}/${*path}' }
}

fn (mut host FixtureHost) run_until_parked() { host.park_calls++ }

fn (_ &FixtureHost) built_in_tools() []ToolDefinition {
	return [ToolDefinition{ name: 'edit_file', schema: api.JsonValue{ encoded: '{}' } }]
}

fn (_ &FixtureHost) current_date() string { return '2026-12-05'.to_owned() }

fn (_ &FixtureHost) default_shell() string { return 'bash'.to_owned() }

fn (host &FixtureHost) render_system_prompt(template &SystemPrompt) !string {
	if host.system_failure { return error('system template failed') }
	assert template.worktrees[0].root_name == 'root' && template.worktrees[0].abs_path == '/path/to/root'
	assert template.available_tools == ['edit_file'] && !template.sandboxing
	return 'system prompt'.to_owned()
}

fn (host &FixtureHost) render_diff_judge(template &DiffJudgeTemplate, name &string) !string {
	if host.judge_failure { return error('missing template') }
	assert *name == 'diff_judge.hbs'
	return '${template.diff}\n${template.assertions}'
}

fn (_ &FixtureHost) project_languages(_ &api.Handle) api.Handle { return fixture_native(.state, 0) }

fn (_ &FixtureHost) context_server_store(_ &api.Handle) api.Handle {
	return fixture_native(.state, 0)
}

fn (_ &FixtureHost) new_context_registry(store api.Handle) api.Handle {
	drop_owned(store)
	return fixture_native(.state, 0)
}

fn (_ &FixtureHost) new_thread(project api.Handle, registry api.Handle, model Model, context []WorktreeContext, defaults bool) api.Handle {
	assert context.len == 0 && defaults
	drop_owned(project)
	drop_owned(registry)
	drop_owned(model)
	return fixture_native(.state, 0)
}

fn (_ &FixtureHost) thread_action_log(_ &api.Handle) api.Handle { return fixture_native(.state, 0) }

fn (_ &FixtureHost) new_edit_tool(project api.Handle, agent_thread api.WeakHandle, action_log api.Handle, languages api.Handle) api.Handle {
	mut owner := agent_thread.upgrade() or { panic('thread expired') }
	owner.drop()
	drop_owned(agent_thread)
	drop_owned(project)
	drop_owned(action_log)
	drop_owned(languages)
	return fixture_native(.state, 0)
}

fn (_ &FixtureHost) test_event_stream() api.Handle { return fixture_native(.state, 0) }

fn (mut host FixtureHost) begin_edit_tool(tool api.Handle, input edit.Input, events api.Handle) api.Job[EditOutcome] {
	drop_owned(tool)
	drop_owned(events)
	host.edits << input
	return api.job[EditOutcome](fixture_native(.future, host.edit_outcome), poll_edit)
}

fn (_ &FixtureHost) unified_diff(before &string, after &string) string {
	return '${*before}->${*after}'
}

fn (_ &FixtureHost) apply_diff_patch(_ &string, patch &string) !string {
	if *patch == 'valid' { return 'new text\n'.to_owned() }
	if *patch == 'blank' { return '\nnew text\n\n'.to_owned() }
	return error('invalid diff')
}

fn (host &FixtureHost) begin_custom_assertion(callback api.Handle, sample EvalSample, judge Model) api.Job[AssertionOutcome] {
	drop_owned(callback)
	drop_owned(sample)
	drop_owned(judge)
	return api.job[AssertionOutcome](fixture_native(.future, host.custom_score), poll_assertion)
}

fn (host &FixtureHost) regex_capture(pattern &string, output &string) !RegexCapture {
	assert *pattern == r'<score>(\d+)</score>'
	if host.regex_failure { return error('regex failure') }
	start := output.index('<score>') or { return RegexCapture{} }
	tail := output[start + 7..]
	finish := tail.index('</score>') or { return RegexCapture{} }
	return RegexCapture{ first: tail[..finish] }
}

fn (_ &FixtureHost) debug_string(value &string) string { return json2.encode(*value) }

fn (_ &FixtureHost) pretty_json(value &api.JsonValue) !string {
	v := json2.decode[json2.Any](value.encoded)!
	return json2.encode(v, prettify: true)
}

fn (_ &FixtureHost) pretty_tool_input(value &edit.Input) string {
	return 'Input(path=${value.path}, edits=${value.edits.len})'
}

fn (_ &FixtureHost) with_context(failure api.Failure, context string) api.Failure {
	return api.failure('${context}: ${failure.display}')
}

fn valid_event() CompletionEvent {
	return CompletionEvent{ kind: .tool_use, tool_name: 'edit_file', input_complete: true, input_json: '{"path":"root/file","edits":[]}' }
}

fn fixture_sample() EvalSample {
	return EvalSample{ text_before: 'old\n', text_after: 'new text\n', tool_input: edit.Input{ path: 'root/file' }, diff: 'diff' }
}

fn fixture_input(assertion EvalAssertion) EvalInput {
	return new_eval_input([message(.user, [text('please edit')])], 'root/file', 'old\n', assertion)
}

fn test_line_helpers_follow_rust_crlf_and_final_terminator_rules() {
	input := 'one\r\n\r\ntwo\n'
	assert lines(&input, 0, 3) == 'one\n\ntwo'
	assert strip_empty_lines(&input) == 'one\ntwo'
	assert lines(&input, 8, 9) == ''
	last := 'standalone\r'
	assert lines(&last, 0, 1) == 'standalone\r'
	unicode := '\u2003\n\u00a0\u3000\nkept\n\u200b'
	assert strip_empty_lines(&unicode) == 'kept\n\u200b'
}

fn test_setup_order_default_models_and_all_provider_authentication() {
	C.runtime_test_reset()
	mut host := FixtureHost{}
	mut task := new_edit_tool_test(mut host)
	for _ in 0 .. 20 {
		mut result := task.poll(mut host)
		if result.state == .ready {
			model := result.take()
			assert model.model.id == 'claude-sonnet-4-6-latest'
			break
		}
	}
	assert host.setup_events == ['allow_parking', 'fake_fs', 'global_fs', 'settings', 'tokio',
		'http', 'language_model', 'models']
	assert host.auth_calls == 4
	assert host.selected_names == ['anthropic/claude-sonnet-4-6-latest',
		'anthropic/claude-sonnet-4-6-latest']
}

fn test_setup_environment_overrides_are_parsed_and_loaded() {
	C.runtime_test_reset()
	mut host := FixtureHost{ use_override: true }
	mut task := new_edit_tool_test(mut host)
	for _ in 0 .. 20 {
		mut result := task.poll(mut host)
		if result.state == .ready {
			model := result.take()
			assert model.model.id == 'model'
			break
		}
	}
	assert host.selected_names == ['provider/model', 'provider/model']
}

fn test_extract_first_complete_matching_use_and_ignore_other_events() {
	C.runtime_test_reset()
	mut host := FixtureHost{
		events: [
			CompletionEvent{ kind: .tool_use, tool_name: 'other', input_complete: true },
			CompletionEvent{ kind: .tool_use, tool_name: 'edit_file' },
			valid_event(),
			CompletionEvent{ kind: .tool_use, tool_name: 'edit_file', input_complete: true, input_json: 'bad' },
		]
	}
	test := fixture_test()
	mut task := test.extract_tool_use(Request{}, mut host)
	assert task.poll(mut host).state == .pending
	mut result := task.poll(mut host)
	assert result.state == .ready
	input := result.take()
	assert input.path == 'root/file'
	assert host.event_index == 3
}

fn test_completion_diagnostics_keep_whole_chunk_and_last_stop_reason() {
	C.runtime_test_reset()
	mut host := FixtureHost{
		events: [
			CompletionEvent{ kind: .text, text: 'x'.repeat(2001) },
			CompletionEvent{ kind: .text, text: 'discarded' },
			CompletionEvent{ kind: .stop, stop_debug: 'MaxTokens' },
			CompletionEvent{ kind: .stop, stop_debug: 'EndTurn' },
			CompletionEvent{ kind: .parse_error, tool_name: 'edit_file', raw_input: 'bad', parse_error: 'parse error' },
		]
	}
	test := fixture_test()
	mut task := test.extract_tool_use(Request{}, mut host)
	assert task.poll(mut host).state == .pending
	mut result := task.poll(mut host)
	assert result.state == .failed
	failure := result.take_error()
	assert failure.display.contains('Stop reason: EndTurn') && failure.display.contains('Tool parse errors:\nparse error\nRaw input:\n"bad"')
	assert failure.display.ends_with('x'.repeat(2001)) && !failure.display.contains('discarded')
}

fn test_invalid_complete_tool_input_is_immediate_contextual_failure() {
	C.runtime_test_reset()
	mut host := FixtureHost{
		events: [
			CompletionEvent{ kind: .tool_use, tool_name: 'edit_file', input_complete: true, input_json: '{}' },
			valid_event(),
		]
	}
	test := fixture_test()
	mut task := test.extract_tool_use(Request{}, mut host)
	_ = task.poll(mut host)
	mut result := task.poll(mut host)
	failure := result.take_error()
	assert failure.display.starts_with('Failed to parse tool input as EditFileToolInput: ')
	assert host.event_index == 1
}

fn test_stream_error_prefix_and_no_tool_diagnostics() {
	C.runtime_test_reset()
	mut host := FixtureHost{ stream_failure: true }
	test := fixture_test()
	mut task := test.extract_tool_use(Request{}, mut host)
	_ = task.poll(mut host)
	mut result := task.poll(mut host)
	assert result.take_error().display == 'completion error: stream broke'
	host.stream_failure = false
	mut empty := test.extract_tool_use(Request{}, mut host)
	_ = empty.poll(mut host)
	mut missing := empty.poll(mut host)
	assert missing.take_error().display == 'Stream ended without an edit_file tool use'
}

fn test_retry_success_after_two_rate_limits_waits_for_timers() {
	C.runtime_test_reset()
	mut host := FixtureHost{ failures: 2, retry_enabled: true, events: [valid_event()] }
	mut task := retry_on_rate_limit(.extract, fixture_model('model'), Request{}, [])
	for _ in 0 .. 30 {
		mut result := task.poll(mut host)
		if result.state == .ready {
			value := result.take()
			assert value is InputValue
			break
		}
	}
	assert host.completion_calls == 3 && host.retry_attempts == [1, 2] && host.timers == [
		u64(10),
		10,
	]
}

fn test_retry_twentieth_failure_is_returned_without_twentieth_delay() {
	C.runtime_test_reset()
	mut host := FixtureHost{ always_fail: true, retry_enabled: true }
	mut task := retry_on_rate_limit(.extract, fixture_model('model'), Request{}, [])
	mut finished := false
	for _ in 0 .. 100 {
		mut result := task.poll(mut host)
		if result.state == .failed {
			assert result.take_error().display == 'completion error: rate limit'
			finished = true
			break
		}
	}
	assert finished && host.completion_calls == 20 && host.timers.len == 19 && host.retry_attempts[18] == 19
}

fn test_non_rate_error_is_not_retried() {
	C.runtime_test_reset()
	mut host := FixtureHost{ non_rate_failure: true, retry_enabled: true }
	mut task := retry_on_rate_limit(.extract, fixture_model('model'), Request{}, [])
	_ = task.poll(mut host)
	mut result := task.poll(mut host)
	assert result.state == .failed && host.completion_calls == 1 && host.timers.len == 0
}

fn test_exact_diff_assertions_ignore_invalid_patches_and_blank_lines() {
	C.runtime_test_reset()
	mut host := FixtureHost{}
	assertion := assert_diff_any(['invalid', 'blank'])
	value := fixture_sample()
	mut task := assertion.run(&value, fixture_model('judge'))
	mut result := task.poll(mut host)
	assert result.take().score == 100
	failure := assert_diff_any(['invalid'])
	mut failed := failure.run(&value, fixture_model('judge'))
	mut no := failed.poll(mut host)
	assert no.take().score == 0
}

fn test_judge_stream_score_request_and_overflow_fallback() {
	C.runtime_test_reset()
	mut host := FixtureHost{
		chunks: [TextChunk{ text: 'prefix <score>' }, TextChunk{ text: '87</score> suffix' }]
	}
	assertion := judge_diff('assertions')
	value := fixture_sample()
	mut task := assertion.run(&value, fixture_model('judge'))
	for _ in 0 .. 10 {
		mut result := task.poll(mut host)
		if result.state == .ready {
			out := result.take()
			assert out.score == 87 && (out.message or { '' }).contains('suffix')
			break
		}
	}
	assert host.requests[0].thinking_allowed && host.requests[0].messages[0].role == .user && !host.requests[0].messages[0].cache
	host.chunks = [TextChunk{ text: '<score>999999999999999999999999999999</score>' }]
	mut huge := assertion.run(&value, fixture_model('judge'))
	for _ in 0 .. 10 {
		mut result := huge.poll(mut host)
		if result.state == .ready {
			assert result.take().score == 0
			break
		}
	}
}

fn test_judge_missing_score_and_template_error_context() {
	C.runtime_test_reset()
	mut host := FixtureHost{ chunks: [TextChunk{ text: 'no score' }] }
	assertion := judge_diff('assertions')
	value := fixture_sample()
	mut task := assertion.run(&value, fixture_model('judge'))
	for _ in 0 .. 10 {
		mut result := task.poll(mut host)
		if result.state == .failed {
			assert result.take_error().display == 'No score found in response. Raw output: no score'
			break
		}
	}
	host.judge_failure = true
	mut bad := assertion.run(&value, fixture_model('judge'))
	mut failed := bad.poll(mut host)
	assert failed.take_error().display == 'Failed to render diff judge template: missing template'
}

fn test_eval_populates_fs_marks_cache_prepends_system_and_runs_tool() {
	C.runtime_test_reset()
	mut host := FixtureHost{ events: [valid_event()] }
	test := fixture_test()
	mut task := test.eval(fixture_input(assert_diff_any(['valid'])), mut host)
	mut finished := false
	for _ in 0 .. 20 {
		mut result := task.poll(mut host)
		if result.state == .ready {
			out := result.take()
			assert out.assertion.score == 100 && out.sample.text_before == 'old\n' && out.sample.text_after == 'new text\n'
			assert out.format(mut host).starts_with('Score: 100\nDiff:\n')
			finished = true
			break
		}
	}
	assert finished && host.inserted_paths == ['/root/file'] && host.inserted_text == ['old\n'] && host.park_calls == 1
	assert host.requests[0].messages.len == 2 && host.requests[0].messages[0].role == .system && host.requests[0].messages[0].cache && host.requests[0].messages[1].cache
	assert host.edits.len == 1
}

fn test_eval_preserves_existing_system_prompt_and_rejects_empty_conversation() {
	C.runtime_test_reset()
	mut host := FixtureHost{ events: [valid_event()] }
	test := fixture_test()
	input := new_eval_input([message(.system, [text('custom')])], 'file', none, assert_diff_any(['valid']))
	mut task := test.eval(input, mut host)
	for _ in 0 .. 20 {
		result := task.poll(mut host)
		if result.state == .ready { break }
	}
	assert host.requests[0].messages.len == 1 && host.inserted_paths.len == 0
	mut empty := test.eval(new_eval_input([], 'file', none, assert_diff_any([])), mut host)
	mut result := empty.poll(mut host)
	assert result.take_error().display == 'Conversation must not be empty'
}

fn test_tool_error_and_failure_output_remain_distinct() {
	C.runtime_test_reset()
	mut host := FixtureHost{ events: [valid_event()], edit_outcome: 2 }
	test := fixture_test()
	mut task := test.eval(fixture_input(assert_diff_any(['valid'])), mut host)
	for _ in 0 .. 20 {
		mut result := task.poll(mut host)
		if result.state == .failed {
			assert result.take_error().display == 'Tool returned error: write denied'
			break
		}
	}
	host.edit_outcome = 3
	mut output := test.eval(fixture_input(assert_diff_any(['valid'])), mut host)
	for _ in 0 .. 20 {
		mut result := output.poll(mut host)
		if result.state == .failed {
			assert result.take_error().display == 'Tool returned error output: not applied'
			break
		}
	}
}

fn test_run_eval_classifies_score_and_drains_after_test_drop() {
	C.runtime_test_reset()
	mut host := FixtureHost{ events: [valid_event()], custom_score: 79 }
	mut run := run_eval(fixture_input(new_assertion(fixture_native(.state, 0))), mut host)
	mut finished := false
	for _ in 0 .. 40 {
		mut result := run.poll(mut host)
		if result.state == .ready {
			out := result.take()
			assert out.kind == .failed && out.output.assertion.score == 79
			finished = true
			break
		}
	}
	assert finished && host.park_calls == 2
}

fn test_cancel_pending_completion_drops_native_future() {
	C.runtime_test_reset()
	mut host := FixtureHost{}
	test := fixture_test()
	mut task := test.extract_tool_use(Request{}, mut host)
	assert task.poll(mut host).state == .pending
	drop_owned(task)
	assert C.runtime_test_cancelled() == 1
}
