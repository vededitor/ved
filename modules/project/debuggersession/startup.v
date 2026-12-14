// SPDX-License-Identifier: GPL-3.0-or-later
module debuggersession

pub fn running_new(session_id u64, parents Sessions, worktree WeakNative, binary DebugBinary, messages_tx Native, host &Host) Task {
	return new_task(TaskState{ kind: .running_new, numbers: [session_id], parents: parents.values.clone(), weak_handles: [worktree.clone()], binary: binary.clone(), handles: [retain_handle(&messages_tx, host)] }, host)
}

pub fn boot(session &Session, binary DebugBinary, worktree Native, dap_store WeakNative) Task {
	core := session.core.get()
	target := downgrade_session(session)
	messages := sync_call(&core.host, Request{ op: .channel_unbounded_messages })
	initialized := sync_call(&core.host, Request{ op: .channel_oneshot })
	assert messages.handles.len == 2 && initialized.handles.len == 2
	message_task := new_task(TaskState{
		kind:     .messages
		sessions: [target.clone()]
		handles:  [
			messages.handles[1].clone(),
			initialized.handles[0].clone(),
		]
	}, &core.host)
	lock core.storage {
		return boot_state(mut core.storage.values[0], &binary, &worktree, &dap_store, &messages, &initialized, &message_task, &core.host, &target)
	}
}

fn boot_state(mut state State, binary &DebugBinary, worktree &Native, dap_store &WeakNative, messages &Reply, initialized &Reply, message_task &Task, host &Host, target &WeakSession) Task {
	state.background_tasks = [message_task.clone()]
	mode := running_new(state.id, Sessions{ values: state.parent.clone() }, downgrade_native(worktree), binary.clone(), messages.handles[0].clone(), host)
	return new_task(TaskState{
		kind:         .boot
		sessions:     [target.clone()]
		children:     [mode.clone()]
		binary:       binary.clone()
		captures:     [
			worktree.clone(),
			messages.handles[0].clone(),
			initialized.handles[1].clone(),
		]
		weak_handles: [dap_store.clone()]
	}, host)
}

pub fn install_boot_task(session &Session, task Task) {
	core := session.core.get()
	lock core.storage {
		assert core.storage.values[0].running.len == 0
		core.storage.values[0].boot_tasks = [task.clone()]
	}
}

fn console_output_for(host &Host, target &WeakSession) Natives {
	channel := sync_call(host, Request{ op: .channel_console })
	assert channel.handles.len == 2
	task := new_task(TaskState{ kind: .console, sessions: [target.clone()], handles: [channel.handles[1].clone()] }, host)
	detach_task(task)
	return Natives{ values: [channel.handles[0].clone()] }
}

pub fn console_output(session &Session) Natives {
	core := session.core.get()
	target := downgrade_session(session)
	return console_output_for(&core.host, &target)
}

pub fn running_reconnect_for_ssh(running &RunningMode, host &Host) Tasks {
	reply := sync_call(host, Request{ op: .reconnect_needed, handles: running.client.clone() })
	if reply.flags.len == 0 || !reply.flags[0] { return Tasks{} }
	return Tasks{ values: [new_task(TaskState{ kind: .reconnect, handles: running.client.clone(), captures: running.messages_tx.clone() }, host)] }
}

fn request_initialize_state(state &State, host &Host, target &WeakSession) Task {
	if state.running.len == 0 {
		return ready_error(host, 'Cannot send initialize request, task still building')
	}
	command := new_command(.initialize, Arguments{ text: state.adapter.clone() }, false)
	return new_task(TaskState{ kind: .initialize, sessions: [target.clone()], commands: [command.clone()], children: [direct_request(&state.running[0], command.clone(), host)] }, host)
}

pub fn request_initialize(session &Session) Task {
	core := session.core.get()
	target := downgrade_session(session)
	rlock core.storage {
		return request_initialize_state(&core.storage.values[0], &core.host, &target)
	}
}

pub fn running_initialize_sequence(running &RunningMode, capabilities &Capabilities, initialized_rx Native, dap_store WeakNative, host &Host, target &WeakSession) Task {
	mut kind := CommandKind.launch
	if running.binary.request == .attach { kind = .attach }
	// session.rs:L426
	// Initialization ordering: https://github.com/microsoft/vscode/issues/4902#issuecomment-368583522
	launch := direct_request(running, new_command(kind, Arguments{ raw: running.binary.configuration.clone() }, false), host)
	configuration_command := new_command(.configuration_done, Arguments{}, false)
	configuration_done := supported(&configuration_command, capabilities, host)
	// session.rs:L437-L440
	// The DAP initialization sequence sends set_exception_breakpoints when filters
	// were advertised or configuration_done is unsupported. Send it even when
	// applying defaults leaves data.filters empty, provided options existed initially.
	should_send := (capabilities.exception_filters_present && capabilities.exception_breakpoint_filters.len > 0) || !configuration_done
	mut weak_handles := [dap_store.clone()]
	weak_handles << running.worktree.clone()
	configuration := new_task(TaskState{
		kind:         .configure
		sessions:     [target.clone()]
		handles:      [initialized_rx.clone()]
		weak_handles: weak_handles.clone()
		running:      [running.clone()]
		filters:      capabilities.exception_breakpoint_filters.clone()
		flags:        [
			should_send,
			opt_false(capabilities.supports_exception_filter_options),
			configuration_done,
		]
	}, host)
	joined := new_task(TaskState{ kind: .try_join, children: [launch.clone(), configuration.clone()] }, host)
	return new_task(TaskState{ kind: .initialization, sessions: [target.clone()], children: [joined.clone()] }, host)
}

fn initialize_sequence_state(state &State, initialized_rx Native, dap_store WeakNative, host &Host, target &WeakSession) Task {
	if state.running.len == 0 { return ready_error(host, 'cannot initialize, still building') }
	return running_initialize_sequence(&state.running[0], &state.capabilities, initialized_rx, dap_store, host, target)
}

pub fn initialize_sequence(session &Session, initialized_rx Native, dap_store WeakNative) Task {
	core := session.core.get()
	target := downgrade_session(session)
	rlock core.storage {
		return initialize_sequence_state(&core.storage.values[0], initialized_rx, dap_store, &core.host, &target)
	}
}

fn poll_startup(mut data TaskState, host &Host) {
	match data.kind {
		.running_new { poll_running_new(mut data, host) }
		.boot { poll_boot(mut data, host) }
		.messages, .console { poll_messages(mut data, host) }
		.initialize { poll_initialize(mut data, host) }
		.configure { poll_configuration(mut data, host) }
		.initialization { poll_initialization(mut data, host) }
		.try_join { poll_try_join(mut data, host) }
		.reconnect {
			result := await_request(mut data, host, Request{ op: .connect_client, handles: data.handles.clone(), args: Arguments{ opaque: data.captures.clone() } })
			if result.state == .pending { return }
			if result.state == .failed {
				finish_error(mut data, result.error.clone())
			} else {
				finish_ok(mut data, Reply{})
			}
		}
		else {}
	}
}

fn poll_running_new(mut data TaskState, host &Host) {
	if data.phase == 0 {
		mut client := Natives{}
		if data.parents.len > 0 { client = adapter_client(&data.parents[0]) }
		data.parents.clear()
		data.captures = data.handles.clone()
		data.handles = client.values.clone()
		data.phase = 1
	}
	mut op := NativeOp.start_client
	if data.handles.len > 0 { op = .create_child_client }
	result := await_request(mut data, host, Request{ op: op, handles: data.handles.clone(), args: Arguments{ opaque: data.captures.clone() }, numbers: data.numbers.clone(), binaries: [data.binary.clone()] })
	if result.state == .pending { return }
	if result.state == .failed {
		finish_error(mut data, result.error.clone())
		return
	}
	assert result.handles.len == 1
	executor := sync_call(host, Request{ op: .background_executor })
	mode := RunningMode{ client: result.handles.clone(), binary: data.binary.clone(), worktree: data.weak_handles.clone(), executor: executor.handles.clone(), messages_tx: data.captures.clone() }
	finish_ok(mut data, Reply{ running: [mode.clone()] })
}

fn poll_boot(mut data TaskState, host &Host) {
	for {
		if data.phase == 4 {
			result := await_request(mut data, host, Request{ op: .send_console, handles: data.handles.clone(), texts: [data.texts[1].clone()] })
			if result.state == .pending { return }
			finish_error(mut data, data.texts[0].clone())
			return
		}
		result := await_child(mut data, 0)
		if !result.ready { return }
		if data.phase < 2 && !result.ok {
			finish_error(mut data, result.error.clone())
			return
		}
		targets := upgrade_session(&data.sessions[0])
		if targets.values.len == 0 {
			finish_error(mut data, 'session was released')
			return
		}
		core := targets.values[0].core.get()
		if data.phase == 0 {
			assert result.reply.running.len == 1
			lock core.storage {
				mut state := &core.storage.values[0]
				if state.running.len > 0 && host.debug_assertions {
					panic('Attempting to boot a session that is already running')
				}
				for old in state.boot_tasks { detach_and_log_task(old.clone()) }
				state.boot_tasks.clear()
				state.running = result.reply.running.clone()
				emit(host, &data.sessions[0], SessionEvent{ kind: .state_running })
				data.children = [request_initialize_state(state, host, &data.sessions[0])]
			}
			data.phase = 1
			continue
		}
		if data.phase == 1 {
			rlock core.storage {
				data.children = [initialize_sequence_state(&core.storage.values[0], data.captures[2].clone(), data.weak_handles[0].clone(), host, &data.sessions[0])]
			}
			data.phase = 2
			continue
		}
		if result.ok {
			finish_ok(mut data, Reply{})
			return
		}
		sender := console_output_for(host, &data.sessions[0])
		pretty := sync_call(host, Request{ op: .json_pretty, texts: [data.binary.configuration.clone()] })
		mut text := ''
		if success(&pretty) { text = pretty.result.clone() }
		data.texts = [result.error.clone(), 'Tried to launch debugger with: ${text}']
		data.handles = sender.values.clone()
		data.children.clear()
		data.phase = 4
	}
}

fn poll_messages(mut data TaskState, host &Host) {
	for {
		reply := await_request(mut data, host, Request{ op: .stream_next, handles: [data.handles[0].clone()] })
		if reply.state == .pending { return }
		if reply.state == .end || reply.state == .failed {
			finish_ok(mut data, Reply{})
			return
		}
		if data.kind == .console {
			targets := upgrade_session(&data.sessions[0])
			if targets.values.len == 0 {
				// The console future propagates this.update(...)?; unlike the DAP
				// message loop below, losing its Session is an error, not a clean break.
				finish_error(mut data, 'session was released')
				return
			}
			core := targets.values[0].core.get()
			lock core.storage {
				for line in reply.texts {
					push_output_state(mut core.storage.values[0], OutputEvent{ output: line.clone() })
				}
			}
			continue
		}
		for message in reply.messages {
			if message.kind == .event && message.event.kind == .initialized {
				if data.handles.len > 1 {
					_ = call_owned(host, Request{ op: .send_initialized, handles: [data.handles[1].clone()] }) or { Reply{ state: .failed, error: err.msg() } }
					data.handles.delete(1)
				}
				continue
			}
			if message.kind == .other { continue }
			targets := upgrade_session(&data.sessions[0])
			if targets.values.len == 0 {
				finish_ok(mut data, Reply{})
				return
			}
			if message.kind == .event {
				handle_dap_event(&targets.values[0], message.event.clone())
			} else if message.request.command == 'startDebugging' {
				task := handle_start_debugging_request(&targets.values[0], message.request.clone())
				detach_and_log_task(task)
			} else if message.request.command == 'runInTerminal' {
				task := handle_run_in_terminal_request(&targets.values[0], message.request.clone())
				detach_and_log_task(task)
			}
		}
	}
}

fn poll_initialize(mut data TaskState, host &Host) {
	for {
		result := await_child(mut data, 0)
		if !result.ready { return }
		if data.phase == 1 {
			if !result.ok {
				finish_error(mut data, result.error.clone())
				return
			}
			targets := upgrade_session(&data.sessions[0])
			if targets.values.len == 0 {
				finish_error(mut data, data.texts[0].clone())
				return
			}
			core := targets.values[0].core.get()
			rlock core.storage {
				if core.storage.values[0].running.len == 0 {
					finish_error(mut data, data.texts[0].clone())
					return
				}
				data.children = [direct_request(&core.storage.values[0].running[0], data.commands[0].clone(), host)]
			}
			data.phase = 0
			continue
		}
		targets := upgrade_session(&data.sessions[0])
		if result.ok {
			if targets.values.len == 0 {
				finish_error(mut data, 'session was released')
				return
			}
			assert result.reply.capabilities.len == 1
			core := targets.values[0].core.get()
			lock core.storage {
				core.storage.values[0].capabilities = result.reply.capabilities[0].clone()
				emit(host, &data.sessions[0], SessionEvent{ kind: .capabilities_loaded })
			}
			finish_ok(mut data, Reply{})
			return
		}
		if targets.values.len == 0 {
			finish_error(mut data, result.error.clone())
			return
		}
		core := targets.values[0].core.get()
		mut reconnect := Tasks{}
		rlock core.storage {
			if core.storage.values[0].running.len > 0 {
				reconnect = running_reconnect_for_ssh(&core.storage.values[0].running[0], host)
			}
		}
		if reconnect.values.len == 0 {
			finish_error(mut data, result.error.clone())
			return
		}
		log_message(host, .info, 'Failed to connect to debug adapter: ${result.error}, retrying...')
		data.texts = [result.error.clone()]
		data.children = reconnect.values.clone()
		data.phase = 1
	}
}

fn report_breakpoint_errors(data &TaskState, host &Host) ! {
	dap_stores := upgrade_native(&data.weak_handles[0])
	if dap_stores.values.len == 0 { return error('DAP store was released') }
	if data.weak_handles.len < 2 { return }
	worktrees := upgrade_native(&data.weak_handles[1])
	if worktrees.values.len == 0 { return }
	for entry in data.errors {
		debug := sync_call(host, Request{ op: .debug_format, texts: ['path', entry.path.clone()] })
		log_message(host, .error, 'failed to set breakpoints for ${debug.result}: ${entry.error}')
	}
	if data.errors.len == 0 { return }
	root := sync_call(host, Request{ op: .worktree_path, handles: worktrees.values.clone() })
	path := sync_call(host, Request{
		op:    .path_strip_prefix
		texts: [
			data.errors[0].path.clone(),
			root.result.clone(),
		]
	})
	mut suffix := ''
	if data.errors.len == 2 {
		suffix = ' and 1 other path'
	} else if data.errors.len > 2 {
		suffix = ' and ${data.errors.len - 1} other paths'
	}
	message := 'Failed to set breakpoints for ${path.result}${suffix}'
	result := call_owned(host, Request{ op: .dap_store_notification, handles: dap_stores.values.clone(), texts: [message] })!
	if result.state == .failed { return error(result.error) }
}

fn configure_exception_filters(mut data TaskState) {
	targets := upgrade_session(&data.sessions[0])
	if targets.values.len == 0 { return }
	core := targets.values[0].core.get()
	mut enabled := []ExceptionFilter{}
	lock core.storage {
		mut state := &core.storage.values[0]
		for filter in data.filters {
			mut is_enabled := opt_false(filter.default_enabled)
			if filter.filter in data.defaults { is_enabled = data.defaults[filter.filter] }
			if filter.filter !in state.exception_breakpoints {
				state.exception_breakpoints[filter.filter] = ExceptionEntry{ filter: filter.clone(), enabled: is_enabled }
			}
			if is_enabled { enabled << filter.clone() }
		}
	}
	data.filters = enabled.clone()
}

fn poll_configuration(mut data TaskState, host &Host) {
	for {
		match data.phase {
			0 {
				targets := upgrade_session(&data.sessions[0])
				if targets.values.len == 0 {
					finish_error(mut data, 'session was released')
					return
				}
				name := adapter(&targets.values[0])
				stores := upgrade_native(&data.weak_handles[0])
				if stores.values.len == 0 {
					finish_error(mut data, 'DAP store was released')
					return
				}
				options := sync_call(host, Request{ op: .dap_store_options, handles: stores.values.clone(), texts: [name] })
				if options.state == .failed {
					finish_error(mut data, options.error.clone())
					return
				}
				assert options.handles.len == 1
				data.captures = options.handles.clone()
				data.defaults = options.filter_defaults.clone()
				data.phase = 1
			}
			1 {
				initialized := await_request(mut data, host, Request{ op: .stream_next, handles: data.handles.clone() })
				if initialized.state == .pending { return }
				if initialized.state == .failed || initialized.state == .end {
					finish_error(mut data, 'initialized sender was canceled: ${initialized.error}')
					return
				}
				targets := upgrade_session(&data.sessions[0])
				if targets.values.len == 0 {
					finish_error(mut data, 'session was released')
					return
				}
				id := session_id(&targets.values[0])
				data.children = [running_send_source_breakpoints(&data.running[0], false, &data.captures[0], id, host)]
				data.phase = 2
			}
			2 {
				result := await_child(mut data, 0)
				if !result.ready { return }
				data.errors = result.reply.errors.clone()
				report_breakpoint_errors(&data, host) or {
					finish_error(mut data, err.msg())
					return
				}
				data.children.clear()
				if data.flags[0] {
					configure_exception_filters(mut data)
					data.children = [running_send_exception_breakpoints(&data.running[0], data.filters.clone(), data.flags[1], host)]
					data.phase = 3
				} else {
					data.phase = 4
				}
			}
			3 {
				result := await_child(mut data, 0)
				if !result.ready { return }
				data.children.clear()
				data.phase = 4
			}
			4 {
				if !data.flags[2] {
					finish_ok(mut data, Reply{})
					return
				}
				data.children = [direct_request(&data.running[0], new_command(.configuration_done, Arguments{}, false), host)]
				data.phase = 5
			}
			else {
				result := await_child(mut data, 0)
				if !result.ready { return }
				if result.ok {
					finish_ok(mut data, Reply{})
				} else {
					finish_error(mut data, result.error.clone())
				}
				return
			}
		}
	}
}

fn mark_started(data &TaskState, host &Host) {
	targets := upgrade_session(&data.sessions[0])
	if targets.values.len == 0 { return }
	core := targets.values[0].core.get()
	lock core.storage {
		if core.storage.values[0].running.len > 0 {
			core.storage.values[0].running[0].is_started = true
			notify(host, &data.sessions[0])
		}
	}
}

fn poll_initialization(mut data TaskState, host &Host) {
	result := await_child(mut data, 0)
	if !result.ready { return }
	mark_started(&data, host)
	if result.ok {
		finish_ok(mut data, Reply{})
	} else {
		finish_error(mut data, result.error.clone())
	}
}

fn poll_try_join(mut data TaskState, host &Host) {
	mut all_ready := true
	for index in 0 .. 2 {
		result := await_child(mut data, index)
		if !result.ready {
			all_ready = false
			continue
		}
		if !result.ok {
			finish_error(mut data, result.error.clone())
			return
		}
	}
	if all_ready { finish_ok(mut data, Reply{}) }
}
