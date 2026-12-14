// SPDX-License-Identifier: GPL-3.0-or-later
module buffercodegen

// Polling is the explicit continuation of Rust's foreground/background tasks.
// A generation owns all captures while pending; Stop/drop destroys those leases.
pub fn (alternative &CodegenAlternative) poll() PollKind {
	core := alternative.core.get()
	lock core.data {
		if core.data.generation.len == 0 { return .done }
		mut generation := core.data.generation.pop()
		if generation.epoch != core.data.epoch { return .done }
		result := step_generation(&core.host, mut core.data, mut generation) or {
			if generation.phase == .text || (!generation.use_tools && generation.phase == .context) {
				finish_text(&core.host, mut core.data, mut generation, text(err.msg()))
			} else {
				finish_status(mut core.data, CodegenStatus{ kind: .error, message: err.msg() })
				generation.phase = .done
			}
			PollKind.done
		}
		if generation.phase != .done { core.data.generation << generation }
		return result
	}
}

fn step_generation(host &Host, mut state AlternativeState, mut generation Generation) !PollKind {
	core := host.core.get()
	if generation.phase == .context {
		if generation.delete_only {
			generation.phase = .text
		} else if !resolve_context(host, mut generation)! {
			return .pending
		}
	}
	if generation.phase == .text && generation.delete_only {
		generation.has_usage = true
		if generation.strip_spans {
			generation.stripper.finish()
			drain_filter(host, mut state, mut generation)!
		}
		finish_diff(host, mut state, mut generation)!
		finish_text(host, mut state, mut generation, Text{})
		return .done
	}
	if generation.stream.len == 0 { return error('generation has no stream') }
	poll := core.api.poll_stream(core.id, generation.stream[0].id())!
	if poll.kind == .pending { return .pending }
	if generation.phase == .preamble {
		if poll.kind == .done {
			if generation.failure_complete {
				finish_status(mut state, CodegenStatus{ kind: .done })
			} else {
				finish_status(mut state, CodegenStatus{ kind: .error, message: 'Inline assistant response ended without completing `rewrite_section` or `failure_message`' })
			}
			generation.phase = .done
			return .done
		}
		return preamble_event(host, mut state, mut generation, &poll.event)
	}
	if poll.kind == .done {
		if generation.use_tools && !generation.rewrite_state.is_input_complete {
			return error('Inline assistant response ended before completing `rewrite_section`')
		}
		if generation.strip_spans {
			generation.stripper.finish()
			drain_filter(host, mut state, mut generation)!
		}
		finish_diff(host, mut state, mut generation)!
		finish_text(host, mut state, mut generation, Text{})
		return .done
	}
	if generation.use_tools {
		remaining_event(host, mut state, mut generation, &poll.event)!
	} else {
		match poll.event.kind {
			.error {
				mark_latency(host, mut generation)
				return error(poll.event.text)
			}
			.text {
				if generation.strip_spans {
					generation.stripper.push(poll.event.text.clone())
					drain_filter(host, mut state, mut generation)!
				} else {
					accept_chunk(host, mut state, mut generation, &poll.event.text)!
				}
			}
			.usage_update {
				generation.usage = poll.event.usage
				generation.has_usage = true
			}
			else {}
		}
	}
	return .item
}

fn finish_status(mut state AlternativeState, status CodegenStatus) {
	state.status = status
	state.events << CodegenEvent.finished
	state.notifications++
}

fn preamble_event(host &Host, mut state AlternativeState, mut generation Generation, event &CompletionEvent) !PollKind {
	match event.kind {
		.start_message { generation.message_id = text(event.text.clone()) }
		.tool_use {
			output := process_tool_use(host, mut generation.rewrite_state, &event.tool)!
			match output.kind {
				.none {}
				.rewrite {
					if generation.failure_started {
						return error('Inline assistant called `rewrite_section` after `failure_message`')
					}
					// BEGIN adapted buffer_codegen L1476-L1476
					// Tool replacement text bypasses StripInvalidSpans; it is already the exact
					// replacement payload rather than a Markdown-wrapped text completion.
					// END adapted buffer_codegen
					generation.phase = .text
					generation.has_usage = true
					generation.started = now(host)
					initialize_text(host, mut state, mut generation)!
					accept_chunk(host, mut state, mut generation, &output.text)!
				}
				.failure {
					generation.failure_started = true
					generation.failure_complete = generation.failure_complete || output.is_input_complete
					if output.is_input_complete {
						state.failure = text(output.text.clone())
						state.notifications++
					}
				}
			}
		}
		.usage_update {
			generation.usage = event.usage
			generation.has_usage = true
		}
		.stop {
			if !generation.failure_complete {
				return error('Inline assistant stopped before completing `rewrite_section` or `failure_message` (${stop_debug(event)})')
			}
			if interrupted(event.stop_reason) {
				return error('Inline assistant response was interrupted (${stop_debug(event)})')
			}
			finish_status(mut state, CodegenStatus{ kind: .done })
			generation.phase = .done
			return .done
		}
		.tool_use_json_parse_error {
			return error('Invalid input for inline assistant tool `${event.tool_name}`: ${event.json_parse_error}')
		}
		.error { return error(event.text) }
		else {}
	}
	return .item
}

fn remaining_event(host &Host, mut state AlternativeState, mut generation Generation, event &CompletionEvent) ! {
	match event.kind {
		.tool_use {
			output := process_tool_use(host, mut generation.rewrite_state, &event.tool)!
			match output.kind {
				.rewrite { accept_chunk(host, mut state, mut generation, &output.text)! }
				.failure {
					return error('Inline assistant called `failure_message` after starting `rewrite_section`')
				}
				.none {}
			}
		}
		.usage_update {
			generation.usage = event.usage
			generation.has_usage = true
		}
		.tool_use_json_parse_error {
			return error('Invalid input for inline assistant tool `${event.tool_name}`: ${event.json_parse_error}')
		}
		.stop {
			if !generation.rewrite_state.is_input_complete {
				return error('Inline assistant stopped before completing `rewrite_section` (${stop_debug(event)})')
			}
			if interrupted(event.stop_reason) {
				return error('Inline assistant response was interrupted (${stop_debug(event)})')
			}
		}
		.error { return error(event.text) }
		else {}
	}
}

fn process_tool_use(host &Host, mut state RewriteState, tool &ToolUse) !ToolOutput {
	if tool.name != rewrite_section_tool_name && tool.name != failure_message_tool_name {
		return ToolOutput{}
	}
	core := host.core.get()
	input := core.api.parse_tool_input(core.id, tool) or {
		if !tool.is_input_complete { return ToolOutput{} }
		return error('invalid input for `${tool.name}` tool: ${err.msg()}')
	}
	if tool.name == failure_message_tool_name {
		return ToolOutput{ kind: .failure, text: input, is_input_complete: tool.is_input_complete }
	}
	if state.present && state.tool_use_id != tool.id {
		return error('Inline assistant called `rewrite_section` multiple times')
	}
	if !state.present {
		state.present = true
		state.tool_use_id = tool.id.clone()
	}
	if state.chars_read > input.len || !is_boundary(&input, state.chars_read) {
		return ToolOutput{}
	}
	chunk := input[state.chars_read..].clone()
	state.chars_read = input.len
	state.is_input_complete = state.is_input_complete || tool.is_input_complete
	return ToolOutput{ kind: .rewrite, text: chunk }
}

fn interrupted(reason StopReason) bool { return reason == .max_tokens || reason == .refusal }

fn stop_debug(event &CompletionEvent) string {
	return match event.stop_reason {
		.end_turn { 'EndTurn' }
		.tool_use { 'ToolUse' }
		.max_tokens { 'MaxTokens' }
		.refusal { 'Refusal(${event.stop_detail})' }
		.other { event.stop_detail.clone() }
	}
}

fn initialize_text(host &Host, mut state AlternativeState, mut generation Generation) ! {
	// Resolve anchors against a fresh snapshot: saving and formatting while the
	// editor loses focus may have changed the document since generation began.
	// BEGIN adapted buffer_codegen L667-L669
	// Refresh the snapshot and resolve both anchors again before reading selected
	// text. Losing editor focus can save and reformat the document in the meantime,
	// as described in https://github.com/zed-industries/zed/issues/39088.
	// END adapted buffer_codegen
	state.snapshot = snapshot(host, &state.buffer)!
	start := state.snapshot.resolve(state.range.start)!
	end := state.snapshot.resolve(state.range.end)!
	state.range = AnchorRange{ start: state.snapshot.anchor(start, .right)!, end: state.snapshot.anchor(end, .right)! }
	generation.snapshot = state.snapshot.clone()
	generation.selected = state.snapshot.content[start..end].clone()
	state.selected_text = text(generation.selected.clone())
	generation.selection_start = state.snapshot.point(state.range.start)!
	core := host.core.get()
	// Begin with the first selected line's suggested indentation, falling back
	// to its actual indentation when the adapter reports no language suggestion.
	// BEGIN adapted buffer_codegen L683-L683
	// Begin with the indentation suggested for the first selected line, falling
	// back to that line's actual indentation when no suggestion is available.
	// END adapted buffer_codegen
	generation.suggested_indent = core.api.suggested_indent(core.id, state.snapshot.lease.id(), generation.selection_start.row) or {
		line_indent(&state.snapshot.content, generation.selection_start.row)!
	}
	// With no initial space indentation, inspect subsequent selected lines and
	// prefer tabs if any line uses them.
	// BEGIN adapted buffer_codegen L690-L694
	// If the first line has no space indentation, inspect the following selected
	// lines. Prefer tab indentation when any selected line uses tabs.
	// END adapted buffer_codegen
	if generation.suggested_indent.len == 0 && generation.suggested_indent.kind == .space {
		last := state.snapshot.point(state.range.end)!.row
		for row in generation.selection_start.row .. last + 1 {
			indent := line_indent(&state.snapshot.content, row)!
			if indent.kind == .tab {
				generation.suggested_indent.kind = .tab
				break
			}
		}
	}
	language := core.api.language_at(core.id, state.snapshot.lease.id(), state.range.start)!
	generation.language_name = language.name.clone()
	state.diff = Diff{}
	state.status = CodegenStatus{ kind: .pending }
	generation.edit_start = start
	generation.request_started = now(host)
	diff_id := core.api.new_diff(core.id, &generation.selected)!
	generation.diff_engine << resource(host.clone(), .diff, diff_id)
	state.notifications++
}

fn mark_latency(host &Host, mut generation Generation) {
	if !generation.response_latency.present {
		generation.response_latency = Seconds{ present: true, value: now(host) - generation.request_started }
	}
}

fn drain_filter(host &Host, mut state AlternativeState, mut generation Generation) ! {
	for {
		item := generation.stripper.poll_next()
		if item.kind != .item { return }
		if item.error.present {
			mark_latency(host, mut generation)
			return error(item.error.value)
		}
		accept_chunk(host, mut state, mut generation, &item.text)!
	}
}

fn accept_chunk(host &Host, mut state AlternativeState, mut generation Generation, chunk &string) ! {
	mark_latency(host, mut generation)
	generation.completion += *chunk
	lines := chunk.split('\n')
	for index, line in lines {
		generation.new_text += line
		if generation.line_indent < 0 {
			non_whitespace := first_non_whitespace_byte(&generation.new_text)
			if non_whitespace >= 0 {
				generation.line_indent = non_whitespace
				if generation.base_indent < 0 { generation.base_indent = non_whitespace }
				delta := generation.line_indent - generation.base_indent
				mut corrected := imax(0, generation.suggested_indent.len + delta)
				if generation.first_line {
					corrected = imax(0, corrected - generation.selection_start.column)
				}
				indent := if generation.suggested_indent.kind == .tab { '\t' } else { ' ' }
				generation.new_text = indent.repeat(corrected) + generation.new_text[generation.line_indent..]
			}
		}
		if generation.line_indent >= 0 {
			chunk_text := generation.new_text.clone()
			push_diff(host, mut state, mut generation, &chunk_text, false)!
			generation.new_text = ''
		}
		if index + 1 < lines.len {
			newline := '\n'
			push_diff(host, mut state, mut generation, &newline, false)!
			// BEGIN adapted buffer_codegen L817-L818
			// An empty line may leave its leading whitespace buffered. Clear that buffer
			// at the newline so it cannot become indentation for the following line.
			// END adapted buffer_codegen
			if generation.line_indent < 0 {
				// An empty line's pending leading whitespace must not become
				// indentation for the following line.
				generation.new_text = ''
			}
			generation.line_indent = -1
			generation.first_line = false
		}
	}
}

fn push_diff(host &Host, mut state AlternativeState, mut generation Generation, value &string, finish bool) ! {
	if generation.diff_engine.len == 0 { return error('generation has no StreamingDiff') }
	core := host.core.get()
	batch := core.api.push_diff(core.id, generation.diff_engine[0].id(), value, finish)!
	apply_diff_batch(host, mut state, mut generation, &batch)!
}

fn finish_diff(host &Host, mut state AlternativeState, mut generation Generation) ! {
	remaining := generation.new_text.clone()
	push_diff(host, mut state, mut generation, &remaining, true)!
}

fn finish_text(host &Host, mut state AlternativeState, mut generation Generation, failure Text) {
	core := host.core.get()
	mut error_message := failure.clone()
	core.api.telemetry(core.id, &Telemetry{
		name:             'Assistant Responded'
		kind:             'inline'
		phase:            'response'
		session_id:       state.session_id.clone()
		model:            generation.model.telemetry_id.clone()
		model_provider:   generation.model.provider_id.clone()
		language_name:    generation.language_name.clone()
		message_id:       generation.message_id.clone()
		response_latency: generation.response_latency
		error_message:    failure.clone()
	})
	core.api.anthropic_report(core.id, &generation.model, &AnthropicEvent{
		language_name: generation.language_name.clone()
		message_id:    generation.message_id.clone()
	})
	// Streaming's provisional line diff may look unlike a regular diff. Rebuild
	// the ordinary diff after no more hunks can arrive, even if streaming failed.
	// BEGIN adapted buffer_codegen L907-L909
	// After the streaming edit queue ends, replace the provisional line diff with
	// a regular diff of the complete buffers. Wait for that diff even if the stream
	// failed; there are no further streaming hunks that could race with it.
	// END adapted buffer_codegen
	reapply_batch_diff(host, mut state) or {
		if !error_message.present { error_message = text(err.msg()) }
	}
	if !generation.use_tools && generation.stream.len > 0 {
		read_metadata(host, mut generation) or {
			if !error_message.present { error_message = text(err.msg()) }
		}
	}
	state.message_id = generation.message_id.clone()
	state.last_equal_ranges.clear()
	state.status = if error_message.present {
		CodegenStatus{ kind: .error, message: error_message.value.clone() }
	} else {
		CodegenStatus{ kind: .done }
	}
	state.elapsed_time = Seconds{ present: true, value: now(host) - generation.started }
	state.completion = text(generation.completion.clone())
	if generation.has_usage {
		core.api.telemetry(core.id, &Telemetry{
			name:           'Inline Assistant Completion'
			model:          generation.model.telemetry_id.clone()
			model_provider: generation.model.provider_id.clone()
			usage:          generation.usage
		})
	}
	state.events << CodegenEvent.finished
	state.notifications++
	generation.phase = .done
}

fn imax(a int, b int) int { return if a > b { a } else { b } }

fn rust_whitespace(value rune) bool {
	return value in [rune(0x09), 0x0a, 0x0b, 0x0c, 0x0d, 0x20, 0x85, 0xa0, 0x1680, 0x2028, 0x2029,
		0x202f, 0x205f, 0x3000] || (value >= 0x2000 && value <= 0x200a)
}

fn first_non_whitespace_byte(value &string) int {
	mut offset := 0
	for character in value.runes() {
		if !rust_whitespace(character) { return offset }
		offset += character.str().len
	}
	return -1
}

fn trim_rust_whitespace(value &string) string {
	mut start := 0
	mut end := 0
	mut offset := 0
	mut found := false
	for character in value.runes() {
		if !rust_whitespace(character) {
			if !found {
				start = offset
				found = true
			}
			end = offset + character.str().len
		}
		offset += character.str().len
	}
	return (*value)[start..end].clone()
}
