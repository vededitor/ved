// SPDX-License-Identifier: GPL-3.0-or-later
module nativeagent

__global (
	protocol_terminal_owners        = map[u64]int{}
	protocol_terminal_release_queue = []TerminalReference{}
)

pub fn (environment &NativeThreadEnvironment) create_terminal(command string, extra_env []EnvironmentVariable, cwd ?string, output_byte_limit ?u64, sandbox_wrap ?SandboxWrap, mut cx NativeContext) TaskHandle {
	agent := agent_handle(cx, environment.agent_id) or { return cx.failed_task(err.msg()) }
	session := agent.sessions[environment.session_id] or { return cx.failed_task('Parent thread no longer exists') }
	project := agent.projects[session.project_id] or { return cx.failed_task('Project not found') }
	snapshot := cx.protocol_host.terminal_projects[session.project_id] or { return cx.failed_task('Terminal shell adapter has not supplied project metadata') }
	mut environment_variables := extra_env.clone()
	mut sandbox := protocol_optional_sandbox(sandbox_wrap)
	// On Seatbelt-style sandboxes there is no tmpfs overlay. A per-thread
	// directory gives the command writable temporary space, including when
	// sandboxing is disabled, keeping the environment independent of that choice.
	// Remote projects must not receive paths created on the client. Linux bwrap
	// and Windows already provide normal writable temporary directories.
	if snapshot.platform !in ['linux', 'windows'] && project.project.local {
		if message := snapshot.temp_dir_error { return cx.failed_task(message) }
		if snapshot.temp_dir == '' {
			return cx.failed_task('Sandboxed terminal temporary directory is unavailable')
		}
		// Canonicalize when possible so environment and writable scope agree with
		// the path the kernel checks, including macOS /var -> /private/var.
		temp_dir := snapshot.canonical_temp_dir or { snapshot.temp_dir.clone() }
		for name in ['TMPDIR', 'TMP', 'TEMP'] {
			environment_variables << EnvironmentVariable{ name: name.clone(), value: temp_dir.clone() }
		}
		// The per-thread directory belongs here, so add it to every sandbox's
		// writable scope alongside the environment variables.
		if mut wrapped := sandbox {
			wrapped.writable_paths << temp_dir.clone()
			sandbox = wrapped.clone()
		}
	}
	if message := snapshot.shell_error { return cx.failed_task(message) }
	if !session.acp_thread.live { return cx.failed_task('ACP thread has been released') }
	task := cx.pending_task()
	request := TerminalCreateRequest{ task_id: task.id, agent_id: agent.id, session_id: environment.session_id.clone(), command: command.clone(), environment: environment_variables.clone(), cwd: protocol_optional_string(cwd), output_byte_limit: output_byte_limit, sandbox: protocol_optional_sandbox(sandbox), shell: snapshot.shell.clone() }
	cx.protocol_host.terminal_requests[task.id] = request.clone()
	cx.request(HostRequest{
		id:         task.id
		agent_id:   agent.id
		session_id: environment.session_id.clone()
		kind:       'create_terminal'
		text:       command.clone()
		payload:    {
			'shell': snapshot.shell.clone()
		}
	})
	return task
}

fn protocol_optional_sandbox(value ?SandboxWrap) ?SandboxWrap {
	if sandbox := value { return sandbox.clone() }
	return none
}

pub fn (mut agent NativeAgent) complete_terminal_creation(task_id u64, terminal TerminalState, failure ?string, mut cx NativeContext) {
	request := cx.protocol_host.terminal_requests[task_id] or { return }
	mut task := cx.task(task_id) or { return }
	if task.state != .pending { return }
	if message := failure {
		task.state = .failed
		task.error = message.clone()
	} else {
		cx.protocol_host.terminals[terminal.id] = terminal.clone()
		lease_id := cx.allocate_id()
		agent.protocol.terminal_results[task_id] = TerminalReference{ lease_id: lease_id, agent_id: agent.id, session_id: request.session_id.clone(), terminal_id: terminal.id.clone() }
		task.state = .succeeded
		task.text = terminal.id.clone()
	}
	cx.complete_task(task)
	cx.protocol_host.terminal_requests.delete(task_id)
}

pub fn (mut agent NativeAgent) take_terminal_handle(task_id u64) !AcpTerminalHandle {
	reference := agent.protocol.terminal_results[task_id] or { return error('Terminal result is unavailable or was already taken') }
	agent.protocol.terminal_results.delete(task_id)
	protocol_terminal_owners[reference.lease_id] = 1
	return AcpTerminalHandle{ lease_id: reference.lease_id, agent_id: reference.agent_id, session_id: reference.session_id.clone(), terminal_id: reference.terminal_id.clone(), active: true }
}

pub fn (handle &AcpTerminalHandle) share() AcpTerminalHandle {
	if handle.active { protocol_terminal_owners[handle.lease_id]++ }
	return AcpTerminalHandle{ lease_id: handle.lease_id, agent_id: handle.agent_id, session_id: handle.session_id.clone(), terminal_id: handle.terminal_id.clone(), active: handle.active }
}

fn (mut handle AcpTerminalHandle) drop() {
	if !handle.active { return }
	remaining := (protocol_terminal_owners[handle.lease_id] or { 0 }) - 1
	if remaining <= 0 {
		protocol_terminal_owners.delete(handle.lease_id)
		// Dropping the final sender wakes the detached release continuation.
		protocol_terminal_release_queue << TerminalReference{ lease_id: handle.lease_id, agent_id: handle.agent_id, session_id: handle.session_id.clone(), terminal_id: handle.terminal_id.clone() }
	} else {
		protocol_terminal_owners[handle.lease_id] = remaining
	}
	handle.active = false
}

pub fn (mut cx NativeContext) drain_terminal_releases() {
	// Move queued notifications out before invoking release callbacks: session
	// release can poll the executor and re-enter this drain.
	terminals := protocol_terminal_release_queue.clone()
	protocol_terminal_release_queue.clear()
	subagents := protocol_subagent_release_queue.clone()
	protocol_subagent_release_queue.clear()
	for reference in terminals {
		cx.request(HostRequest{ agent_id: reference.agent_id, session_id: reference.session_id.clone(), kind: 'release_terminal', text: reference.terminal_id.clone() })
	}
	for reference in subagents {
		if mut agent := agent_handle(cx, reference.agent_id) {
			if mut session := agent.sessions[reference.session_id] {
				if session.acp_thread.retained_by_tasks > 0 {
					session.acp_thread.retained_by_tasks--
				}
				should_release := session.acp_thread.retained_by_tasks == 0 && session.acp_thread.release_requested
				entity_id := session.acp_thread.entity_id
				draft := session.draft_prompt()
				agent.sessions[reference.session_id] = session.clone()
				if should_release {
					agent.release_session(reference.session_id, entity_id, draft, mut cx)
				}
			}
		}
	}
}

pub fn (handle &AcpTerminalHandle) id(cx &NativeContext) !string {
	terminal := cx.protocol_host.terminals[handle.terminal_id] or { return error('Terminal has been released') }
	return terminal.id.clone()
}

pub fn (handle &AcpTerminalHandle) wait_for_exit(mut cx NativeContext) !TaskHandle {
	mut terminal := cx.protocol_host.terminals[handle.terminal_id] or { return error('Terminal has been released') }
	mut task := cx.pending_task()
	if terminal.exited {
		task.state = .succeeded
		task.text = protocol_terminal_exit_text(terminal)
		cx.complete_task(task)
	} else {
		terminal.waiters << task.id
		cx.protocol_host.terminals[handle.terminal_id] = terminal.clone()
		cx.request(HostRequest{
			agent_id:   handle.agent_id
			session_id: handle.session_id.clone()
			kind:       'wait_for_terminal_exit'
			text:       handle.terminal_id.clone()
			payload:    {
				'task_id': task.id.str()
			}
		})
	}
	return task
}

pub fn (handle &AcpTerminalHandle) current_output(cx &NativeContext) !TerminalOutput {
	terminal := cx.protocol_host.terminals[handle.terminal_id] or { return error('Terminal has been released') }
	return TerminalOutput{ text: terminal.output.clone(), truncated: terminal.truncated, exit_code: terminal.exit_code, exit_signal: protocol_optional_string(terminal.exit_signal) }
}

pub fn (handle &AcpTerminalHandle) kill(mut cx NativeContext) ! {
	if handle.terminal_id !in cx.protocol_host.terminals {
		return error('Terminal has been released')
	}
	cx.request(HostRequest{ agent_id: handle.agent_id, session_id: handle.session_id.clone(), kind: 'kill_terminal', text: handle.terminal_id.clone() })
}

pub fn (handle &AcpTerminalHandle) was_stopped_by_user(cx &NativeContext) !bool {
	terminal := cx.protocol_host.terminals[handle.terminal_id] or { return error('Terminal has been released') }
	return terminal.stopped_by_user
}

pub fn (mut cx NativeContext) update_terminal(terminal TerminalState) {
	mut value := terminal.clone()
	if previous := cx.protocol_host.terminals[terminal.id] {
		value.waiters = previous.waiters.clone()
	}
	if value.exited {
		for id in value.waiters {
			if mut task := cx.task(id) {
				task.state = .succeeded
				task.text = protocol_terminal_exit_text(value)
				cx.complete_task(task)
			}
		}
		value.waiters.clear()
	}
	cx.protocol_host.terminals[terminal.id] = value.clone()
}

fn protocol_terminal_exit_text(terminal &TerminalState) string {
	if signal := terminal.exit_signal { return 'signal:${signal}' }
	if code := terminal.exit_code { return 'exit:${code}' }
	return 'exited'
}
