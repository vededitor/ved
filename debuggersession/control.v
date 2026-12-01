// SPDX-License-Identifier: GPL-3.0-or-later
module debuggersession

pub fn pause_thread(session &Session, thread_id ThreadId) {
	task := request(session, new_command(.pause, Arguments{ thread_id: thread_id.value }, false), .empty)
	detach_task(task)
}

pub fn restart_stack_frame(session &Session, frame_id u64) {
	task := request(session, new_command(.restart_stack_frame, Arguments{ frame_id: OptU64{ present: true, value: frame_id } }, false), .empty)
	detach_task(task)
}

fn continue_execution_state(mut state State, thread_id ThreadId, single_thread OptBool, host &Host, target &WeakSession) {
	select_history_state(mut state, OptU64{}, host, target)
	thread_states_process_continue(mut state.active_snapshot.thread_states, thread_id)
	task := request_inner(&state, new_command(.continue_command, Arguments{ thread_id: thread_id.value, single_thread: single_thread }, false), .continue_command, host, target, Natives{})
	detach_task(task)
}

pub fn continue_execution(session &Session, thread_id ThreadId, single_thread OptBool) {
	core := session.core.get()
	target := downgrade_session(session)
	lock core.storage {
		continue_execution_state(mut core.storage.values[0], thread_id, single_thread, &core.host, &target)
	}
}

pub fn continue_program(session &Session, thread_id ThreadId) {
	continue_execution(session, thread_id, OptBool{})
}

pub fn continue_thread(session &Session, thread_id ThreadId) {
	core := session.core.get()
	target := downgrade_session(session)
	lock core.storage {
		if !opt_false(core.storage.values[0].capabilities.supports_single_thread_execution_requests) {
			return
		}
		continue_execution_state(mut core.storage.values[0], thread_id, OptBool{ present: true, value: true }, &core.host, &target)
	}
}

fn step_execution(session &Session, thread_id ThreadId, granularity Granularity, kind CommandKind) {
	core := session.core.get()
	target := downgrade_session(session)
	lock core.storage {
		step_execution_state(mut core.storage.values[0], thread_id, granularity, kind, &core.host, &target)
	}
}

fn step_execution_state(mut state State, thread_id ThreadId, granularity Granularity, kind CommandKind, host &Host, target &WeakSession) {
	select_history_state(mut state, OptU64{}, host, target)
	mut supported_granularity := []Granularity{}
	if opt_false(state.capabilities.supports_stepping_granularity) {
		supported_granularity << granularity
	}
	command := new_command(kind, Arguments{ thread_id: thread_id.value, granularity: supported_granularity.clone(), single_thread: state.capabilities.supports_single_thread_execution_requests }, false)
	thread_states_process_step(mut state.active_snapshot.thread_states, thread_id)
	task := request_inner(&state, command, .step, host, target, Natives{})
	detach_task(task)
}

pub fn step_over(session &Session, thread_id ThreadId, granularity Granularity) {
	step_execution(session, thread_id, granularity, .next)
}

pub fn step_in(session &Session, thread_id ThreadId, granularity Granularity) {
	step_execution(session, thread_id, granularity, .step_in)
}

pub fn step_out(session &Session, thread_id ThreadId, granularity Granularity) {
	step_execution(session, thread_id, granularity, .step_out)
}

pub fn step_back(session &Session, thread_id ThreadId, granularity Granularity) {
	step_execution(session, thread_id, granularity, .step_back)
}

pub fn run_to_position(session &Session, thread_id ThreadId, breakpoint SourceBreakpoint) {
	core := session.core.get()
	target := downgrade_session(session)
	lock core.storage {
		mut state := &core.storage.values[0]
		if state.running.len == 0 || thread_states_status(&state.active_snapshot.thread_states, thread_id) != .stopped {
			return
		}
		state.running[0].tmp_breakpoint = [breakpoint.clone()]
		assert state.breakpoint_store.len == 1
		bp_task := running_send_breakpoints_from_path(&state.running[0], breakpoint.path, .toggled, &state.breakpoint_store[0], state.id, &core.host)
		task := new_task(TaskState{ kind: .run_to_position, sessions: [target.clone()], signed: [thread_id.value], children: [bp_task.clone()] }, &core.host)
		detach_task(task)
	}
}

pub fn restart(session &Session, raw []string) {
	core := session.core.get()
	target := downgrade_session(session)
	lock core.storage {
		mut state := &core.storage.values[0]
		if state.restart_tasks.len > 0 || state.running.len == 0 { return }
		mut arguments := 'null'
		if raw.len > 0 { arguments = raw[0].clone() }
		task := new_task(TaskState{ kind: .restart, sessions: [target.clone()], texts: [arguments.clone()], flags: [opt_false(state.capabilities.supports_restart_request) && !state.terminated] }, &core.host)
		state.restart_tasks = [task.clone()]
	}
}

fn shutdown_state(mut state State, host &Host, target &WeakSession) Task {
	if state.terminated { return ready_task(host, Outcome{ ready: true }) }
	state.terminated = true
	thread_states_exit_all(mut state.active_snapshot.thread_states)
	notify(host, target)
	mut children := []Task{}
	if state.running.len > 0 {
		mut kind := CommandKind.disconnect
		if opt_false(state.capabilities.supports_terminate_request) { kind = .terminate }
		args := termination_arguments(kind, true)
		children << request_inner(&state, new_command(kind, args, false), .clear_active_debug_line, host, target, Natives{})
	} else {
		state.boot_tasks.clear()
		children << ready_task(host, Outcome{ ready: true })
	}
	emit(host, target, SessionEvent{ kind: .shutdown })
	return new_task(TaskState{ kind: .shutdown, sessions: [target.clone()], children: children.clone() }, host)
}

pub fn shutdown(session &Session) Task {
	core := session.core.get()
	target := downgrade_session(session)
	lock core.storage {
		return shutdown_state(mut core.storage.values[0], &core.host, &target)
	}
}

fn termination_arguments(kind CommandKind, terminate bool) Arguments {
	if kind == .terminate { return Arguments{ restart: OptBool{ present: true } } }
	return Arguments{ restart: OptBool{ present: true }, terminate_debuggee: OptBool{ present: true, value: terminate }, suspend_debuggee: OptBool{ present: true } }
}

pub fn on_app_quit(session &Session) Task {
	core := session.core.get()
	rlock core.storage {
		state := &core.storage.values[0]
		if state.running.len == 0 { return ready_task(&core.host, Outcome{ ready: true }) }
		mut kind := CommandKind.disconnect
		if opt_false(state.capabilities.support_terminate_debuggee) { kind = .terminate }
		command := new_command(kind, termination_arguments(kind, true), false)
		return new_task(TaskState{ kind: .app_quit, children: [direct_request(&state.running[0], command, &core.host)] }, &core.host)
	}
}

pub fn disconnect_client(session &Session) {
	task := request(session, new_command(.disconnect, termination_arguments(.disconnect, false), false), .empty)
	detach_task(task)
}

pub fn terminate_threads(session &Session, ids []ThreadId, present bool) {
	caps := capabilities(session)
	if opt_false(caps.supports_terminate_threads_request) {
		mut values := []i64{}
		for id in ids { values << id.value }
		task := request(session, new_command(.terminate_threads, Arguments{ thread_ids_present: present, thread_ids: values.clone() }, false), .clear_active_debug_line)
		detach_task(task)
	} else {
		task := shutdown(session)
		detach_task(task)
	}
}

fn respond_to_client_state(state &State, seq u64, success bool, command string, body []string, host &Host) Task {
	if state.running.len == 0 { panic('respond_to_client requires a running adapter') }
	return new_task(TaskState{ kind: .response, handles: state.running[0].client.clone(), server_request: [ServerRequest{ seq: seq, command: command.clone(), arguments: body.clone() }], flags: [success] }, host)
}

pub fn respond_to_client(session &Session, seq u64, success bool, command string, body []string) Task {
	core := session.core.get()
	rlock core.storage {
		return respond_to_client_state(&core.storage.values[0], seq, success, command, body.clone(), &core.host)
	}
}

pub fn handle_start_debugging_request(session &Session, incoming ServerRequest) Task {
	core := session.core.get()
	target := downgrade_session(session)
	mut valid := false
	if incoming.arguments.len > 0 {
		parsed := sync_call(&core.host, Request{ op: .parse_start_debugging, server_request: [incoming.clone()] })
		if success(&parsed) {
			valid = true
			emit(&core.host, &target, SessionEvent{ kind: .spawn_child_session, request: parsed.result.clone() })
		}
	}
	if !valid {
		formatted := sync_call(&core.host, Request{ op: .debug_format, texts: ['start_debugging_arguments'], server_request: [incoming.clone()] })
		log_message(&core.host, .error, 'Failed to parse launch request arguments: ${formatted.result}')
	}
	// Acquiring the running client is intentionally deferred until this spawned turn.
	return new_task(TaskState{
		kind:           .terminal_request
		phase:          3
		sessions:       [target.clone()]
		server_request: [incoming.clone()]
		flags:          [
			valid,
			false,
		]
	}, &core.host)
}

pub fn handle_run_in_terminal_request(session &Session, incoming ServerRequest) Task {
	core := session.core.get()
	target := downgrade_session(session)
	parsed := sync_call(&core.host, Request{ op: .parse_run_terminal, server_request: [incoming.clone()] })
	if !success(&parsed) {
		return new_task(TaskState{
			kind:           .terminal_request
			phase:          2
			sessions:       [target.clone()]
			server_request: [incoming.clone()]
			texts:          [parsed.error.clone()]
			flags:          [
				false,
				true,
			]
		}, &core.host)
	}
	channel := sync_call(&core.host, Request{ op: .channel_terminal, numbers: [u64(1)] })
	assert channel.handles.len == 2
	emit(&core.host, &target, SessionEvent{ kind: .run_in_terminal, request: parsed.result.clone(), handles: [channel.handles[0].clone()] })
	notify(&core.host, &target)
	return new_task(TaskState{
		kind:           .terminal_request
		sessions:       [target.clone()]
		server_request: [incoming.clone()]
		handles:        [channel.handles[1].clone()]
		flags:          [
			true,
			false,
		]
	}, &core.host)
}

fn add_watcher_state(state &State, expression string, frame_id u64, host &Host, target &WeakSession) Task {
	command := new_command(.evaluate, Arguments{ text: expression.clone(), frame_id: OptU64{ present: true, value: frame_id }, eval_context: [EvalContext.watch] }, false)
	return new_task(TaskState{ kind: .watcher, sessions: [target.clone()], texts: [expression.clone()], children: [state_request_dap(state, command, host)] }, host)
}

pub fn add_watcher(session &Session, expression string, frame_id u64) Task {
	core := session.core.get()
	target := downgrade_session(session)
	rlock core.storage {
		return add_watcher_state(&core.storage.values[0], expression, frame_id, &core.host, &target)
	}
}

fn refresh_watchers_state(mut state State, frame_id u64, host &Host, target &WeakSession) {
	keys := state.watchers.keys()
	for expression in keys {
		task := add_watcher_state(&state, expression, frame_id, host, target)
		detach_task(task)
	}
}

pub fn refresh_watchers(session &Session, frame_id u64) {
	core := session.core.get()
	target := downgrade_session(session)
	lock core.storage {
		refresh_watchers_state(mut core.storage.values[0], frame_id, &core.host, &target)
	}
}

pub fn evaluate_hover_expression(session &Session, frame_id u64, expression string) Task {
	core := session.core.get()
	return new_task(TaskState{ kind: .hover, sessions: [downgrade_session(session)], args: Arguments{ text: expression.clone(), frame_id: OptU64{ present: true, value: frame_id } } }, &core.host)
}

pub fn load_hover_children(session &Session, reference u64) Task {
	core := session.core.get()
	state := session_state(session)
	if reference in state.variables {
		return ready_task(&core.host, Outcome{ ready: true, reply: Reply{ variables: state.variables[reference].clone() } })
	}
	return new_task(TaskState{ kind: .load_hover, sessions: [downgrade_session(session)], args: Arguments{ reference: reference } }, &core.host)
}

pub fn evaluate(session &Session, frame_id OptU64, expression string, context []EvalContext, source []Source) Task {
	core := session.core.get()
	target := downgrade_session(session)
	lock core.storage {
		mut state := &core.storage.values[0]
		push_output_state(mut state, OutputEvent{ output: '> ${expression}' })
		command := new_command(.evaluate, Arguments{ text: expression.clone(), frame_id: frame_id, eval_context: context.clone(), source: source.clone() }, false)
		task := new_task(TaskState{ kind: .evaluate, sessions: [target.clone()], children: [state_request_dap(state, command, &core.host)] }, &core.host)
		return task.clone()
	}
}

fn poll_session_task(mut data TaskState, host &Host) {
	match data.kind {
		.response {
			incoming := data.server_request[0].clone()
			result := await_request(mut data, host, Request{
				op:             .send_message
				handles:        data.handles.clone()
				server_request: [incoming.clone()]
				numbers:        [
					incoming.seq + 1,
					incoming.seq,
				]
				flags:          data.flags.clone()
			})
			if result.state == .pending { return }
			if result.state == .failed {
				finish_error(mut data, result.error.clone())
			} else {
				finish_ok(mut data, Reply{})
			}
		}
		.terminal_request { poll_terminal_request(mut data, host) }
		.restart { poll_restart(mut data, host) }
		.hover, .load_hover { poll_hover(mut data, host) }
		else {
			result := await_child(mut data, 0)
			if !result.ready { return }
			if data.kind == .watcher && !result.ok {
				finish_error(mut data, result.error.clone())
				return
			}
			if data.kind == .app_quit {
				finish_ok(mut data, Reply{})
				return
			}
			targets := upgrade_session(&data.sessions[0])
			if targets.values.len == 0 {
				if data.kind == .watcher {
					finish_error(mut data, 'session was released')
				} else {
					finish_ok(mut data, Reply{})
				}
				return
			}
			core := targets.values[0].core.get()
			lock core.storage {
				mut state := &core.storage.values[0]
				match data.kind {
					.run_to_position {
						continue_execution_state(mut state, ThreadId{ value: data.signed[0] }, OptBool{}, host, &data.sessions[0])
					}
					.shutdown {
						if state.running.len > 0 {
							_ = call_owned(host, Request{ op: .client_kill, handles: state.running[0].client.clone() }) or { Reply{ state: .failed, error: err.msg() } }
						}
					}
					.watcher {
						if !result.ok {
							finish_error(mut data, result.error.clone())
							return
						}
						expression := data.texts[0].clone()
						if expression !in state.watchers {
							state.watcher_order << expression.clone()
						}
						state.watchers[expression] = Watcher{ expression: expression.clone(), value: result.reply.result.clone(), variables_reference: result.reply.variables_reference, presentation_hint: result.reply.presentation_hint.clone() }
						emit(host, &data.sessions[0], SessionEvent{ kind: .watchers })
					}
					.evaluate {
						clear_memory(state, host)
						invalidate_type_state(mut state, CommandKind.read_memory.str())
						invalidate_type_state(mut state, CommandKind.variables.str())
						emit(host, &data.sessions[0], SessionEvent{ kind: .variables })
						if result.ok {
							push_output_state(mut state, OutputEvent{ output: '< ${result.reply.result}', variables_reference: OptU64{ present: true, value: result.reply.variables_reference } })
						} else {
							push_output_state(mut state, OutputEvent{ output: result.error.clone() })
						}
						notify(host, &data.sessions[0])
					}
					else {}
				}
			}
			finish_ok(mut data, Reply{})
		}
	}
}

fn poll_restart(mut data TaskState, host &Host) {
	if data.phase == 0 {
		targets := upgrade_session(&data.sessions[0])
		if targets.values.len > 0 {
			core := targets.values[0].core.get()
			rlock core.storage {
				if data.flags[0] {
					data.children << request_inner(&core.storage.values[0], new_command(.restart, Arguments{ raw: data.texts[0].clone() }, false), .manual_restart, host, &data.sessions[0], Natives{})
				} else {
					emit(host, &data.sessions[0], SessionEvent{ kind: .restart })
				}
			}
		}
		data.phase = 1
	}
	if data.children.len > 0 {
		result := await_child(mut data, 0)
		if !result.ready { return }
	}
	targets := upgrade_session(&data.sessions[0])
	if targets.values.len > 0 {
		core := targets.values[0].core.get()
		lock core.storage {
			core.storage.values[0].restart_tasks.clear()
		}
	}
	finish_ok(mut data, Reply{})
}

fn poll_hover(mut data TaskState, host &Host) {
	if data.phase == 0 || data.phase == 2 {
		targets := upgrade_session(&data.sessions[0])
		if targets.values.len == 0 {
			if data.kind == .hover {
				finish_none(mut data)
			} else {
				finish_error(mut data, 'session was released')
			}
			return
		}
		core := targets.values[0].core.get()
		rlock core.storage {
			mut kind := CommandKind.evaluate
			mut args := data.args.clone()
			if data.kind == .load_hover {
				kind = .variables
			} else if data.phase == 0 {
				args.eval_context = [EvalContext.hover]
			} else {
				args.eval_context = [EvalContext.variables]
			}
			data.children = [state_request_dap(&core.storage.values[0], new_command(kind, args.clone(), kind == .variables), host)]
		}
		data.phase++
	}
	result := await_child(mut data, 0)
	if !result.ready { return }
	if data.kind == .hover {
		if result.ok {
			finish_ok(mut data, result.reply.clone())
			return
		}
		if data.phase == 1 {
			log_message(host, .debug, 'Falling back to EvaluateArgumentsContext::Variables after hover evaluation failed: ${result.error}')
			data.children.clear()
			data.phase = 2
			poll_hover(mut data, host)
		} else {
			log_message(host, .error, result.error)
			finish_none(mut data)
		}
		return
	}
	if !result.ok {
		finish_error(mut data, result.error.clone())
		return
	}
	targets := upgrade_session(&data.sessions[0])
	if targets.values.len == 0 {
		finish_error(mut data, 'session was released')
		return
	}
	core := targets.values[0].core.get()
	lock core.storage {
		mut state := &core.storage.values[0]
		normalized := normalize_variables(state.adapter, Variables{ values: result.reply.variables.clone() })
		state.active_snapshot.variables[data.args.reference] = normalized.values.clone()
		emit(host, &data.sessions[0], SessionEvent{ kind: .variables })
		emit(host, &data.sessions[0], SessionEvent{ kind: .invalidate_inline_value })
		finish_ok(mut data, Reply{ variables: normalized.values.clone() })
	}
}

fn poll_terminal_request(mut data TaskState, host &Host) {
	if data.phase == 0 {
		reply := await_request(mut data, host, Request{ op: .stream_next, handles: data.handles.clone() })
		if reply.state == .pending { return }
		mut body := Reply{}
		if reply.state == .ready && reply.numbers.len > 0 {
			body = sync_call(host, Request{ op: .terminal_response, numbers: [reply.numbers[0]] })
			data.flags[0] = true
		} else {
			mut message := reply.error.clone()
			if reply.state == .end { message = 'failed to receive response from spawn terminal' }
			body = sync_call(host, Request{ op: .error_response, numbers: [data.server_request[0].seq], texts: [message.clone()] })
			data.flags[0] = false
		}
		data.texts = body.texts.clone()
		data.phase = 4
	}
	if data.phase == 2 {
		body := sync_call(host, Request{ op: .error_response, numbers: [data.server_request[0].seq], texts: [data.texts[0].clone()] })
		data.texts = body.texts.clone()
		data.phase = 3
	}
	if data.phase == 3 || data.phase == 4 {
		targets := upgrade_session(&data.sessions[0])
		if targets.values.len == 0 {
			finish_error(mut data, 'session was released')
			return
		}
		core := targets.values[0].core.get()
		mut command := 'runInTerminal'
		if data.phase == 3 { command = 'startDebugging' }
		rlock core.storage {
			data.children = [respond_to_client_state(&core.storage.values[0], data.server_request[0].seq, data.flags[0], command, data.texts.clone(), host)]
		}
		data.phase = 1
	}
	result := await_child(mut data, 0)
	if !result.ready { return }
	if !result.ok {
		finish_error(mut data, result.error.clone())
		return
	}
	if data.flags[1] {
		finish_error(mut data, 'Failed to parse RunInTerminalRequestArguments')
	} else {
		finish_ok(mut data, Reply{})
	}
}
