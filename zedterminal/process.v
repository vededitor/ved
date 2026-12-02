// SPDX-License-Identifier: GPL-3.0-or-later
module zedterminal

pub struct OptionalText implements Owned {
pub:
	value ?string
}
pub fn (t &Terminal) client_side_working_directory() !OptionalText {
	processes := t.process_snapshot()!
	if processes.len == 0 { return OptionalText{} }
	return OptionalText{value: processes[0].cwd.clone()}
}
pub fn (t &Terminal) working_directory() !OptionalText {
	// Client paths must never be presented as the remote shell's working directory.
	if t.is_remote_terminal { return OptionalText{} }
	return t.client_side_working_directory()
}
pub fn (t &Terminal) foreground_process_command_name() !OptionalText {
	processes := t.process_snapshot()!
	if processes.len == 0 { return OptionalText{} }
	return OptionalText{value: foreground_process_command_from_argv(&processes[0].argv)}
}
pub fn (mut t Terminal) record_cwd_change(directory string) ! {
	if t.is_remote_terminal { return }
	mut position := 0
	if pending := t.pending_cwd_boundary { position = pending; t.pending_cwd_boundary = none }
	else {
		line := t.call(.cursor_line)!
		history := t.call(.history_size)!
		position = scrollback_position(line.number, history.number)
	}
	t.cwd_history << CwdHistoryEntry{scrollback_position: position, working_directory: directory}
}
pub fn (mut t Terminal) reset_cwd_history() ! {
	t.pending_cwd_boundary = none
	directory := t.working_directory()!
	t.cwd_history.clear()
	if cwd := directory.value { t.cwd_history << CwdHistoryEntry{scrollback_position: -2147483647-1, working_directory: cwd.clone()} }
}
pub fn (t &Terminal) cwd_at_line(line int, history int) !OptionalText {
	// At the scrollback cap, evictions invalidate old absolute row coordinates.
	if t.is_remote_terminal || t.cwd_history.len == 0 || history >= t.term_config.scrolling_history { return t.working_directory() }
	position := scrollback_position(line, history)
	for i := t.cwd_history.len-1; i >= 0; i-- {
		if t.cwd_history[i].scrollback_position <= position { return OptionalText{value: t.cwd_history[i].working_directory.clone()} }
	}
	return t.working_directory()
}
pub fn scrollback_position(line int, history int) int {
	value := i64(history)+i64(line)
	if value > 2147483647 { return 2147483647 }
	if value < -2147483648 { return -2147483647-1 }
	return int(value)
}
pub fn (t &Terminal) title(truncate bool) !string {
	if t.task_state.len > 0 {
		if truncate { return truncate_and_trailoff(&t.task_state[0].spawned_task.label, 25) }
		return t.task_state[0].spawned_task.full_label.clone()
	}
	if title := t.title_override { return title.clone() }
	processes := t.process_snapshot()!
	if processes.len == 0 { return 'Terminal' }
	process := &processes[0]
	mut native_path := process.cwd.clone()
	if t.host.platform == .windows { native_path = native_path.replace('\\', '/') }
	parts := native_path.trim_right('/').split('/')
	mut directory := if parts.len > 0 { parts[parts.len-1].clone() } else { '' }
	mut name := process.name.clone()
	if process.argv.len > 0 { name += ' ' + process.argv[1..].join(' ') }
	if truncate { directory = truncate_and_trailoff(&directory, 25); name = truncate_and_trailoff(&name, 25) }
	return directory + ' — ' + name
}
pub fn (mut t Terminal) kill_active_task() ! {
	if t.task_state.len == 0 || t.task_state[0].status != .running { return }
	if t.terminal_type == .pty {
		t.native_effect(NativeCall{kind: .kill_current_process, handles: t.process_info.clone()})!
		t.native_effect(NativeCall{kind: .kill_child_process, handles: t.process_info.clone()})!
	} else if t.subprocess.len > 0 { t.subprocess[0].kill(&t.host)! }
}
pub fn (t &Terminal) has_active_pty_resources() bool { return t.terminal_type == .pty && t.pty_resources.len > 0 }
pub fn (mut t Terminal) release_pty_resources() ! {
	if !t.has_active_pty_resources() { return }
	pty := t.pty_resources.pop()
	// Release parser reservation while retaining metadata and scrollback.
	t.output_processor.clear()
	t.native_effect(NativeCall{kind: .pty_shutdown, handles: [pty]})!
	t.native_effect(NativeCall{kind: .terminate_child_process, handles: t.process_info.clone()})!
	// Native timer retains a cloned process lease until the 100ms fallback kill.
	t.native_effect(NativeCall{kind: .delayed_kill, handles: t.process_info.clone(), delay_ms: 100})!
}
pub struct OptionalPid implements Copy {
pub:
	value ?u64
}
pub fn (t &Terminal) pid() !OptionalPid {
	processes := t.process_snapshot()!
	if processes.len == 0 { return OptionalPid{} }
	return OptionalPid{value: processes[0].pid}
}
pub fn (t &Terminal) pid_getter() ?&NativeHandle { if t.process_info.len == 0 { return none }; return &t.process_info[0] }
pub fn (t &Terminal) task() ?&TaskState {
	if t.task_state.len == 0 { return none }
	return &t.task_state[0]
}
pub fn (t &Terminal) wait_for_completed_task() !NativeReply {
	if t.task_state.len == 0 { return NativeReply{} }
	task := &t.task_state[0]
	if task.status == .running { return t.host.call(NativeCall{kind: .wait_completion, handles: [task.completion_rx.clone()]}) }
	return t.host.call(NativeCall{kind: .receive_ready, handles: [task.completion_rx.clone()]})
}
pub fn (mut t Terminal) register_task_finished(status ?ExitStatus) ! {
	if t.completion_tx.len > 0 { t.native_effect(NativeCall{kind: .send_completion, handles: t.completion_tx.clone(), status: status}) or {} }
	if exit := status { t.child_exited = exit }
	t.complete_init_command_startup_handshake()!
	if t.task_state.len == 0 {
		mut should_close := t.keyboard_input_sent
		if !should_close {
			if exit := t.child_exited {
				if code := exit.code { should_close = code == 0 }
			} else { should_close = true }
		}
		if should_close { t.emit(.close_terminal)! }
		return
	}
	if t.task_state[0].status != .running { return }
	mut code := ?int(none)
	if exit := status { code = exit.code }
	if error_code := code { t.task_state[0].register_task_exit(error_code) }
	else { t.task_state[0].register_terminal_exit() }
	success, task_line, command_line := task_summary(&t.task_state[0], status)
	mut lines := []string{}
	if t.task_state[0].spawned_task.show_summary { lines << task_line }
	if t.task_state[0].spawned_task.show_command { lines << command_line }
	hide := t.task_state[0].spawned_task.hide
	// A task leaves Running once; no subsequent output may follow this summary.
	if lines.len > 0 { t.native_effect(NativeCall{kind: .append_text, handles: [t.term.clone()], strings: lines})! }
	if hide == .always || (hide == .on_success && success) { t.emit(.close_terminal)! }
}
pub fn (t &Terminal) vi_mode_enabled() bool { return t.vi_enabled }
pub fn (s &SubprocessHandle) kill(host &Host) ! { host.effect(NativeCall{kind: .child_kill, handles: [s.child.clone()]})! }

pub fn spawn_task_subprocess(program string, args []string, env map[string]string, cwd ?string, term NativeHandle, events_tx NativeHandle, host &Host) !SubprocessHandle {
	// Spawn uses null stdin and distinct piped stdout/stderr. Native spawn is the
	// external process primitive; the output/exit state machine is poll_subprocess.
	spawned := host.call(NativeCall{kind: .spawn_subprocess, text: program, strings: args, env: env, directory: cwd})!
	if spawned.handles.len != 3 { return error('subprocess adapter must return child, stdout and stderr leases') }
	reader := one_handle(host.call(NativeCall{kind: .new_subprocess_reader, handles: [spawned.handles[0].clone(), spawned.handles[1].clone(), spawned.handles[2].clone(), term, events_tx], count: 8192, delay_ms: 20})!)!
	stdout_parser := one_handle(host.call(NativeCall{kind: .new_output_parser})!)!
	stderr_parser := one_handle(host.call(NativeCall{kind: .new_output_parser})!)!
	return SubprocessHandle{child: spawned.handles[0].clone(), reader: reader, stdout_pipe: spawned.handles[1].clone(), stderr_pipe: spawned.handles[2].clone(), stdout_parser: stdout_parser, stderr_parser: stderr_parser}
}
pub fn (mut t Terminal) poll_subprocess() !bool {
	if t.subprocess.len == 0 { return true }
	// Each pipe has independent CRLF and VTE state; the grid adapter serializes writes.
	for stream in 0 .. 2 {
		done := if stream == 0 { t.subprocess[0].stdout_done } else { t.subprocess[0].stderr_done }
		if done { continue }
		pipe := if stream == 0 { t.subprocess[0].stdout_pipe.clone() } else { t.subprocess[0].stderr_pipe.clone() }
		read := t.host.call(NativeCall{kind: .pipe_read, handles: [pipe], count: 8192})!
		if read.closed || read.error_text != none {
			if stream == 0 { t.subprocess[0].stdout_done = true } else { t.subprocess[0].stderr_done = true }
			if message := read.error_text { t.native_effect(NativeCall{kind: .log_error, text: message.clone()}) or {} }
			continue
		}
		if !read.flag { continue }
		mut previous := if stream == 0 { t.subprocess[0].stdout_previous_cr } else { t.subprocess[0].stderr_previous_cr }
		bytes := convert_lf_to_crlf(&read.bytes, mut previous)
		parser := if stream == 0 { t.subprocess[0].stdout_parser.clone() } else { t.subprocess[0].stderr_parser.clone() }
		if stream == 0 { t.subprocess[0].stdout_previous_cr = previous } else { t.subprocess[0].stderr_previous_cr = previous }
		t.native_effect(NativeCall{kind: .parse_output, handles: [t.term.clone(), parser], bytes: bytes})!
		t.process_pty_event(BackendEvent{kind: .wakeup})!
	}
	if !t.subprocess[0].stdout_done || !t.subprocess[0].stderr_done { return false }
	status := t.host.call(NativeCall{kind: .child_status, handles: [t.subprocess[0].child.clone()]})!
	if !status.flag && status.error_text == none {
		t.native_effect(NativeCall{kind: .yield_executor, delay_ms: 20})!
		return false
	}
	t.native_effect(NativeCall{kind: .release_child, handles: [t.subprocess[0].child.clone()]})!
	if status.error_text != none { t.process_pty_event(BackendEvent{kind: .exit})! }
	else { t.process_pty_event(BackendEvent{kind: .child_exit, exit_status: status.status})! }
	return true
}
pub fn (mut t Terminal) drop() {
	for subprocess in t.subprocess { subprocess.kill(&t.host) or {} }
	t.release_pty_resources() or {}
	// In V ownership mode a custom drop replaces recursive field cleanup.
	// Release the owned fields explicitly after the Rust destructor's side effects.
	drop_owned(t.subprocess)
	drop_owned(t.completion_tx)
	drop_owned(t.term)
	drop_owned(t.pty_resources)
	drop_owned(t.process_info)
	drop_owned(t.output_processor)
	drop_owned(t.output_events_tx)
	drop_owned(t.events)
	drop_owned(t.matches)
	drop_owned(t.content)
	drop_owned(t.breadcrumb_text)
	drop_owned(t.title_override)
	drop_owned(t.hyperlink_regex_searches)
	drop_owned(t.task_state)
	drop_owned(t.mouse_down_hyperlink)
	drop_owned(t.shell_program)
	drop_owned(t.template)
	drop_owned(t.activation_script)
	drop_owned(t.init_command_startup_marker)
	drop_owned(t.init_command_startup_tx)
	drop_owned(t.event_loop_task)
	drop_owned(t.cwd_history)
	drop_owned(t.host)
}
