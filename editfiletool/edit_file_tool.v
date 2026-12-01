// SPDX-License-Identifier: GPL-3.0-or-later
module editfiletool

pub fn supports_input_streaming() bool { return true }

pub fn kind() ToolKind { return .edit }

// Rust's async move closure owns Arc<Self>, ToolInput, and ToolCallEventStream.
// Execution begins when the foreground GPUI adapter first polls the returned task.
pub fn run(tool Tool, input Native, event_stream Native) !Task {
	if input.kind != .input_stream || event_stream.kind != .event_stream {
		return error('run requires owned input and event streams')
	}
	return Task{ tools: [tool.clone()], input_streams: [input.clone()], event_streams: [event_stream.clone()] }
}

fn await_request(mut task Task, request Request) !Reply {
	tool := task.tools[0].clone()
	context := tool.context.get()
	if task.receivers.len > 0 {
		return poll_receiver(mut task, &context.host)
	}
	reply := call(&context.host, &request)!
	if reply.state == .pending {
		if reply.handles.len != 1 || reply.handles[0].kind != .receiver {
			return error('pending operation requires one owned receiver')
		}
		task.receivers = reply.handles.clone()
		task.requests = [request.clone()]
	}
	return reply.clone()
}

fn poll_receiver(mut task Task, host &Host) !Reply {
	native_reply := host.poll(host.context_id, &task.receivers[0])!
	reply := retain_reply(&native_reply, host)
	if reply.state == .pending {
		if reply.handles.len > 0 {
			if reply.handles.len != 1 || reply.handles[0].kind != .receiver {
				return error('pending poll requires one receiver')
			}
			task.receivers = reply.handles.clone()
		}
		return reply.clone()
	}
	task.receivers.clear()
	task.requests.clear()
	return reply.clone()
}

// The native futures::select! leaf must use unbiased selection when both futures
// are ready and must not consume the unselected input. Only this phase selects.
fn select_next(mut task Task) !Reply {
	return await_request(mut task, Request{ op: .select_next, contexts: task.tools.clone(), input_streams: task.input_streams.clone(), event_streams: task.event_streams.clone() })
}

fn log_error(tool &Tool, message string) {
	context := tool.context.get()
	request := Request{ op: .log_error, text: message.clone() }
	context.host.request(context.host.context_id, &request) or { return }
}

fn fail_stream(mut task Task, message string) {
	task.completed = false
	task.error = message.clone()
	task.phase = .finish
}

fn process_partial(mut task Task, partial &PartialInput) ! {
	if task.sessions.len == 0 { return }
	tool := task.tools[0].clone()
	context := tool.context.get()
	request := Request{ op: .process_edit, contexts: task.tools.clone(), sessions: task.sessions.clone(), event_streams: task.event_streams.clone(), partial: partial.clone() }
	reply := call(&context.host, &request)!
	if reply.state == .pending {
		return error('process_edit is synchronous and cannot return pending')
	}
	if reply.state == .failed {
		log_error(&tool, 'Failed to process edit: ${reply.text}')
		fail_stream(mut task, reply.text.clone())
	}
}

fn accept_partial(mut task Task, raw &string) ! {
	parsed := partial_deserialize(raw) or { return }
	path_complete := parsed.path.present && task.last_path.present && parsed.path.value == task.last_path.value
	task.last_path = parsed.path.clone()
	if task.sessions.len == 0 && path_complete {
		task.partial = parsed.clone()
		task.phase = .create_partial
		return
	}
	process_partial(mut task, &parsed)!
}

fn accept_payload(mut task Task, reply &Reply) ! {
	match reply.payload {
		.partial { accept_partial(mut task, &reply.text)! }
		.full {
			task.full = reply.input.clone()
			if task.sessions.len > 0 { task.phase = .finalize } else { task.phase = .create_full }
		}
		.invalid_json {
			log_error(&task.tools[0], 'Received invalid JSON: ${reply.text}')
			fail_stream(mut task, reply.text.clone())
		}
		.input_error { fail_stream(mut task, reply.text.clone()) }
		.cancelled { fail_stream(mut task, 'Edit cancelled by user') }
		.none { return error('select_next returned no selected payload') }
	}
}

fn create_session(mut task Task, from_partial bool) !bool {
	path := session_path(&task, from_partial)
	reply := await_request(mut task, Request{ op: .new_session, contexts: task.tools.clone(), event_streams: task.event_streams.clone(), path: path.clone(), mode: .edit, tool_name: name })!
	if reply.state == .pending { return false }
	if reply.state == .failed {
		log_error(&task.tools[0], 'Failed to create edit session: ${reply.text}')
		task.sessions.clear()
		fail_stream(mut task, reply.text.clone())
		return true
	}
	if reply.handles.len != 1 || reply.handles[0].kind != .session {
		return error('session construction requires one owned session')
	}
	task.sessions = reply.handles.clone()
	if from_partial {
		task.phase = .streaming
		partial := task.partial.clone()
		process_partial(mut task, &partial)!
		task.partial = PartialInput{}
	} else {
		task.phase = .finalize
	}
	return true
}

fn session_path(task &Task, partial bool) string {
	if partial { return task.partial.path.value.clone() }
	return task.full.path.clone()
}

fn finalize_session(mut task Task) !bool {
	reply := await_request(mut task, Request{ op: .finalize_edit, contexts: task.tools.clone(), event_streams: task.event_streams.clone(), sessions: task.sessions.clone(), edits: task.full.edits.clone() })!
	if reply.state == .pending { return false }
	if reply.state == .failed {
		log_error(&task.tools[0], 'Failed to finalize edit: ${reply.text}')
		fail_stream(mut task, reply.text.clone())
	} else {
		task.completed = true
		task.phase = .finish
	}
	return true
}

// Foreground lowering of process_streaming_edits. Ready awaits continue in the
// same executor turn. Creation/finalization awaits do not re-poll cancellation.
pub fn process_streaming_edits(mut task Task) !bool {
	for {
		match task.phase {
			.streaming {
				reply := select_next(mut task)!
				if reply.state == .pending { return false }
				if reply.state == .failed {
					return error('select_next must encode input errors as input_error payloads')
				}
				accept_payload(mut task, &reply)!
			}
			.create_partial {
				if !create_session(mut task, true)! { return false }
			}
			.create_full {
				if !create_session(mut task, false)! { return false }
			}
			.finalize {
				if !finalize_session(mut task)! { return false }
			}
			.finish {
				drop_stream_frame(mut task)
				return true
			}
			.await_output, .done { return error('stream processing is already complete') }
		}
	}
	return false
}

fn drop_stream_frame(mut task Task) {
	task.last_path = Text{}
	task.partial = PartialInput{}
	task.full = Input{}
}

// The source run closure awaits run_session after the streaming future. Its
// captured tool, input and events remain alive through this second await.
pub fn poll_run(mut task Task) !RunResult {
	if task.phase == .done {
		return error('completed task result was already taken')
	}
	if task.phase != .await_output {
		if !process_streaming_edits(mut task)! { return RunResult{} }
		task.phase = .await_output
	}
	reply := await_request(mut task, Request{ op: .run_session, contexts: task.tools.clone(), event_streams: task.event_streams.clone(), sessions: task.sessions.clone(), completed: task.completed, error: task.error.clone() })!
	if reply.state == .pending { return RunResult{} }
	if reply.state == .failed {
		return error('run_session must return its typed Result<Output, Output>')
	}
	validate_output(&reply.output)!
	if reply.output_ok != (reply.output.kind == .success) {
		return error('run_session result and output variants disagree')
	}
	result := RunResult{ ready: true, ok: reply.output_ok, output: reply.output.clone() }
	task.phase = .done
	// The source closure has completed. Release its captures, after the session.
	task.sessions.clear()
	task.input_streams.clear()
	task.event_streams.clear()
	task.tools.clear()
	task.error = ''
	return result
}

pub fn initial_title(tool &Tool, input TitleInput) !string {
	if input.parsed { return title_from_path(tool, &input.input.path) }
	partial := partial_deserialize(&input.raw) or { return default_ui_text }
	path := partial_path(&partial)
	if !path.present { return default_ui_text }
	trimmed := rust_trim(&path.value)
	if trimmed.len == 0 { return default_ui_text }
	return title_from_path(tool, &trimmed)
}

// The source |partial| partial.path.clone() closure owns its outgoing Option.
pub fn partial_path(partial &PartialInput) Text { return partial.path.clone() }

fn title_from_path(tool &Tool, path &string) !string {
	context := tool.context.get()
	request := Request{ op: .title_from_path, contexts: [tool.clone()], path: path.clone(), default_title: default_ui_text }
	reply := call(&context.host, &request)!
	if reply.state != .ready { return error('initial title adapter must complete synchronously') }
	return reply.text.clone()
}

pub fn replay(tool &Tool, input Input, output Output, event_stream Native) ! {
	_ = input.edits.len
	validate_output(&output)!
	if event_stream.kind != .event_stream { return error('replay requires an owned event stream') }
	context := tool.context.get()
	request := Request{ op: .replay_output, contexts: [tool.clone()], output: output.clone(), event_streams: [event_stream.clone()] }
	reply := call(&context.host, &request)!
	if reply.state == .failed { return error(reply.text) }
	if reply.state == .pending {
		return error('replay_output is synchronous and cannot return pending')
	}
}

pub fn validate_output(output &Output) ! {
	if output.kind == .success && (!output.input_path.present || output.old_text.len != 1) {
		return error('successful EditSessionOutput requires its path and one Arc old-text owner')
	}
}

fn rust_whitespace(r rune) bool {
	return r in [`\t`, `\n`, `\v`, `\f`, `\r`, ` `, rune(0x85), rune(0xa0), rune(0x1680), rune(0x2028),
		rune(0x2029), rune(0x202f), rune(0x205f), rune(0x3000)] || (r >= rune(0x2000) && r <= rune(0x200a))
}

fn rust_trim(text &string) string {
	runes := text.runes()
	mut start := 0
	mut end := runes.len
	for start < end && rust_whitespace(runes[start]) { start++ }
	for end > start && rust_whitespace(runes[end - 1]) { end-- }
	return runes[start..end].string()
}

pub fn example_summary() string {
	return 'edit_file: streamed partial paths, retained edit sessions, owned asynchronous completion'
}
