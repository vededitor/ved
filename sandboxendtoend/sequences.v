// SPDX-License-Identifier: GPL-3.0-or-later
module sandboxendtoend

// These adapters own only processes created by the fixture harness. They may
// not target external PIDs. cancel() closes outstanding pipe ends, terminates
// unreaped children, and releases retained prompt/reader work before release().
pub struct ChildStatus {
pub:
	done bool
	code int
}
pub interface NativeStop {
	now_ms() i64
	sleep_ms(delay i64)
	background_pid() ?int
	terminate_helper() !
	helper_status() !ChildStatus
	kill_helper()
	process_exists(pid int) bool
	cancel()
	release()
}

pub struct StopSession implements Drop { mut: native []NativeStop }
pub fn stop_session(native NativeStop) StopSession { return StopSession{ native: [native] } }
@[markused]
pub fn (mut value StopSession) drop() {
	if value.native.len > 0 {
		native := value.native.pop()
		native.cancel(); native.release(); drop_owned(native)
	}
	value.native = []NativeStop{}
}

/// `SIGTERM` to the helper stops the command and everything it spawned.
pub fn check_stop(session &StopSession, mut failures []string) !bool {
	native := &session.native[0]
	deadline := native.now_ms() + 10000
	mut background := -1
	for {
		if pid := native.background_pid() { background = pid; break }
		if native.now_ms() > deadline { break }
		native.sleep_ms(20)
	}
	// SAFETY: plain kill of our own, not yet reaped, child.
	native.terminate_helper()!
	stop_deadline := native.now_ms() + 5000
	mut status := -1
	for {
		value := native.helper_status() or { break }
		if value.done { status = value.code; break }
		if native.now_ms() >= stop_deadline { break }
		native.sleep_ms(20)
	}
	if status < 0 { native.kill_helper() }
	// SAFETY: signal 0 only checks whether the process exists.
	background_gone := background >= 0 && !native.process_exists(background)
	passed := status == 143 && background_gone
	if !passed { failures << 'stopping kills the command and its children' }
	return passed
}

pub struct OpenFile implements IClone {
pub:
	path string
	read bool
	write bool
}

pub interface NativePolicySequence {
	now_ms() i64
	sleep_ms(delay i64)
	held_exists() bool
	narrow_policy() ![]OpenFile
	run_write(after_restore bool) !Output
	close_holder_stdin()
	wait_holder() !
	restore_policy() !
	cancel()
	release()
}
pub struct PolicySession implements Drop {
pub mut:
	held_path string
mut:
	native []NativePolicySequence
}
pub fn policy_session(native NativePolicySequence, held_path string) PolicySession {
	return PolicySession{ held_path: held_path, native: [native] }
}
@[markused]
pub fn (mut value PolicySession) drop() {
	if value.native.len > 0 {
		native := value.native.pop()
		native.cancel(); native.release(); drop_owned(native)
	}
	value.native = []NativePolicySequence{}
	value.held_path = ''
}

/// Narrow the policy while a command holds a file open for writing: new
/// writes fail, and the open file is reported.
pub fn check_policy_update(session &PolicySession, mut failures []string) !bool {
	native := &session.native[0]
	deadline := native.now_ms() + 10000
	for !native.held_exists() && native.now_ms() < deadline { native.sleep_ms(20) }
	still_open := native.narrow_policy()!
	mut narrowed_reported := false
	for open in &still_open {
		if open.path == session.held_path && open.write && !open.read { narrowed_reported = true }
	}
	narrowed := native.run_write(false)!
	if narrowed.exit_code == 0 { failures << 'write after narrowing: expected failure, got success' }
	native.close_holder_stdin()
	native.wait_holder() or {}
	native.restore_policy()!
	restored := native.run_write(true)!
	if restored.exit_code != 0 { failures << 'write after restoring: expected success, got ${restored.exit_code}' }
	if !narrowed_reported { failures << 'narrowing reports the held file' }
	return narrowed.exit_code != 0 && restored.exit_code == 0 && narrowed_reported
}

pub interface NativeEarlyConnect {
	wait_prompt(timeout_ms i64) ![]RequestedAccess
	read_line(timeout_ms i64) !string
	terminate_helper() !
	wait_helper() !Output
	now_ms() i64
	sleep_ms(delay i64)
	prompt_cancelled() bool
	answer_prompt(allow bool) !
	join_reader() !
	cancel()
	release()
}
pub struct EarlySession implements Drop { mut: native []NativeEarlyConnect }
pub fn early_session(native NativeEarlyConnect) EarlySession { return EarlySession{ native: [native] } }
@[markused]
pub fn (mut value EarlySession) drop() {
	if value.native.len > 0 {
		native := value.native.pop()
		native.cancel(); native.release(); drop_owned(native)
	}
	value.native = []NativeEarlyConnect{}
}

/// Hold the host-leg prompt open: the app must get its local connection
/// (and run another event-loop task) before we approve the host leg, and
/// ending the execution cancels the in-flight request.
pub fn check_early_connect(session &EarlySession, cancelled bool, mut failures []string) !bool {
	native := &session.native[0]
	requests := native.wait_prompt(5000)!
	for request in &requests {
		if !request.network || request.domain || request.host.len == 0 { return error('expected a network IP prompt') }
	}
	line := native.read_line(5000) or { '' }
	responsive := line == 'connected and responsive'
	mut passed := false
	name := if cancelled { 'early connect is cancelled when its execution ends' }
		else { 'event loop progresses before the host connection is approved' }
	if cancelled {
		// SAFETY: plain kill of our own, not yet reaped, child.
		native.terminate_helper()!
		output := native.wait_helper()!
		deadline := native.now_ms() + 5000
		for !native.prompt_cancelled() && native.now_ms() < deadline { native.sleep_ms(20) }
		passed = responsive && output.exit_code == 143 && native.prompt_cancelled()
		native.answer_prompt(false)!
	} else {
		native.answer_prompt(true)!
		output := native.wait_helper()!
		passed = responsive && output.exit_code == 0
	}
	if !passed { failures << name.clone() }
	native.join_reader()!
	return passed
}
