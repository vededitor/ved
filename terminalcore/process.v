// SPDX-License-Identifier: GPL-3.0-or-later
module terminalcore

pub fn (t &Terminal) current_process() ?ProcessInfo {
	if info := t.process_info_owner() {
		defer { drop_owned(info) }
		return (t.host.call(NativeRequest{ op: .current_process, id: info.id }) or { panic(err) }).process
	}
	return none
}

// Translated terminal.rs:L2981:C185
// We can't yet reliably detect the working directory of a shell on the
// Translated terminal.rs:L2982:C186
// SSH host. Until we can do that, it doesn't make sense to display
// Translated terminal.rs:L2983:C187
// the working directory on the client and persist that.
pub fn (t &Terminal) working_directory() ?string {
	if t.is_remote_terminal { return none }
	return t.client_side_working_directory()
}

// Translated terminal.rs:L2990:C188
// Normalizes the command name of the foreground process, if one is known.
pub fn (t &Terminal) foreground_process_command_name() ?string {
	if process := t.current_process() { return foreground_process_command_from_argv(&process.argv) }
	return none
}

// Translated terminal.rs:L3002:C189
// Returns the working directory of the process that's connected to the PTY.
// Translated terminal.rs:L3003:C190
// That means it returns the working directory of the local shell or program
// Translated terminal.rs:L3004:C191
// that's running inside the terminal.
// Translated terminal.rs:L3005:C192
// Source comment separator retained.
// Translated terminal.rs:L3006:C193
// This does *not* return the working directory of the shell that runs on the
// Translated terminal.rs:L3007:C194
// remote host, in case Zed is connected to a remote host.
pub fn (t &Terminal) client_side_working_directory() ?string {
	if process := t.current_process() { return process.cwd.clone() }
	return none
}

pub fn (mut t Terminal) record_cwd_change(directory string) {
	if t.is_remote_terminal { return }
	position := t.pending_cwd_boundary or {
		metrics := t.metrics()
		scrollback_position(metrics.cursor_line, metrics.history_size)
	}
	t.pending_cwd_boundary = none
	t.cwd_history << CwdHistoryEntry{ scrollback_position: position, working_directory: directory }
}

pub fn (mut t Terminal) reset_cwd_history() {
	t.pending_cwd_boundary = none
	t.cwd_history.clear()
	if directory := t.working_directory() {
		t.cwd_history << CwdHistoryEntry{ scrollback_position: -2147483647 - 1, working_directory: directory }
	}
}

// Translated terminal.rs:L3048:C195
// Once the scrollback cap is reached, evictions move retained lines without changing
// Translated terminal.rs:L3049:C196
// `history_size`, so stored row offsets no longer identify their original lines.
pub fn (t &Terminal) cwd_at_line(line int, history_size int) ?string {
	// Once scrollback evicts rows at its cap, retained offsets no longer identify
	// old commands. Fall back to the live working directory rather than guess.
	if t.is_remote_terminal || t.cwd_history.len == 0 || history_size >= t.term_config.scrolling_history {
		return t.working_directory()
	}
	position := scrollback_position(line, history_size)
	for i := t.cwd_history.len - 1; i >= 0; i-- {
		if t.cwd_history[i].scrollback_position <= position {
			return t.cwd_history[i].working_directory.clone()
		}
	}
	return t.working_directory()
}

pub fn scrollback_position(line int, history_size int) int {
	history := i64(int_max(0, history_size))
	sum := history + i64(line)
	return if sum > 2147483647 {
		2147483647
	} else if sum < (-2147483647 - 1) {
		-2147483647 - 1
	} else {
		int(sum)
	}
}

pub fn (t &Terminal) title(truncate bool) string {
	if task := t.task_state {
		return if truncate {
			truncate_label(&task.spawned_task.label, 25)
		} else {
			task.spawned_task.full_label.clone()
		}
	}
	if title := t.title_override { return title.clone() }
	if process := t.current_process() {
		// Path::file_name follows the host platform. Paths are already normalized by
		// the native process-info adapter; a root directory has no file name.
		mut path := process.cwd.trim_right('/')
		$if windows {
			path = path.replace('\\', '/').trim_right('/')
		}
		mut file := if path == '/' || path.len == 0 { '' } else { path.all_after_last('/') }
		mut name := process.name.clone()
		if process.argv.len > 0 { name += ' ' + process.argv[1..].join(' ') }
		if truncate {
			file = truncate_label(&file, 25)
			name = truncate_label(&name, 25)
		}
		return '${file} — ${name}'
	}
	return 'Terminal'
}

// Translated terminal.rs:L3128:C197
// First kill the foreground process group (the command running in the shell)
// Translated terminal.rs:L3130:C198
// Then kill the shell itself so that the terminal exits properly
// Translated terminal.rs:L3131:C199
// and wait_for_completed_task can complete
// Translated terminal.rs:L3135:C200
// Non-PTY task terminals own their subprocess directly.
pub fn (mut t Terminal) kill_active_task() {
	if task := t.task() {
		defer { drop_owned(task) }
		if task.status.kind == .running {
			if info := t.process_info_owner() {
				defer { drop_owned(info) }
				t.host.effect(NativeRequest{ op: .kill_current_process, id: info.id })
				t.host.effect(NativeRequest{ op: .kill_child_process, id: info.id })
			} else {
				t.kill_subprocess_child()
			}
		}
	}
}

// Translated terminal.rs:L3144:C201
// Returns whether this terminal still owns its live PTY sender.
pub fn (t &Terminal) has_active_pty_resources() bool {
	return t.terminal_type == .pty && t.pty_sender != none
}

// Translated terminal.rs:L3155:C202
// Releases live PTY resources, including the parse buffer used by
// Translated terminal.rs:L3156:C203
// [`Terminal.write_output`], while retaining process metadata and buffered
// Translated terminal.rs:L3157:C204
// output.
// Translated terminal.rs:L3158:C205
// Source comment separator retained.
// Translated terminal.rs:L3159:C206
// Calling this method after the resources have already been released is a no-op.
// Translated terminal.rs:L3170:C207
// The terminal is retained past the command, so drop the parse buffer's
// Translated terminal.rs:L3171:C208
// reservation; `write_output` builds a new one if it is called again.
pub fn (mut t Terminal) release_pty_resources() {
	if t.terminal_type != .pty || t.pty_sender == none { return }
	// Clone the process metadata into the delayed continuation. Releasing the
	// terminal or the sender cannot invalidate the final kill after 100ms.
	if sender := t.pty_sender {
		defer { drop_owned(sender) }
		t.output_parser = none
		t.host.effect(NativeRequest{ op: .pty_shutdown, id: sender.id })
	}
	t.pty_sender = none
	if info := t.process_info_owner() {
		defer { drop_owned(info) }
		t.host.effect(NativeRequest{ op: .terminate_child_process, id: info.id })
		now := (t.host.call(NativeRequest{ op: .now_ms }) or { panic(err) }).value
		t.host.detach(BackgroundTask{ kind: .delayed_kill, host: t.host.clone(), resource: info.clone(), deadline_ms: now + 100 })
	}
}

pub fn (t &Terminal) pid() ?int {
	if info := t.process_info_owner() {
		defer { drop_owned(info) }
		r := t.host.call(NativeRequest{ op: .pid, id: info.id }) or { panic(err) }
		if r.ready { return r.number }
	}
	return none
}

// The PID getter is represented by a retained process-info lease. It cannot
// dangle when a caller keeps it longer than the terminal's live PTY resources.
pub fn (t &Terminal) pid_getter() ?NativeHandle { return t.process_info_owner() }

pub fn (t &Terminal) task() ?TaskState {
	if task := t.task_state { return task.clone() }
	return none
}

pub fn (t &Terminal) wait_for_completed_task() PendingCompletion {
	if task := t.task() {
		defer { drop_owned(task) }
		if task.status.kind == .running {
			return PendingCompletion{ receiver: task.completion_rx.clone() }
		}
		ready := task.completion_rx.poll()
		if ready.ready { return PendingCompletion{ ready: true, status: ready.status } }
	}
	return PendingCompletion{ ready: true }
}

// Translated terminal.rs:L3231:C209
// For interactive shells (no task), we need to differentiate:
// Translated terminal.rs:L3232:C210
// 1. User-initiated exits (typed "exit", Ctrl+D, etc.) - always close,
// Translated terminal.rs:L3233:C211
//    even if the shell exits with a non-zero code (e.g. after `false`).
// Translated terminal.rs:L3234:C212
// 2. Shell spawn failures (bad $SHELL) - don't close, so the user sees
// Translated terminal.rs:L3235:C213
//    the error. Spawn failures never receive keyboard input.
// Translated terminal.rs:L3270:C214
// SAFETY: the invocation happens on non `TaskStatus::Running` tasks, once,
// Translated terminal.rs:L3271:C215
// after either `BackendEventKind.Exit` or `BackendEventKind.ChildExit` events that are spawned
// Translated terminal.rs:L3272:C216
// when Zed task finishes and no more output is made.
// Translated terminal.rs:L3273:C217
// After the task summary is output once, no more text is appended to the terminal.
pub fn (mut t Terminal) register_task_finished(status ?ExitStatus, _ &UiContext) {
	t.send_completion(status)
	if e := status { t.child_exited = e }
	t.complete_init_command_startup_handshake()
	if t.task_state == none {
		mut should_close := t.keyboard_input_sent
		if !should_close {
			if e := t.child_exited { should_close = e.code == ?int(0) } else { should_close = true }
		}
		if should_close { t.host.emit(Event{ kind: .close_terminal }) }
		return
	}
	// Keep the source field owning its receiver while status is computed. A
	// mutable option binding moves the payload in ownership mode, so replace
	// the complete snapshot explicitly before emitting task completion effects.
	mut task := t.task() or { return }
	if task.status.kind != .running {
		drop_owned(task)
		return
	}
	mut code := ?int(none)
	if e := status { code = e.code }
	if exit_code := code {
		task.status.register_task_exit(exit_code)
	} else {
		task.status.register_terminal_exit()
	}
	success, task_line, command_line := task_summary(&task, status)
	mut lines := []string{}
	if task.spawned_task.show_summary { lines << task_line }
	if task.spawned_task.show_command { lines << command_line }
	hide := task.spawned_task.hide
	t.task_state = task
	if lines.len > 0 {
		t.host.effect(NativeRequest{ op: .append_text_to_term, id: t.term.id, strings: lines })
	}
	if hide == .always || (hide == .on_success && success) {
		t.host.emit(Event{ kind: .close_terminal })
	}
}

pub fn task_summary(task &TaskState, status ?ExitStatus) (bool, string, string) {
	label := task.spawned_task.full_label.replace('\r\n', '\r').replace('\n', '\r')
	mut suffix := 'finished'
	mut success := false
	if e := status {
		if code := e.code {
			if code == 0 {
				success = true
				suffix = 'finished successfully'
			} else {
				suffix = 'finished with exit code: ${code}'
			}
		} else if signal := e.signal {
			suffix = 'terminated by signal: ${signal}'
		}
	}
	command := task.spawned_task.command_label.replace('\r\n', '\r').replace('\n', '\r')
	return success, '⏵ Task `${label}` ${suffix}', '⏵ Command: ${command}'
}

@[markused]
pub fn (mut t Terminal) drop() {
	if t.dropped { return }
	t.dropped = true
	t.subprocess = none
	t.release_pty_resources()
	t.init_command_startup_tx = none
	t.completion_tx = none
	t.task_state = none
	t.output_parser = none
	t.event_loop = none
	t.events_receiver = none
	t.process_info = none
	t.events = []InternalEvent{}
	t.matches = []Range{}
	t.last_content = Content{}
	t.breadcrumb_text = ''
	t.title_override = none
	t.mouse_down_hyperlink = none
	t.shell_program = none
	t.template = CopyTemplate{}
	t.activation_script = []string{}
	t.init_command_startup_marker = none
	t.cwd_history = []CwdHistoryEntry{}
	t.term.drop()
	t.host.drop()
}

// Translated terminal.rs:L3373:C224
// Owns a non-PTY task subprocess and the background task pumping its output
// Translated terminal.rs:L3374:C225
// into the terminal emulator. Used by headless hosts (e.g. the eval CLI) where
// Translated terminal.rs:L3375:C226
// PTY allocation fails with `ENOTTY`. Dropping this kills the child.
pub fn (s &SubprocessHandle) kill() {
	s.child.effect(NativeRequest{ op: .kill_subprocess, id: s.child.id })
}

@[markused]
pub fn (mut s SubprocessHandle) drop() {
	if s.dropped { return }
	s.dropped = true
	s.kill()
	if token := s.reader {
		defer { drop_owned(token) }
		s.child.effect(NativeRequest{ op: .cancel_task, id: token.id })
	}
	s.reader = none
	s.child.drop()
}

pub enum BackgroundKind {
	delayed_kill
	subprocess
}

pub struct BackgroundTask {
pub mut:
	kind          BackgroundKind
	host          Host
	resource      NativeHandle
	term          ?NativeHandle
	stdout        ?NativeHandle
	stderr        ?NativeHandle
	stdout_parser ?NativeHandle
	stderr_parser ?NativeHandle
	token         ?NativeHandle
	events        ?NativeHandle
	stdout_lf     LfState
	stderr_lf     LfState
	stdout_done   bool
	stderr_done   bool
	deadline_ms   u64
	done          bool
}

// Translated terminal.rs:L3389:C227
// Spawns `program`/`args` as a plain subprocess with piped stdout/stderr and
// Translated terminal.rs:L3390:C228
// drives its output into `term`, mirroring what the Alacritty event loop does
// Translated terminal.rs:L3391:C229
// for a PTY but without one. Used when [`HeadlessTerminal`] is enabled.
// Translated terminal.rs:L3421:C230
// stdout and stderr are pumped concurrently, each through its own
// Translated terminal.rs:L3422:C231
// parser; the shared term mutex serializes grid mutation.
// Translated terminal.rs:L3461:C232
// Both pipes are closed, so the child has exited or is about to.
// Translated terminal.rs:L3462:C233
// Poll for its status without holding the lock across an await.
pub fn spawn_task_subprocess(h &Host, program string, args []string, env map[string]string, directory ?string, term &NativeHandle, events &NativeHandle) !SubprocessHandle {
	reply := h.call(NativeRequest{ op: .spawn_subprocess, text: program, strings: args, env: env, working_directory: directory })!
	child := new_handle(reply.id, .subprocess, h)
	token_reply := h.call(NativeRequest{ op: .new_task_token })!
	token := new_handle(token_reply.id, .task, h)
	stdout := if reply.second_id != 0 {
		?NativeHandle(new_handle(reply.second_id, .pipe, h))
	} else {
		none
	}
	stderr := if reply.third_id != 0 {
		?NativeHandle(new_handle(reply.third_id, .pipe, h))
	} else {
		none
	}
	h.detach(BackgroundTask{ kind: .subprocess, host: h.clone(), resource: child.clone(), term: term.clone(), events: events.clone(), stdout: stdout, stderr: stderr, stdout_done: reply.second_id == 0, stderr_done: reply.third_id == 0, token: token.clone() })
	return SubprocessHandle{ child: child, reader: token }
}

// Each pipe has its own parser and CRLF carry state. Both are polled without
// blocking; grid mutation is serialized by the native Alacritty mutex. A
// scheduler can run many such state machines concurrently on its executor.
pub fn (mut work BackgroundTask) poll(now_ms u64) !bool {
	if work.done { return true }
	if work.kind == .delayed_kill {
		if now_ms < work.deadline_ms { return false }
		work.host.call(NativeRequest{ op: .kill_child_process, id: work.resource.id })!
		work.done = true
		return true
	}
	if token := work.token_owner() {
		defer { drop_owned(token) }
		if (work.host.call(NativeRequest{ op: .task_cancelled, id: token.id })!).boolean {
			work.done = true
			return true
		}
	}
	if !work.stdout_done { work.pump_pipe(true)! }
	if !work.stderr_done { work.pump_pipe(false)! }
	if !work.stdout_done || !work.stderr_done { return false }
	if now_ms < work.deadline_ms { return false }
	result := work.host.call(NativeRequest{ op: .try_child_status, id: work.resource.id }) or {
		work.host.warn('failed to get subprocess exit status: ${err}')
		work.finish_subprocess(none)!
		return true
	}
	if !result.ready {
		work.deadline_ms = now_ms + 20
		return false
	}
	work.finish_subprocess(result.exit_status)!
	return true
}

fn (mut work BackgroundTask) pump_pipe(stdout bool) ! {
	pipe := work.pipe_owner(stdout)
	reader := pipe or { return }
	defer { drop_owned(reader) }
	r := work.host.call(NativeRequest{ op: .read_pipe, id: reader.id, count: 8192 }) or {
		work.host.warn('failed to read subprocess output: ${err}')
		if stdout {
			work.stdout_done = true
			work.stdout = none
		} else {
			work.stderr_done = true
			work.stderr = none
		}
		return
	}
	if !r.ready { return }
	if r.bytes.len == 0 {
		if stdout {
			work.stdout_done = true
			work.stdout = none
		} else {
			work.stderr_done = true
			work.stderr = none
		}
		return
	}
	mut converted := []u8{}
	if stdout {
		converted = convert_lf_to_crlf(&r.bytes, mut work.stdout_lf)
	} else {
		converted = convert_lf_to_crlf(&r.bytes, mut work.stderr_lf)
	}
	if stdout && work.stdout_parser == none {
		id := (work.host.call(NativeRequest{ op: .new_parser })!).id
		work.stdout_parser = new_handle(id, .parser, &work.host)
	}
	if !stdout && work.stderr_parser == none {
		id := (work.host.call(NativeRequest{ op: .new_parser })!).id
		work.stderr_parser = new_handle(id, .parser, &work.host)
	}
	parser := work.parser_owner(stdout)
	if p := parser {
		defer { drop_owned(p) }
		if term := work.term_owner() {
			defer { drop_owned(term) }
			work.host.call(NativeRequest{ op: .parse_output, id: term.id, second_id: p.id, bytes: converted })!
		}
	}
	if events := work.events_owner() {
		defer { drop_owned(events) }
		work.host.call(NativeRequest{ op: .send_pty_event, id: events.id, pty_event: PtyEvent{ event: BackendEvent{ kind: .wakeup } } })!
	}
}

fn (mut work BackgroundTask) finish_subprocess(status ?ExitStatus) ! {
	work.host.call(NativeRequest{ op: .close_child, id: work.resource.id })!
	if events := work.events_owner() {
		defer { drop_owned(events) }
		work.host.call(NativeRequest{
			op:        .send_pty_event
			id:        events.id
			pty_event: PtyEvent{
				event: BackendEvent{
					kind:        if status != none {
						.child_exit
					} else {
						.exit
					}
					exit_status: status
				}
			}
		})!
	}
	work.done = true
}
