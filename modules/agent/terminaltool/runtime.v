// SPDX-License-Identifier: GPL-3.0-or-later
module terminaltool

import modules.foundation.utilpaths

// Both AgentTool::run implementations own their Arc<Self>, input receiver and
// event stream until the input arrives and the terminal continuation finishes.
pub fn run(tool Tool, input_stream Native, event_stream Native) !Task {
	if input_stream.kind != .input_stream || event_stream.kind != .event_stream {
		return error('invalid terminal-tool stream handles')
	}
	context := tool.context.get()
	return Task{ tools: [tool.clone()], input_stream: [retain_native(&input_stream, &context.host)], event_stream: [retain_native(&event_stream, &context.host)] }
}

pub fn run_sandboxed(tool Tool, input_stream Native, event_stream Native) !Task {
	if !tool.sandboxed { return error('run_sandboxed requires SandboxedTerminalTool') }
	return run(tool, input_stream, event_stream)
}

pub fn run_terminal_tool(tool Tool, input TerminalRequest, event_stream Native) !Task {
	if event_stream.kind != .event_stream { return error('invalid terminal event stream') }
	context := tool.context.get()
	return Task{ tools: [tool.clone()], input: input.clone(), event_stream: [retain_native(&event_stream, &context.host)], phase: .project_snapshot }
}

fn call_for(task &Task, op Op) Call {
	context := task.tools[0].context.get()
	request := if task.phase == .floor { SandboxRequest{} } else { task.request.clone() }
	return Call{
		op:                op
		project:           context.project.clone()
		environment:       context.environment.clone()
		input_stream:      task.input_stream.clone()
		event_stream:      task.event_stream.clone()
		permissions:       task.permissions.clone()
		terminal:          task.terminal.clone()
		wait_handle:       task.wait_handle.clone()
		sandboxed:         task.tools[0].sandboxed
		tool_name:         terminal_name
		command:           task.input.command.clone()
		reason:            utilpaths.trim_unicode(&task.input.sandbox.reason.value)
		request:           request.clone()
		wrap:              task.wrap.clone()
		has_wrap:          task.has_wrap
		cwd:               task.cwd.clone()
		output_byte_limit: if task.input.selection.is_enabled() {
			?u64(none)
		} else {
			?u64(command_output_limit)
		}
		timeout_ms:        task.input.timeout_ms
		retries:           task.retries
		probe_error:       task.probe_error.clone()
		docs_section:      task.docs_section.clone()
		terminal_id:       task.terminal_id.clone()
		note:              task.note.clone()
	}
}

fn asynchronous(op Op) bool {
	return op in [.receive_input, .authorize_command, .authorize_sandbox, .probe_sandbox,
		.authorize_fallback, .create_terminal, .select_exit, .await_exit]
}

fn await_call(mut task Task, host &Host, request Call) Reply {
	mut reply := Reply{}
	if task.receivers.len > 0 {
		if task.pending_calls.len != 1 || task.pending_calls[0].op != request.op {
			return Reply{ state: .failed, error: 'continuation/future operation mismatch' }
		}
		receiver := task.receivers[0].clone()
		reply = host.poll(host.context_id, &receiver) or { Reply{ state: .failed, error: err.msg() } }
	} else {
		reply = host.request(host.context_id, &request) or { Reply{ state: .failed, error: err.msg() } }
	}
	if reply.state == .pending {
		if !asynchronous(request.op) {
			return Reply{ state: .failed, error: 'synchronous adapter ${request.op} returned a pending future' }
		}
		if task.receivers.len == 0 {
			if reply.handles.len != 1 || reply.handles[0].kind != .receiver {
				return Reply{ state: .failed, error: 'pending operation requires exactly one owned receiver' }
			}
			task.receivers = [retain_native(&reply.handles[0], host)]
			task.pending_calls = [request.clone()]
		}
		return Reply{ state: .pending }
	}
	task.receivers.clear()
	task.pending_calls.clear()
	return retained_reply(&reply, host)
}

fn receive_reply(mut task Task, host &Host, op Op) Reply {
	request := call_for(&task, op)
	return await_call(mut task, host, request)
}

fn finish(mut task Task, ok bool, value string) {
	task.ok = ok
	task.result = value.clone()
	task.phase = .done
	// A completed Rust future releases its captures immediately. Keep only the
	// result, so polling a completed V task does not prolong a native terminal.
	release_task_native(mut task)
	clear_task_data(mut task)
}

fn fail(mut task Task, value &string) { finish(mut task, false, value.clone()) }

fn require_handle(reply &Reply, kind NativeKind) !Native {
	if reply.handles.len != 1 || reply.handles[0].kind != kind {
		return error('adapter returned invalid ${kind} owner')
	}
	return reply.handles[0].clone()
}

fn validate_floor(task &Task) ! {
	if !task.sandboxing || task.want_unsandboxed { return }
	sandbox := &task.input.sandbox
	if task.unsandboxed_floor {
		// A standing user grant cannot be narrowed. Identify only the ineffective
		// fields actually supplied by the model, in source order.
		mut ineffective := []string{}
		if sandbox.allow_hosts.len > 0 { ineffective << '`allow_hosts`' }
		if option_true(sandbox.allow_all_hosts) { ineffective << '`allow_all_hosts`' }
		if sandbox.fs_write_paths.len > 0 { ineffective << '`fs_write_paths`' }
		if option_true(sandbox.allow_fs_write_all) { ineffective << '`allow_fs_write_all`' }
		if ineffective.len > 0 {
			return error('Sandboxing is disabled for this thread, so every command runs without an OS sandbox and these fields have no effect: ${ineffective.join(', ')}. Remove them and rerun the command (it will run unsandboxed), or pass `unsandboxed: true` to acknowledge it runs without a sandbox.')
		}
	} else {
		if task.fs_unrestricted_floor && !task.want_fs_write_all && sandbox.fs_write_paths.len > 0 {
			return error('Unrestricted filesystem writes are enabled for this thread, so every command can already write anywhere except protected Git metadata; `fs_write_paths` cannot narrow that. Remove `fs_write_paths`.')
		}
		if task.net_unrestricted_floor && !task.want_all_hosts && sandbox.allow_hosts.len > 0 {
			return error('Unrestricted network access is enabled for this thread, so every command can already reach any host; `allow_hosts` cannot narrow that. Remove `allow_hosts`.')
		}
	}
}

fn prepare_request(mut task Task, host &Host) ! {
	validate_floor(&task)!
	input := task.input.clone()
	network := if task.sandboxing && !task.want_unsandboxed {
		build_network_request(&input.sandbox, host)!
	} else {
		NetworkRequest{}
	}
	task.can_restrict_to_hosts = host.platform in [.macos, .linux, .windows] && task.project.local
	if !task.can_restrict_to_hosts && network.kind == .hosts {
		return error('This platform or project cannot restrict sandboxed network access to specific hosts. Use `allow_all_hosts: true` if the command needs network access.')
	}
	paths := if task.sandboxing && !task.want_unsandboxed {
		resolve_write_paths(&input.sandbox.fs_write_paths, &task.cwd, &task.project, host.platform)
	} else {
		[]string{}
	}
	// Linux must reject nonexisting directories before approval; do not broaden
	// a request to its nearest existing ancestor.
	if host.platform == .linux {
		for path in paths {
			if !host.is_dir(host.context_id, &path)! {
				display := utilpaths.lossy_os(&path, local_style(host.platform))
				return error('Cannot request sandbox write access to `${display}`: on Linux, write access can only be granted to directories that already exist. To create a new directory to write into, use the `create_directory` tool (which creates it and grants write access to exactly that directory) rather than requesting its parent. To modify existing files, request write access to the existing directory that contains them, not the file path itself.')
			}
		}
	}
	mut granted := []GrantedWritePath{}
	for requested in paths {
		// Preserve requested/canonical pairs for a verifying reopen at enforcement;
		// failed resolution drops only this path and logs the source warning.
		resolved := host.canonicalize(host.context_id, &requested) or {
			display := utilpaths.lossy_os(&requested, local_style(host.platform))
			message := 'could not resolve sandbox write path ${display}: ${err.msg()}'
			host.warn(host.context_id, &message)
			continue
		}
		granted << GrantedWritePath{ requested: requested.clone(), resolved: resolved.clone() }
	}
	task.request = SandboxRequest{ network: network.clone(), allow_fs_write_all: !task.want_unsandboxed && task.want_fs_write_all, unsandboxed: task.want_unsandboxed, write_paths: granted.clone() }
	if needs_escalation(&task.request) {
		reason := utilpaths.trim_unicode(&input.sandbox.reason.value)
		if !input.sandbox.reason.present || reason.len == 0 {
			return error('This command requests elevated sandbox permissions, so a `reason` is required: briefly justify why the command needs them, then run it again.')
		}
		task.phase = .authorize_sandbox
	} else {
		task.phase = .prepare_wrap
	}
}

// Polling executes all immediately ready source continuations in one foreground
// turn. Awaited operations retain real owners in Task; the host supplies native
// future results and the unbiased futures::select winner without consuming any
// unselected branch. No pending request is treated as a successful operation.
pub fn poll_run(mut task Task) RunResult {
	if task.phase == .done {
		return RunResult{ ready: true, ok: task.ok, output: task.result.clone() }
	}
	tool := task.tools[0].clone()
	context := tool.context.get()
	host := context.host.clone()
	for task.phase != .done {
		match task.phase {
			.receive_input {
				reply := receive_reply(mut task, &host, .receive_input)
				if reply.state == .pending { return RunResult{} }
				if reply.state == .failed {
					fail(mut task, &reply.error)
					continue
				}
				task.input = if tool.sandboxed {
					sandboxed_input_to_request(reply.sandboxed_input.clone())
				} else {
					input_to_request(reply.input.clone())
				}
				task.input_stream.clear()
				task.phase = .project_snapshot
			}
			.project_snapshot {
				reply := receive_reply(mut task, &host, .project_snapshot)
				if reply.state == .failed {
					fail(mut task, &reply.error)
					continue
				}
				task.project = reply.project.clone()
				cwd := working_dir(&task.input.cd, &reply.project, &host) or {
					message := err.msg()
					fail(mut task, &message)
					continue
				}
				task.cwd = cwd.clone()
				task.sandboxing = task.input.has_sandbox && reply.project.sandboxing_enabled
				task.phase = .authorize_command
			}
			.authorize_command {
				reply := receive_reply(mut task, &host, .authorize_command)
				if reply.state == .pending { return RunResult{} }
				if reply.state == .failed {
					fail(mut task, &reply.error)
					continue
				}
				task.want_fs_write_all = task.sandboxing && option_true(task.input.sandbox.allow_fs_write_all)
				task.want_unsandboxed = task.sandboxing && option_true(task.input.sandbox.unsandboxed)
				task.want_all_hosts = task.sandboxing && option_true(task.input.sandbox.allow_all_hosts)
				task.phase = .persistent_permissions
			}
			.persistent_permissions {
				reply := receive_reply(mut task, &host, .persistent_permissions)
				if reply.state == .failed {
					fail(mut task, &reply.error)
					continue
				}
				permissions := require_handle(&reply, .permissions) or {
					message := err.msg()
					fail(mut task, &message)
					continue
				}
				task.permissions = [permissions.clone()]
				task.phase = .floor
			}
			.floor {
				reply := receive_reply(mut task, &host, .effective_sandbox_request)
				if reply.state == .failed {
					fail(mut task, &reply.error)
					continue
				}
				task.unsandboxed_floor = task.sandboxing && (reply.unsandboxed_for_thread || reply.fallback_for_thread)
				task.fs_unrestricted_floor = task.sandboxing && reply.request.allow_fs_write_all
				task.net_unrestricted_floor = task.sandboxing && reply.request.network.kind == .any_host
				task.phase = .prepare_request
			}
			.prepare_request {
				prepare_request(mut task, &host) or {
					message := err.msg()
					fail(mut task, &message)
				}
			}
			.authorize_sandbox {
				reply := receive_reply(mut task, &host, .authorize_sandbox)
				if reply.state == .pending { return RunResult{} }
				if reply.state == .failed {
					if task.want_unsandboxed {
						finish(mut task, true, 'Command cancelled: user denied permission to run outside the sandbox (${reply.error}).')
					} else {
						finish(mut task, true, 'Command cancelled: user denied the requested sandbox permissions (${reply.error}).')
					}
					continue
				}
				task.phase = .prepare_wrap
			}
			.prepare_wrap {
				if task.sandboxing && !task.want_unsandboxed {
					if task.unsandboxed_floor {
						task.note = SandboxNote{ kind: .disabled_for_thread }
						task.phase = .create_terminal
					} else {
						task.phase = .effective
					}
				} else {
					task.phase = .create_terminal
				}
			}
			.effective {
				reply := receive_reply(mut task, &host, .effective_sandbox_request)
				if reply.state == .failed {
					fail(mut task, &reply.error)
					continue
				}
				if !task.can_restrict_to_hosts && reply.request.network.kind == .hosts {
					finish(mut task, false, 'This platform or project has a saved host-specific network grant, but cannot enforce host-specific sandboxed network access. Request `allow_all_hosts: true` if the command needs network access.')
					continue
				}
				task.effective = reply.request.clone()
				task.phase = .sandbox_paths
			}
			.sandbox_paths {
				reply := receive_reply(mut task, &host, .sandbox_paths)
				if reply.state == .failed {
					fail(mut task, &reply.error)
					continue
				}
				network := network_request_to_sandbox_network_access(&task.effective.network, host.platform)
				task.wrap = SandboxWrap{ writable_paths: reply.writable_paths.clone(), extra_write_paths: task.effective.write_paths.clone(), protected_paths: reply.protected_paths.clone(), network: network.clone(), allow_fs_write: task.effective.allow_fs_write_all }
				task.has_wrap = true
				task.phase = .probe
			}
			.probe {
				reply := receive_reply(mut task, &host, .probe_sandbox)
				if reply.state == .pending { return RunResult{} }
				if reply.state == .ready {
					task.phase = .create_terminal
					continue
				}
				if reply.error_payload.len == 0 {
					finish(mut task, false, 'sandbox probe failure omitted its serialized SandboxCreationError payload: ${reply.error}')
					continue
				}
				message := 'Failed to create a sandbox for an agent terminal command: ${reply.pretty_error}'
				host.warn(host.context_id, &message)
				if host.platform in [.linux, .windows] {
					task.probe_error_payload = reply.error_payload.clone()
					task.probe_error = reply.error.clone()
					task.docs_section = reply.docs_section.clone()
					task.phase = .fallback
				} else {
					finish(mut task, false, 'Cannot create a sandbox for this command: ${reply.error}')
				}
			}
			.fallback {
				reply := receive_reply(mut task, &host, .authorize_fallback)
				if reply.state == .pending { return RunResult{} }
				if reply.state == .ready && reply.decision == .retry {
					task.retries++
					task.phase = .probe
				} else if reply.state == .ready && reply.decision == .run_unsandboxed {
					task.note = SandboxNote{ error_payload: task.probe_error_payload.clone(), kind: .creation_failed, error: task.probe_error.clone(), docs_section: task.docs_section.clone() }
					task.has_wrap = false
					task.wrap = SandboxWrap{}
					task.phase = .create_terminal
				} else {
					finish(mut task, true, 'Command cancelled: the sandbox could not be created (${task.probe_error}) and the user declined to run it without one.')
				}
			}
			.create_terminal {
				reply := receive_reply(mut task, &host, .create_terminal)
				if reply.state == .pending { return RunResult{} }
				if reply.state == .failed {
					message := if reply.pretty_error.len > 0 {
						reply.pretty_error.clone()
					} else {
						reply.error.clone()
					}
					fail(mut task, &message)
					continue
				}
				terminal := require_handle(&reply, .terminal) or {
					message := err.msg()
					fail(mut task, &message)
					continue
				}
				task.terminal = [terminal.clone()]
				task.phase = .terminal_id
			}
			.terminal_id {
				reply := receive_reply(mut task, &host, .terminal_id)
				if reply.state == .failed {
					fail(mut task, &reply.error)
					continue
				}
				task.terminal_id = reply.text.clone()
				task.phase = .update_fields
			}
			.update_fields {
				reply := receive_reply(mut task, &host, .update_fields)
				if reply.state == .failed {
					fail(mut task, &reply.error)
					continue
				}
				task.phase = .wait_for_exit
			}
			.wait_for_exit {
				reply := receive_reply(mut task, &host, .wait_for_exit)
				if reply.state == .failed {
					fail(mut task, &reply.error)
					continue
				}
				wait := require_handle(&reply, .wait_handle) or {
					message := err.msg()
					fail(mut task, &message)
					continue
				}
				task.wait_handle = [wait.clone()]
				task.phase = .select_exit
			}
			.select_exit {
				reply := receive_reply(mut task, &host, .select_exit)
				if reply.state == .pending { return RunResult{} }
				if reply.state == .failed {
					fail(mut task, &reply.error)
					continue
				}
				match reply.winner {
					.exited { task.phase = .was_cancelled }
					.timeout {
						if task.input.timeout_ms == none {
							finish(mut task, false, 'select_exit returned timeout without a timeout branch')
							continue
						}
						task.timed_out = true
						task.phase = .kill
					}
					.cancelled {
						task.user_stopped = true
						task.phase = .kill
					}
				}
			}
			.kill {
				reply := receive_reply(mut task, &host, .kill)
				if reply.state == .failed {
					fail(mut task, &reply.error)
					continue
				}
				task.phase = .await_exit
			}
			.await_exit {
				reply := receive_reply(mut task, &host, .await_exit)
				if reply.state == .pending { return RunResult{} }
				if reply.state == .failed {
					fail(mut task, &reply.error)
					continue
				}
				// The completed native wait's payload is ignored in the source.
				// An unavailable adapter is not a completion.
				task.phase = .was_cancelled
			}
			.was_cancelled {
				if !task.user_stopped {
					reply := receive_reply(mut task, &host, .was_cancelled_by_user)
					if reply.state == .failed {
						fail(mut task, &reply.error)
						continue
					}
					task.user_stopped = reply.flag
				}
				task.phase = .was_stopped
			}
			.was_stopped {
				reply := receive_reply(mut task, &host, .was_stopped_by_user)
				task.user_stopped = task.user_stopped || (reply.state == .ready && reply.flag)
				task.phase = .current_output
			}
			.current_output {
				reply := receive_reply(mut task, &host, .current_output)
				if reply.state == .failed {
					fail(mut task, &reply.error)
					continue
				}
				result := process_content(reply.output.clone(), &task.input.command, task.timed_out, task.user_stopped, task.input.selection)
				note := sandbox_note_text(&task.note)
				finish(mut task, true, if note.present {
					'${note.value}\n\n${result}'
				} else {
					result.clone()
				})
			}
			.done {}
		}
	}
	return RunResult{ ready: true, ok: task.ok, output: task.result.clone() }
}

pub fn example_summary() string {
	command := 'printf hello'
	return process_content(ProcessOutput{ output: 'hello\n', exit_code: u32(0) }, &command, false, false, OutputSelection{})
}
