// SPDX-License-Identifier: GPL-3.0-or-later
// vtest vflags: -ownership -enable-globals
module buffercodegen

import json2

struct FixtureSnapshot implements IClone {
	content string
	version u64
}

struct FixtureChange implements Copy {
	version u64
	start   int
	end     int
	length  int
}

struct FixtureDiff implements IClone {
mut:
	old string
	new string
}

struct CodegenFixture {
mut:
	content            string
	version            u64
	ids                u64 = 100
	snapshots          map[u64]FixtureSnapshot
	changes            []FixtureChange
	diffs              map[u64]FixtureDiff
	operations         []string
	before_transaction string
	transactions       map[u64]string
	transaction        u64
	edited             bool
	requests           []Request
	events             []CompletionPoll
	context_pending    bool
	context            []string
	models             []Model
	settings           Settings
	telemetry          []Telemetry
	anthropic          int
	releases           []string
	host_drops         int
	notifications      int
	emitted            []CodegenEvent
	batch_diff_calls   int
	clock              f64
}

__global codegen_fixture CodegenFixture

fn reset_fixture(content string) {
	codegen_fixture = CodegenFixture{ content: content, settings: Settings{ use_streaming_tools: true, has_temperature: true, temperature: 0.4 } }
}

fn fixture_snapshot(_ u64, _ u64) !NativeSnapshot {
	codegen_fixture.ids++
	id := codegen_fixture.ids
	codegen_fixture.snapshots[id] = FixtureSnapshot{ content: codegen_fixture.content.clone(), version: codegen_fixture.version }
	return NativeSnapshot{ id: id, text: codegen_fixture.content.clone() }
}

fn fixture_resolve(_ u64, id u64, anchor Anchor) !int {
	if id !in codegen_fixture.snapshots { return error('missing snapshot') }
	snapshot := codegen_fixture.snapshots[id].clone()
	mut offset := anchor.offset
	for change in codegen_fixture.changes {
		if change.version <= anchor.version || change.version > snapshot.version { continue }
		if offset > change.end {
			offset += change.length - (change.end - change.start)
		} else if offset >= change.start {
			offset = change.start + if anchor.bias == .right { change.length } else { 0 }
		}
	}
	return offset
}

fn fixture_anchor(_ u64, id u64, offset int, bias Bias) !Anchor {
	if id !in codegen_fixture.snapshots { return error('missing snapshot') }
	snapshot := codegen_fixture.snapshots[id].clone()
	return Anchor{ buffer_id: 1, version: snapshot.version, offset: offset, bias: bias }
}

fn fixture_location(id u64, snapshot_id u64, anchor Anchor) !BufferLocation {
	return BufferLocation{ buffer_id: anchor.buffer_id, offset: fixture_resolve(id, snapshot_id, anchor)! }
}

fn fixture_language(_ u64, _ u64, _ Anchor) !Language { return Language{ name: text('V') } }

fn fixture_old(_ u64, _ u64, _ AnchorRange) !u64 { return 2 }

fn fixture_old_language(_ u64, _ u64) !Text { return text('V') }

fn fixture_indent(_ u64, _ u64, _ int) !Indent { return error('no language suggestion') }

fn fixture_settings(_ u64, _ &Model) Settings { return codegen_fixture.settings }

fn fixture_models(_ u64) []Model { return codegen_fixture.models.clone() }

fn fixture_provider(_ u64, _ &Model) ! {}

fn fixture_prompt(_ u64, _ u64, tools bool, prompt &string, language &Text, buffer u64, range OffsetRange) !string {
	assert language.value == 'V'
	assert buffer == 1
	return if tools { 'system rewrite ${range.start}..${range.end}' } else { 'rewrite: ${*prompt}' }
}

fn fixture_schema(_ u64, name &string) !string { return '{"name":"${*name}"}' }

fn fixture_parse(_ u64, tool &ToolUse) !string {
	if tool.name == rewrite_section_tool_name {
		value := json2.decode[RewriteSectionInput](tool.input_json)!
		return value.replacement_text.clone()
	}
	value := json2.decode[FailureMessageInput](tool.input_json)!
	return value.message.clone()
}

fn fixture_context(_ u64, _ u64) !ContextPoll {
	if codegen_fixture.context_pending { return ContextPoll{ kind: .pending } }
	return ContextPoll{ kind: .done, content: codegen_fixture.context.clone() }
}

fn fixture_open(_ u64, _ &Model, request &Request, _ bool) !u64 {
	codegen_fixture.requests << request.clone()
	return 3
}

fn fixture_poll(_ u64, _ u64) !CompletionPoll {
	if codegen_fixture.events.len == 0 { return CompletionPoll{ kind: .done } }
	return codegen_fixture.events.pop_left()
}

fn fixture_metadata(_ u64, _ u64) !StreamMetadata {
	return StreamMetadata{ message_id: text('msg'), has_usage: true, usage: TokenUsage{ input_tokens: 12, output_tokens: 8 } }
}

fn fixture_new_diff(_ u64, old &string) !u64 {
	codegen_fixture.ids++
	id := codegen_fixture.ids
	codegen_fixture.diffs[id] = FixtureDiff{ old: old.clone() }
	return id
}

fn fixture_diff(_ u64, id u64, value &string, finish bool) !DiffBatch {
	mut diff := codegen_fixture.diffs[id].clone()
	diff.new += *value
	codegen_fixture.diffs[id] = diff.clone()
	if !finish { return DiffBatch{} }
	return DiffBatch{
		char_operations: [
			CharOperation{ kind: .delete, bytes: diff.old.len },
			CharOperation{ kind: .insert, text: diff.new.clone() },
		]
	}
}

fn fixture_line_diff(_ u64, old &string, new &string) ![]LineChange {
	codegen_fixture.batch_diff_calls++
	if *old == *new { return []LineChange{} }
	return [LineChange{ old_rows: OffsetRange{ end: old.split('\n').len }, new_rows: OffsetRange{ end: new.split('\n').len } }]
}

fn fixture_finalize(_ u64, _ u64) ! { codegen_fixture.operations << 'finalize' }

fn fixture_start(_ u64, _ u64) ! {
	codegen_fixture.operations << 'start'
	codegen_fixture.before_transaction = codegen_fixture.content.clone()
	codegen_fixture.edited = false
}

fn fixture_edit(_ u64, _ u64, edits &[]Edit) ! {
	codegen_fixture.operations << 'edit'
	if edits.len == 0 { return }
	// The dependency applies one simultaneous edit batch against old anchors.
	mut index := edits.len - 1
	for index >= 0 {
		edit := &(*edits)[index]
		start := edit.range.start.offset
		end := edit.range.end.offset
		codegen_fixture.content = codegen_fixture.content[..start] + edit.text + codegen_fixture.content[end..]
		codegen_fixture.version++
		codegen_fixture.changes << FixtureChange{ version: codegen_fixture.version, start: start, end: end, length: edit.text.len }
		index--
	}
	codegen_fixture.edited = true
}

fn fixture_end(_ u64, _ u64) !Number {
	codegen_fixture.operations << 'end_agent'
	if !codegen_fixture.edited { return Number{} }
	codegen_fixture.transaction++
	codegen_fixture.transactions[codegen_fixture.transaction] = codegen_fixture.before_transaction.clone()
	return number(codegen_fixture.transaction)
}

fn fixture_merge(_ u64, _ u64, _ u64, _ u64) ! { codegen_fixture.operations << 'merge' }

fn fixture_undo(_ u64, _ u64, id u64) ! {
	codegen_fixture.operations << 'undo'
	codegen_fixture.content = codegen_fixture.transactions[id].clone()
	codegen_fixture.version = 0
	codegen_fixture.changes.clear()
}

fn fixture_forget(_ u64, _ u64, _ u64) ! { codegen_fixture.operations << 'forget' }

fn fixture_preview(_ u64, _ u64) ! { codegen_fixture.operations << 'preview' }

fn fixture_subscription(_ u64, _ u64) !u64 {
	codegen_fixture.ids++
	return codegen_fixture.ids
}

fn fixture_alternative_subscription(_ u64, _ &CodegenAlternative, _ bool) !u64 {
	codegen_fixture.ids++
	return codegen_fixture.ids
}

fn fixture_telemetry(_ u64, event &Telemetry) { codegen_fixture.telemetry << event.clone() }

fn fixture_anthropic(_ u64, _ &Model, _ &AnthropicEvent) { codegen_fixture.anthropic++ }

fn fixture_clock(_ u64) f64 {
	codegen_fixture.clock += 0.1
	return codegen_fixture.clock
}

fn fixture_notify(_ u64) { codegen_fixture.notifications++ }

fn fixture_emit(_ u64, event CodegenEvent) { codegen_fixture.emitted << event }

fn fixture_release(_ u64, kind ResourceKind, id u64) { codegen_fixture.releases << '${kind}:${id}' }

fn fixture_host_drop(_ u64) { codegen_fixture.host_drops++ }

fn fixture_host() Host {
	return new_host(1, NativeApi{
		snapshot:              fixture_snapshot
		resolve_anchor:        fixture_resolve
		anchor_at:             fixture_anchor
		point_to_buffer:       fixture_location
		language_at:           fixture_language
		old_buffer:            fixture_old
		old_language:          fixture_old_language
		suggested_indent:      fixture_indent
		settings:              fixture_settings
		alternative_models:    fixture_models
		provider_for_model:    fixture_provider
		prompt:                fixture_prompt
		tool_schema:           fixture_schema
		parse_tool_input:      fixture_parse
		poll_context:          fixture_context
		open_stream:           fixture_open
		poll_stream:           fixture_poll
		stream_metadata:       fixture_metadata
		new_diff:              fixture_new_diff
		push_diff:             fixture_diff
		line_diff:             fixture_line_diff
		finalize_transaction:  fixture_finalize
		start_transaction:     fixture_start
		edit:                  fixture_edit
		end_agent_transaction: fixture_end
		merge_transactions:    fixture_merge
		undo_transaction:      fixture_undo
		forget_transaction:    fixture_forget
		refresh_preview:       fixture_preview
		subscribe_buffer:      fixture_subscription
		subscribe_alternative: fixture_alternative_subscription
		telemetry:             fixture_telemetry
		anthropic_report:      fixture_anthropic
		now:                   fixture_clock
		notify:                fixture_notify
		emit:                  fixture_emit
		release_resource:      fixture_release
		release:               fixture_host_drop
	})
}

fn fixture_alternative(active bool, start int, end int) CodegenAlternative {
	host := fixture_host()
	return new_alternative(resource(host.clone(), .buffer, 1), AnchorRange{
		start: Anchor{ buffer_id: 1, offset: start, bias: .left }
		end:   Anchor{ buffer_id: 1, offset: end, bias: .right }
	}, active, resource(host.clone(), .prompt_builder, 4), 'session', host.clone()) or { panic(err) }
}

fn model(tools bool) Model {
	return Model{ id: 'm', provider_id: 'p', telemetry_id: 'telemetry', supports_streaming_tools: tools, supports_any_tool_choice: true }
}

fn event(value CompletionEvent) CompletionPoll {
	return CompletionPoll{ kind: .item, event: value }
}

fn tool(id string, name string, value string, complete bool) CompletionPoll {
	return event(CompletionEvent{ kind: .tool_use, tool: ToolUse{ id: id, name: name, input_json: value, is_input_complete: complete } })
}

fn pump(alternative &CodegenAlternative) {
	for _ in 0 .. 100 {
		if alternative.poll() == .done { return }
	}
	panic('generation did not finish')
}

fn test_filter_arbitrary_two_boundaries() {
	inputs := ['```v\nhello<|CURSOR|>\n```', 'alpha\nbeta', '<|CURSOR|>body', '```\n\n  x\n```']
	expected := ['hello', 'alpha\nbeta', 'body', '\n  x']
	for case_index, input in inputs {
		for first in 0 .. input.len + 1 {
			for second in first .. input.len + 1 {
				mut filter := new_strip_invalid_spans()
				mut result := ''
				chunks := [input[..first].clone(), input[first..second].clone(),
					input[second..].clone()]
				for chunk in chunks {
					filter.push(chunk.clone())
					for {
						item := filter.poll_next()
						if item.kind != .item { break }
						result += item.text
					}
				}
				filter.finish()
				for {
					item := filter.poll_next()
					if item.kind == .done { break }
					assert item.kind == .item
					result += item.text
				}
				assert result == expected[case_index], '${first},${second}: ${result}'
			}
		}
	}
}

fn test_filter_pending_error_and_original_eof_line() {
	mut filter := new_strip_invalid_spans()
	filter.push('abc<|CURSOR|>`')
	assert filter.poll_next().kind == .pending
	filter.finish()
	assert filter.poll_next().text == 'abc<|CURSOR|>`'
	assert filter.poll_next().kind == .done
	mut error_filter := new_strip_invalid_spans()
	error_filter.push('``')
	assert error_filter.poll_next().kind == .pending
	error_filter.push_error('network')
	assert error_filter.poll_next().error.value == 'network'
}

fn test_text_indentation_context_telemetry_and_undo() {
	reset_fixture('    old\n    body')
	codegen_fixture.context = ['reference']
	codegen_fixture.context_pending = true
	codegen_fixture.events = [
		event(CompletionEvent{ kind: .text, text: '```v\n  one\n ' }),
		event(CompletionEvent{ kind: .text, text: ' \n    two\n```' }),
	]
	alternative := fixture_alternative(true, 4, codegen_fixture.content.len)
	host := fixture_host()
	alternative.start('replace', resource(host.clone(), .context, 7), model(false)) or { panic(err) }
	assert alternative.poll() == .pending
	assert codegen_fixture.requests.len == 0
	codegen_fixture.context_pending = false
	pump(&alternative)
	assert alternative.status().kind == .done, alternative.status().message
	assert codegen_fixture.content == '    one\n\n      two', codegen_fixture.content
	assert alternative.current_completion().value == '  one\n  \n    two'
	assert codegen_fixture.requests[0].messages[0].content == ['reference', 'rewrite: replace']
	assert codegen_fixture.telemetry.len == 2
	assert codegen_fixture.telemetry[0].response_latency.present
	assert codegen_fixture.telemetry[1].usage.output_tokens == 8
	assert codegen_fixture.anthropic == 1
	assert codegen_fixture.operations[0..4] == ['finalize', 'start', 'edit', 'end_agent']
	alternative.undo() or { panic(err) }
	assert codegen_fixture.content == '    old\n    body'
	assert codegen_fixture.operations.last() == 'preview'
}

fn test_delete_bypasses_context_but_requires_provider_and_finishes() {
	reset_fixture('before')
	alternative := fixture_alternative(true, 0, 6)
	host := fixture_host()
	codegen_fixture.context_pending = true
	alternative.start('\u00a0DELETE\u3000', resource(host.clone(), .context, 7), model(false)) or { panic(err) }
	pump(&alternative)
	assert codegen_fixture.requests.len == 0
	assert codegen_fixture.content == ''
	assert alternative.status().kind == .done, alternative.status().message
	assert alternative.current_completion().value == ''
}

fn test_tool_incremental_utf8_and_usage() {
	reset_fixture('old')
	codegen_fixture.events = [
		event(CompletionEvent{ kind: .start_message, text: 'tool-msg' }),
		tool('a', rewrite_section_tool_name, '{', false),
		tool('a', rewrite_section_tool_name, '{"replacement_text":"é"}', false),
		tool('a', rewrite_section_tool_name, '{"replacement_text":"é!"}', true),
		event(CompletionEvent{ kind: .usage_update, usage: TokenUsage{ input_tokens: 20, output_tokens: 10 } }),
		event(CompletionEvent{ kind: .stop, stop_reason: .end_turn }),
	]
	alternative := fixture_alternative(true, 0, 3)
	host := fixture_host()
	alternative.start('change', resource(host.clone(), .context, 0), model(true)) or { panic(err) }
	pump(&alternative)
	assert alternative.status().kind == .done, alternative.status().message
	assert codegen_fixture.content == 'é!'
	assert alternative.current_completion().value == 'é!'
	assert alternative.message_id().value == 'tool-msg'
	assert codegen_fixture.requests[0].tools.len == 2
	assert codegen_fixture.requests[0].tool_choice_any
	assert !codegen_fixture.requests[0].thinking_allowed
	assert codegen_fixture.telemetry.last().usage.input_tokens == 20
}

fn test_tool_failures_ordering_and_eof() {
	cases := [
		[tool('a', rewrite_section_tool_name, '{"replacement_text":"a"}', true),
			tool('b', rewrite_section_tool_name, '{"replacement_text":"ab"}', true)],
		[tool('f', failure_message_tool_name, '{"message":"no"}', false),
			tool('a', rewrite_section_tool_name, '{"replacement_text":"a"}', true)],
		[tool('a', rewrite_section_tool_name, '{"replacement_text":"a"}', true),
			tool('f', failure_message_tool_name, '{"message":"no"}', true)],
		[tool('a', rewrite_section_tool_name, '{"replacement_text":"a"}', false)],
		[tool('a', rewrite_section_tool_name, '{"replacement_text":"a"}', true),
			event(CompletionEvent{ kind: .stop, stop_reason: .max_tokens })],
		[tool('f', failure_message_tool_name, '{"message":"no"}', true),
			event(CompletionEvent{ kind: .stop, stop_reason: .refusal })],
		[tool('a', rewrite_section_tool_name, '{', true)],
	]
	expected := ['multiple times', 'after `failure_message`', 'after starting `rewrite_section`',
		'ended before completing', 'interrupted', 'interrupted', 'invalid input']
	for index, events in cases {
		reset_fixture('old')
		codegen_fixture.events = events.clone()
		alternative := fixture_alternative(true, 0, 3)
		host := fixture_host()
		alternative.start('change', resource(host.clone(), .context, 0), model(true)) or { panic(err) }
		pump(&alternative)
		assert alternative.status().kind == .error
		assert alternative.status().message.contains(expected[index]), alternative.status().message
	}
}

fn test_failure_tool_done_without_editing_and_stop_cancellation() {
	reset_fixture('old')
	codegen_fixture.events = [tool('f', failure_message_tool_name, '{"message":"ask"}', true)]
	alternative := fixture_alternative(true, 0, 3)
	host := fixture_host()
	alternative.start('change', resource(host.clone(), .context, 0), model(true)) or { panic(err) }
	pump(&alternative)
	assert alternative.failure().value == 'ask'
	assert alternative.status().kind == .done, alternative.status().message
	assert codegen_fixture.content == 'old'
	assert codegen_fixture.batch_diff_calls == 0
	codegen_fixture.events = [CompletionPoll{ kind: .pending }]
	alternative.start('change', resource(host.clone(), .context, 0), model(true)) or { panic(err) }
	assert alternative.poll() == .pending
	alternative.stop()
	assert alternative.poll() == .done
	assert alternative.status().kind == .idle
	assert 'stream:3' in codegen_fixture.releases
}

fn test_stream_error_runs_batch_diff_and_captures_completion() {
	reset_fixture('old')
	codegen_fixture.events = [event(CompletionEvent{ kind: .text, text: 'new' }),
		event(CompletionEvent{ kind: .error, text: 'network' })]
	alternative := fixture_alternative(true, 0, 3)
	host := fixture_host()
	alternative.handle_stream(model(false), false, resource(host.clone(), .stream, 3)) or { panic(err) }
	pump(&alternative)
	assert alternative.status().kind == .error
	assert alternative.status().message == 'network'
	assert alternative.current_completion().value == 'new'
	assert codegen_fixture.batch_diff_calls == 1
	assert codegen_fixture.telemetry[0].error_message.value == 'network'
}

fn test_arc_clone_weak_and_drop_release_native_owners() {
	reset_fixture('old')
	mut alternative := fixture_alternative(false, 0, 3)
	weak := alternative.downgrade()
	mut other := alternative.clone()
	assert alternative.strong_count() == 2
	alternative.drop()
	assert weak_alive(&weak)
	other.drop()
	assert !weak_alive(&weak)
	assert 'buffer:1' in codegen_fixture.releases
	assert 'old_buffer:2' in codegen_fixture.releases
	assert 'prompt_builder:4' in codegen_fixture.releases
	assert codegen_fixture.host_drops == 1, codegen_fixture.releases.str()
}

fn weak_alive(weak &WeakAlternative) bool {
	value := weak.upgrade() or { return false }
	return value.strong_count() > 0
}
