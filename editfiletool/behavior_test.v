// SPDX-License-Identifier: GPL-3.0-or-later
module editfiletool

import json2
import encoding.utf8

struct Trace implements Owned, IClone {
	op            Op
	path          string
	text          string
	has_edits     bool
	partial_count int
	edit_count    int
	has_session   bool
	completed     bool
	old_text      string
	new_text      string
}

struct Fixture {
mut:
	created         [256]int
	released        [256]int
	release_order   []u64
	next            u64
	service         u64
	payloads        []Reply
	cursor          int
	trace           []Trace
	pending_enabled bool
	pending_op      Op
	pending_used    bool
	pending_polls   int
	receiver        u64
	waiting         []Request
	fail_enabled    bool
	fail_op         Op
	cancel          bool
	cancel_first    bool
	session_path    string
	replay          []Output
	total_created   int
	total_released  int
	cases           int
}

__global fixture Fixture

fn tracked(kind NativeKind) Native {
	fixture.next++
	fixture.created[fixture.next]++
	fixture.total_created++
	if kind == .service { fixture.service = fixture.next }
	return new_native(fixture.next, kind, release_tracked)
}

fn release_tracked(id u64) {
	assert fixture.created[id] == 1
	assert fixture.released[id] == 0, 'duplicate native release ${id}'
	if id != fixture.service {
		assert fixture.released[fixture.service] == 0, 'child ${id} outlived its service'
	}
	if id == fixture.receiver { fixture.waiting.clear() }
	fixture.released[id]++
	fixture.total_released++
	fixture.release_order << id
}

fn begin_case() {
	assert fixture.waiting.len == 0
	for id in 1 .. int(fixture.next) + 1 {
		assert fixture.created[id] == fixture.released[id], 'native ${id} leaked'
	}
	fixture.created = [256]int{}
	fixture.released = [256]int{}
	fixture.release_order.clear()
	fixture.next = 0
	fixture.service = 0
	fixture.payloads.clear()
	fixture.cursor = 0
	fixture.trace.clear()
	fixture.pending_enabled = false
	fixture.pending_used = false
	fixture.pending_polls = 0
	fixture.receiver = 0
	fixture.fail_enabled = false
	fixture.cancel = false
	fixture.cancel_first = false
	fixture.session_path = ''
	fixture.replay.clear()
	fixture.cases++
}

fn assert_case_released() {
	for id in 1 .. int(fixture.next) + 1 {
		assert fixture.created[id] == fixture.released[id], 'native ${id} leaked'
	}
	if fixture.service > 0 {
		assert fixture.release_order.last() == fixture.service
	}
	assert fixture.waiting.len == 0
}

fn mock_host() Host {
	service := tracked(.service)
	return Host{ owners: [service.clone()], context_id: service.id, request: mock_request, poll: mock_poll }
}

fn fixture_tool() Tool {
	host := mock_host()
	project := tracked(.project)
	target := tracked(.thread)
	weak := downgrade_native(&target)
	actions := tracked(.action_log)
	languages := tracked(.language_registry)
	return new_tool(project, weak, actions, languages, host) or { panic(err) }
}

fn fixture_task() Task {
	tool := fixture_tool()
	input := tracked(.input_stream)
	events := tracked(.event_stream)
	return run(tool, input, events) or { panic(err) }
}

fn trace_request(request &Request) {
	mut old := ''
	mut new := ''
	if request.edits.len > 0 {
		old = request.edits[0].old_text.clone()
		new = request.edits[0].new_text.clone()
	}
	fixture.trace << Trace{ op: request.op, path: request.path.clone(), text: request.text.clone(), has_edits: request.partial.has_edits, partial_count: request.partial.edits.len, edit_count: request.edits.len, has_session: request.sessions.len > 0, completed: request.completed, old_text: old.clone(), new_text: new.clone() }
}

fn mock_request(context_id u64, request &Request) !Reply {
	assert context_id == fixture.service
	assert fixture.released[context_id] == 0
	trace_request(request)
	if fixture.pending_enabled && !fixture.pending_used && request.op == fixture.pending_op {
		fixture.pending_used = true
		fixture.waiting = [request.clone()]
		receiver := tracked(.receiver)
		fixture.receiver = receiver.id
		return Reply{ state: .pending, handles: [receiver.clone()] }
	}
	return mock_complete(request)
}

fn mock_poll(context_id u64, receiver &Native) !Reply {
	assert context_id == fixture.service && fixture.released[context_id] == 0
	assert receiver.id == fixture.receiver && fixture.released[receiver.id] == 0
	assert fixture.waiting.len == 1
	if fixture.pending_polls > 0 {
		fixture.pending_polls--
		return Reply{ state: .pending }
	}
	request := fixture.waiting[0].clone()
	fixture.waiting.clear()
	return mock_complete(&request)
}

fn mock_complete(request &Request) !Reply {
	if fixture.fail_enabled && request.op == fixture.fail_op {
		return Reply{ state: .failed, text: 'denied or failed' }
	}
	match request.op {
		.select_next {
			assert request.input_streams.len == 1 && request.event_streams.len == 1
			if fixture.cancel && (fixture.cancel_first || fixture.cursor >= fixture.payloads.len) {
				return Reply{ payload: .cancelled }
			}
			if fixture.cursor >= fixture.payloads.len {
				return error('fixture exhausted its selected input')
			}
			reply := fixture.payloads[fixture.cursor].clone()
			fixture.cursor++
			return reply
		}
		.new_session {
			assert request.tool_name == 'edit_file' && request.mode == .edit
			assert request.contexts.len == 1 && request.event_streams.len == 1
			context := context_snapshot(&request.contexts[0])
			assert context.project.len == 1 && context.action_log.len == 1 && context.language_registry.len == 1
			weak_thread := upgrade_native(&context.thread[0])
			assert weak_thread.values.len == 0
			fixture.session_path = request.path.clone()
			session := tracked(.session)
			return Reply{ handles: [session.clone()] }
		}
		.process_edit {
			assert request.sessions.len == 1
			return Reply{}
		}
		.finalize_edit {
			assert request.sessions.len == 1
			return Reply{}
		}
		.run_session {
			assert request.event_streams.len == 1 && request.contexts.len == 1
			if request.completed {
				assert request.sessions.len == 1
				old := new_shared_text('old buffer')
				return Reply{ output_ok: true, output: Output{ kind: .success, input_path: Text{ present: true, value: fixture.session_path.clone() }, old_text: [old.clone()], new_text: 'edited buffer', diff: 'diff' } }
			}
			path := error_path(request)
			return Reply{ output_ok: false, output: Output{ kind: .failure, input_path: path, error: request.error.clone(), diff: 'partial diff' } }
		}
		.title_from_path {
			if request.path.len == 0 { return Reply{ text: request.default_title.clone() } }
			return Reply{ text: 'short:${request.path}' }
		}
		.replay_output {
			assert request.event_streams.len == 1
			fixture.replay = [request.output.clone()]
			return Reply{}
		}
		.log_error { return Reply{} }
		.rust_debug_string { return Reply{ text: json2.encode(request.text) } }
		.rust_debug_path {
			if !utf8.validate_str(request.path) { return Reply{ text: 'native-path-debug-result' } }
			return Reply{ text: json2.encode(request.path) }
		}
	}
}

fn error_path(request &Request) Text {
	if request.sessions.len > 0 {
		return Text{ present: true, value: fixture.session_path.clone() }
	}
	return Text{}
}

fn partial_payload(text string) Reply { return Reply{ payload: .partial, text: text.clone() } }

fn full_payload(path string) Reply {
	return Reply{ payload: .full, input: Input{ path: path.clone(), edits: [Edit{ old_text: 'before', new_text: 'after' }] } }
}

fn finish_task(mut task Task) RunResult {
	for _ in 0 .. 20 {
		result := poll_run(mut task) or { panic(err) }
		if result.ready {
			return RunResult{ ready: true, ok: result.ok, output: result.output.clone() }
		}
	}
	panic('fixture did not finish')
}

fn run_case() RunResult {
	mut task := fixture_task()
	return finish_task(mut task)
}

fn traces(op Op) []Trace {
	mut values := []Trace{}
	for trace in fixture.trace { if trace.op == op { values << trace.clone() } }
	return values
}

fn test_full_input_and_session_reuse() {
	begin_case()
	fixture.payloads = [full_payload('root/a')]
	result := run_case()
	assert result.ready && result.ok && result.output.input_path.value == 'root/a'
	new_sessions := traces(.new_session)
	finalized := traces(.finalize_edit)
	assert new_sessions.len == 1 && finalized.len == 1
	assert finalized[0].old_text == 'before' && finalized[0].new_text == 'after'
	assert_case_released()
	begin_case()
	fixture.payloads = [partial_payload('{"path":"root/a"}'), partial_payload('{"path":7}'),
		partial_payload('{"path":"root/a","edits":[]}'), partial_payload('{"path":"root/b"}'),
		partial_payload('{}'), full_payload('root/c')]
	reused := run_case()
	assert reused.ok && reused.output.input_path.value == 'root/a'
	created := traces(.new_session)
	processed := traces(.process_edit)
	assert created.len == 1 && created[0].path == 'root/a'
	assert processed.len == 3 && processed[0].has_edits && !processed[1].has_edits && !processed[2].has_edits
	assert_case_released()
}

fn test_partial_path_reset_and_edits_before_creation() {
	begin_case()
	fixture.payloads = [
		partial_payload('{"path":"root/a","edits":[{"old_text":"ignored"}]}'),
		partial_payload('{}'),
		partial_payload('{"path":"root/a"}'),
		partial_payload('{"path":"root/b"}'),
		partial_payload('{"path":"root/b","edits":"[{\\"new_text\\":\\"now\\"}]"}'),
		full_payload('ignored'),
	]
	result := run_case()
	assert result.ok && result.output.input_path.value == 'root/b'
	created := traces(.new_session)
	processed := traces(.process_edit)
	assert created.len == 1 && created[0].path == 'root/b'
	assert processed.len == 1 && processed[0].has_edits && processed[0].partial_count == 1
	assert_case_released()
}

fn test_all_stream_error_branches() {
	for from_partial in [false, true] {
		begin_case()
		fixture.fail_enabled = true
		fixture.fail_op = .new_session
		if from_partial {
			fixture.payloads = [partial_payload('{"path":"root/a"}'),
				partial_payload('{"path":"root/a"}')]
		} else {
			fixture.payloads = [full_payload('root/a')]
		}
		result := run_case()
		assert !result.ok && !result.output.input_path.present && result.output.error == 'denied or failed'
		logs := traces(.log_error)
		assert logs.len == 1 && logs[0].text == 'Failed to create edit session: denied or failed'
		assert_case_released()
	}
	for op in [Op.process_edit, .finalize_edit] {
		begin_case()
		fixture.fail_enabled = true
		fixture.fail_op = op
		fixture.payloads = [partial_payload('{"path":"root/a"}'), partial_payload('{"path":"root/a"}'),
			full_payload('root/a')]
		result := run_case()
		assert !result.ok && result.output.input_path.present && result.output.error == 'denied or failed'
		finish := traces(.run_session)
		logs := traces(.log_error)
		assert finish.len == 1 && finish[0].has_session && !finish[0].completed
		assert logs.len == 1
		if op == .process_edit {
			assert logs[0].text == 'Failed to process edit: denied or failed'
		} else {
			assert logs[0].text == 'Failed to finalize edit: denied or failed'
		}
		assert_case_released()
	}
	for payload in [PayloadKind.invalid_json, .input_error, .cancelled] {
		for has_session in [false, true] {
			begin_case()
			if has_session {
				fixture.payloads = [partial_payload('{"path":"root/a"}'),
					partial_payload('{"path":"root/a"}')]
			}
			fixture.payloads << Reply{ payload: payload, text: 'bad input' }
			result := run_case()
			assert !result.ok && result.output.input_path.present == has_session
			if payload == .cancelled {
				assert result.output.error == 'Edit cancelled by user'
			} else {
				assert result.output.error == 'bad input'
			}
			logs := traces(.log_error)
			if payload == .invalid_json {
				assert logs.len == 1 && logs[0].text == 'Received invalid JSON: bad input'
			} else {
				assert logs.len == 0
			}
			assert_case_released()
		}
	}
}

fn pending_creation_case() {
	fixture.pending_enabled = true
	fixture.pending_op = .new_session
	fixture.pending_polls = 1
	fixture.payloads = [partial_payload('{"path":"root/a"}'),
		partial_payload('{"path":"root/a","edits":[{"old_text":"held"}]}')]
	mut task := fixture_task()
	first := poll_run(mut task) or { panic(err) }
	assert !first.ready && fixture.cursor == 2
	fixture.cancel = true
	fixture.cancel_first = true
	second := poll_run(mut task) or { panic(err) }
	assert !second.ready && fixture.cursor == 2
	before := traces(.select_next)
	assert before.len == 2
	result := finish_task(mut task)
	assert !result.ok && result.output.input_path.present && result.output.error == 'Edit cancelled by user'
	processed := traces(.process_edit)
	assert processed.len == 1 && processed[0].partial_count == 1
}

fn pending_completion_case(op Op) {
	fixture.pending_enabled = true
	fixture.pending_op = op
	fixture.pending_polls = 1
	fixture.payloads = [full_payload('root/a')]
	mut task := fixture_task()
	first := poll_run(mut task) or { panic(err) }
	assert !first.ready
	fixture.cancel = true
	fixture.cancel_first = true
	assert fixture.released[fixture.service] == 0
	for id in 1 .. int(fixture.next) + 1 {
		if id != 3 {
			assert fixture.released[id] == 0
		}
	}
	result := finish_task(mut task)
	assert result.ok && result.output.input_path.value == 'root/a'
	selected := traces(.select_next)
	assert selected.len == 1
	assert_case_released()
	old := shared_text(&result.output.old_text[0])
	assert old == 'old buffer'
}

fn test_pending_await_boundaries_and_capture_lifetimes() {
	begin_case()
	pending_creation_case()
	assert_case_released()
	for op in [Op.finalize_edit, .run_session] {
		begin_case()
		pending_completion_case(op)
		assert_case_released()
	}
}

fn selected_race_case(cancel_wins bool) {
	fixture.pending_enabled = true
	fixture.pending_op = .select_next
	fixture.payloads = [full_payload('root/a')]
	mut task := fixture_task()
	first := poll_run(mut task) or { panic(err) }
	assert !first.ready && fixture.cursor == 0
	fixture.cancel = true
	fixture.cancel_first = cancel_wins
	result := finish_task(mut task)
	assert result.ok == !cancel_wins
	if cancel_wins {
		assert fixture.cursor == 0 && result.output.error == 'Edit cancelled by user'
	} else {
		assert fixture.cursor == 1
	}
}

fn test_select_preserves_either_simultaneous_ready_winner() {
	for cancel_wins in [false, true] {
		begin_case()
		selected_race_case(cancel_wins)
		assert_case_released()
	}
}

fn dropped_pending_case(op Op) {
	fixture.pending_enabled = true
	fixture.pending_op = op
	fixture.payloads = [full_payload('root/a')]
	mut task := fixture_task()
	result := poll_run(mut task) or { panic(err) }
	assert !result.ready
	assert fixture.released[fixture.service] == 0 && fixture.waiting.len == 1
}

fn test_task_drop_cancels_each_owned_await() {
	begin_case()
	consume_task(fixture_task())
	assert fixture.trace.len == 0
	assert_case_released()
	for op in [Op.select_next, .new_session, .finalize_edit, .run_session] {
		begin_case()
		dropped_pending_case(op)
		assert_case_released()
	}
}

fn title_replay_case() {
	tool := fixture_tool()
	assert initial_title(&tool, TitleInput{ parsed: true, input: Input{ path: '' } }) or { panic(err) } == default_ui_text
	assert initial_title(&tool, TitleInput{ parsed: true, input: Input{ path: '  root/a  ' } }) or { panic(err) } == 'short:  root/a  '
	assert initial_title(&tool, TitleInput{ raw: '{"path":"  root/a  "}' }) or { panic(err) } == 'short:root/a'
	assert initial_title(&tool, TitleInput{ raw: '{"path":"　root/a\u0085"}' }) or { panic(err) } == 'short:root/a'
	for raw in ['{}', '{"path":null}', '{"path":4}', '{"path":" \\t "}', '{"path":"root/a","edits":7}'] {
		assert initial_title(&tool, TitleInput{ raw: raw.clone() }) or { panic(err) } == default_ui_text
	}
	events := tracked(.event_stream)
	old := new_shared_text('before')
	output := Output{ kind: .success, input_path: Text{ present: true, value: 'root/a' }, old_text: [old.clone()], new_text: 'after', diff: 'diff' }
	replay(&tool, Input{ path: 'ignored', edits: []Edit{} }, output, events) or { panic(err) }
	assert fixture.replay.len == 1 && fixture.replay[0].input_path.value == 'root/a' && fixture.replay[0].new_text == 'after'
}

fn test_initial_title_and_owned_replay() {
	begin_case()
	title_replay_case()
	assert_case_released()
}

fn test_derived_json_clone_default_debug_and_schema() {
	begin_case()
	assert supports_input_streaming() && kind() == .edit && name == 'edit_file'
	text := '{"path":"root/a","edits":"[{\\"old_text\\":\\"a\\",\\"new_text\\":\\"b\\"}]","unknown":true}'
	input := input_deserialize(&text) or { panic(err) }
	cloned := input_clone(&input)
	assert cloned.path == 'root/a' && cloned.edits[0].old_text == 'a' && cloned.edits[0].new_text == 'b'
	encoded := input_serialize(&cloned) or { panic(err) }
	roundtrip := input_deserialize(&encoded) or { panic(err) }
	assert roundtrip.path == input.path && roundtrip.edits[0].new_text == 'b'
	for raw in ['{}', '{"path":"x"}', '{"path":null,"edits":[]}', '{"path":"x","edits":null}',
		'{"path":"x","edits":[{"old_text":1,"new_text":"x"}]}', '{"path":"x","edits":"\\"[]\\""}'] {
		if _ := input_deserialize(&raw) {
			assert false, 'accepted invalid full input ${raw}'
		}
	}
	for raw in ['{}', '{"path":null,"edits":null}', '{"edits":"null"}'] {
		partial := partial_deserialize(&raw) or { panic(err) }
		assert !partial.path.present && !partial.has_edits
	}
	partial_raw := '{"path":"x","edits":[{}, {"old_text":null,"new_text":""}]}'
	partial := partial_deserialize(&partial_raw) or { panic(err) }
	copy := partial_clone(&partial)
	assert copy.path.present && copy.has_edits && copy.edits.len == 2
	assert !copy.edits[0].old_text.present && copy.edits[1].new_text.present && copy.edits[1].new_text.value == ''
	selected := partial_path(&copy)
	assert selected.present && selected.value == 'x'
	defaulted := partial_default()
	assert !defaulted.path.present && !defaulted.has_edits && defaulted.edits.len == 0
	schema := input_schema()
	assert schema.name == 'EditFileToolInput' && schema.fields.len == 2 && schema.fields[0].required && schema.fields[1].required
	assert schema.description.contains('6-character field') && schema.fields[0].description.contains('~/.agents/skills')
	assert schema.edit_description.contains('Properly escape all text fields')
	assert schema.edit_fields[0].description.contains('fuzzy matching') && schema.edit_fields[1].description == 'The text to replace it with'
	debug_case(&input, &partial)
	assert_case_released()
}

fn test_serde_sequences_duplicate_keys_and_stringified_validation() {
	full_sequence := '["root/a", [["before", "after"]]]'
	full := input_deserialize(&full_sequence) or { panic(err) }
	assert full.path == 'root/a' && full.edits[0].old_text == 'before' && full.edits[0].new_text == 'after'
	partial_sequence := '["root/a", [[], ["a"], [null, "b"]]]'
	partial := partial_deserialize(&partial_sequence) or { panic(err) }
	assert partial.edits.len == 3 && !partial.edits[0].old_text.present && partial.edits[1].old_text.value == 'a' && partial.edits[2].new_text.value == 'b'
	for raw in ['[]', '[null]', '[null, null]'] {
		value := partial_deserialize(&raw) or { panic(err) }
		assert !value.path.present && !value.has_edits
	}
	for raw in ['["x"]', '["x", [], 3]', '{"path":"a","path":"b","edits":[]}'] {
		if _ := input_deserialize(&raw) {
			assert false, 'invalid direct Input accepted: ${raw}'
		}
	}
	duplicate_path := '{"path":"a","path":"b","edits":[]}'
	last := input_deserialize_value(&duplicate_path) or { panic(err) }
	assert last.path == 'b'
	last_partial := partial_deserialize(&duplicate_path) or { panic(err) }
	assert last_partial.path.value == 'b'
	if _ := partial_deserialize_direct(&duplicate_path) {
		assert false, 'duplicate direct PartialInput accepted'
	}
	duplicate_edits := '{"path":"x","edits":[{"old_text":"a","old_text":"b","new_text":"c"}]}'
	collapsed := input_deserialize(&duplicate_edits) or { panic(err) }
	assert collapsed.edits[0].old_text == 'b'
	stringified := '{"path":"x","edits":"[{\\"old_text\\":\\"a\\",\\"old_text\\":\\"b\\",\\"new_text\\":\\"c\\"}]"}'
	if _ := input_deserialize(&stringified) {
		assert false, 'duplicate stringified Edit accepted'
	}
	if _ := partial_deserialize(&stringified) {
		assert false, 'duplicate stringified PartialEdit accepted'
	}
	for raw in ['[1]', '[null, [], 3]', '{"edits":[[null,null,3]]}', '{"edits":[{"new_text":3}]}'] {
		if _ := partial_deserialize(&raw) {
			assert false, 'invalid partial sequence accepted: ${raw}'
		}
	}
}

fn debug_case(input &Input, partial &PartialInput) {
	host := mock_host()
	full := input_debug(input, &host) or { panic(err) }
	part := partial_debug(partial, &host) or { panic(err) }
	assert full == 'EditFileToolInput { path: "root/a", edits: [Edit { old_text: "a", new_text: "b" }] }'
	assert part == 'EditFileToolPartialInput { path: Some("x"), edits: Some([PartialEdit { old_text: None, new_text: None }, PartialEdit { old_text: None, new_text: Some("") }]) }'
	pretty := input_debug_pretty(input, &host) or { panic(err) }
	assert pretty == 'EditFileToolInput {\n    path: "root/a",\n    edits: [\n        Edit {\n            old_text: "a",\n            new_text: "b",\n        },\n    ],\n}'
	part_pretty := partial_debug_pretty(partial, &host) or { panic(err) }
	assert part_pretty == 'EditFileToolPartialInput {\n    path: Some(\n        "x",\n    ),\n    edits: Some(\n        [\n            PartialEdit {\n                old_text: None,\n                new_text: None,\n            },\n            PartialEdit {\n                old_text: None,\n                new_text: Some(\n                    "",\n                ),\n            },\n        ],\n    ),\n}'
	native_path := [u8(0xff)].bytestr()
	native_input := Input{ path: native_path.clone() }
	if _ := input_serialize(&native_input) {
		assert false, 'non-UTF-8 native path serialized as a Rust String'
	}
	native_debug := input_debug(&native_input, &host) or { panic(err) }
	assert native_debug == 'EditFileToolInput { path: native-path-debug-result, edits: [] }'
	invalid_json := '{"path":"${native_path}","edits":[]}'
	if _ := input_deserialize(&invalid_json) {
		assert false, 'invalid UTF-8 JSON accepted'
	}
}

fn retained_result() Native {
	host := mock_host()
	child := tracked(.session)
	return retain_native(&child, &host)
}

fn native_lifetime_case() {
	child := retained_result()
	assert fixture.released[fixture.service] == 0
	weak := downgrade_native(&child)
	copy := child.clone()
	assert native_count(&child) == 2
	consume_native(copy)
	assert native_count(&child) == 1
	upgraded := upgrade_native(&weak)
	assert upgraded.values.len == 1 && native_count(&child) == 2
}

fn returned_context() ContextSnapshot {
	tool := fixture_tool()
	return context_snapshot(&tool)
}

fn escaped_context_case() {
	context := returned_context()
	assert fixture.released[fixture.service] == 0
	assert context.project.len == 1 && native_count(&context.project[0]) == 1
	assert fixture.released[context.project[0].id] == 0
	thread_target := upgrade_native(&context.thread[0])
	assert thread_target.values.len == 0
}

fn missing_adapter_case() {
	host := Host{ static_context: true }
	request := Request{ op: .new_session }
	if _ := call(&host, &request) {
		assert false, 'missing adapter manufactured success'
	}
	if _ := validate_host(&Host{}) {
		assert false, 'ownerless nonstatic Host accepted'
	}
}

fn test_native_arc_weak_and_required_adapter_contracts() {
	begin_case()
	native_lifetime_case()
	assert_case_released()
	begin_case()
	escaped_context_case()
	assert_case_released()
	missing_adapter_case()
}

fn test_zz_resource_totals() {
	assert_case_released()
	assert fixture.total_created == fixture.total_released
	println('editfiletool: ${fixture.cases} scenarios; ${fixture.total_created} native acquisitions, ${fixture.total_released} final releases; callback contexts remained live')
}
