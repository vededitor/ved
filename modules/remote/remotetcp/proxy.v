// SPDX-License-Identifier: GPL-3.0-or-later
// Port of crates/remote_server/src/tcp.rs at 1ee5d079.
module remotetcp

import json2
import sync.arc

pub const startup_prefix = '\x00zed-dap-proxy-startup:'

pub enum Stream {
	client_input
	adapter_output
}

pub enum Readiness {
	pending
	ready
}

pub enum ConnectState {
	pending
	connected
	refused
}

pub struct ReadPoll {
pub:
	state Readiness
	bytes []u8
}

pub struct StatusPoll {
pub:
	ready  bool
	status string
}

pub struct SpawnOptions {
pub:
	stdin_null       bool
	stdout_to_stderr bool
	stderr_inherit   bool
}

pub struct ProcessHooks {
pub:
	kill fn (int) ! = missing_kill
}

fn missing_kill(_ int) ! { return error('native process kill is not connected') }

pub struct AdapterProcess implements Owned, Drop {
pub:
	id    int
	kills arc.Atomic[int]
mut:
	hooks  arc.Arc[ProcessHooks]
	active bool = true
}

pub fn new_adapter_process(id int, hooks ProcessHooks) AdapterProcess {
	return AdapterProcess{ id: id, hooks: arc.new(hooks), kills: arc.new_atomic(0) }
}

pub fn (mut process AdapterProcess) kill() ! {
	if !process.active { return }
	process.kills.add(1)
	process.hooks.get().kill(process.id)!
}

pub fn (mut process AdapterProcess) drop() {
	if process.active { process.kill() or {} }
	process.hooks.drop()
	process.kills.drop()
}

// Poll methods are the missing smol/native-I/O boundary. They must be
// nonblocking; write returns zero while pending and flush returns false.
pub interface Driver {
mut:
	now_millis() u64
	spawn(command &[]string, options SpawnOptions) !AdapterProcess
	child_status(process &AdapterProcess) !StatusPoll
	connect(address &string) !ConnectState
	read(stream Stream, limit int) !ReadPoll
	write(stream Stream, bytes &[]u8) !int
	flush(stream Stream) !bool
	disconnected() !bool
	report_startup(message &string) !
	log_error(message string)
}

pub struct Forwarder {
mut:
	buffer   []u8
	written  int
	flushing bool
}

pub fn forward(mut forwarder Forwarder, stream Stream, mut driver Driver) !bool {
	for {
		if forwarder.flushing {
			if !driver.flush(stream)! { return false }
			forwarder.buffer = []u8{}
			forwarder.written = 0
			forwarder.flushing = false
		}
		if forwarder.buffer.len > 0 {
			remaining := forwarder.buffer[forwarder.written..].clone()
			written := driver.write(stream, &remaining)!
			if written < 0 || written > remaining.len { return error('invalid native write count') }
			if written == 0 { return false }
			forwarder.written += written
			if forwarder.written == forwarder.buffer.len { forwarder.flushing = true }
			continue
		}
		read := driver.read(stream, 8192)!
		if read.state == .pending { return false }
		if read.bytes.len == 0 { return true }
		if read.bytes.len > 8192 {
			return error('native reader exceeded the requested buffer size')
		}
		forwarder.buffer = read.bytes.clone()
	}
	return false
}

enum Phase {
	initial
	startup
	forwarding
	reaping
	complete
}

pub struct ProxyTask implements Owned, Drop {
mut:
	address          string
	command          []string
	timeout          u64
	deadline         u64
	retry_at         u64
	connecting       bool
	phase            Phase
	process          []AdapterProcess
	startup_input    []u8
	input            Forwarder
	output           Forwarder
	failure          string
	startup_reported bool
	kill_requested   bool
}

pub fn proxy(address string, timeout_millis u64, command &[]string) ProxyTask {
	return ProxyTask{ address: address, timeout: timeout_millis, command: command.clone() }
}

pub fn (task &ProxyTask) finished() bool { return task.phase == .complete }

fn (mut task ProxyTask) finish(failure string) {
	task.failure = failure
	task.phase = .reaping
}

fn (mut task ProxyTask) report(failure &string, mut driver Driver) ! {
	// A leading newline separates the status even if adapter logs lack a newline.
	status := if failure.len == 0 { 'null' } else { json2.encode(*failure) }
	message := '\n${startup_prefix}${status}\n'
	driver.report_startup(&message) or { return error('Reporting TCP debug adapter startup: ${err.msg()}') }
	task.startup_reported = true
}

pub fn (mut task ProxyTask) poll(mut driver Driver) !bool {
	if task.phase == .initial {
		if task.command.len > 0 {
			// Adapter logs must not be mixed with the DAP messages on stdout.
			process := driver.spawn(&task.command, SpawnOptions{ stdin_null: true, stdout_to_stderr: true, stderr_inherit: true }) or {
				reason := err.msg()
				task.report(&reason, mut driver) or {
					task.finish(err.msg())
					return task.reap(mut driver)
				}
				task.finish(reason.clone())
				return task.reap(mut driver)
			}
			task.process << process
		}
		start := driver.now_millis()
		task.deadline = if task.timeout > max_u64 - start { max_u64 } else { start + task.timeout }
		task.retry_at = start
		task.phase = .startup
	}
	if task.phase == .startup {
		// Preserve select_biased priority: child exit, connection, timeout, input.
		if task.process.len > 0 {
			status := driver.child_status(&task.process[0]) or {
				reason := err.msg()
				task.report(&reason, mut driver) or {
					task.finish(err.msg())
					return task.reap(mut driver)
				}
				task.finish(reason.clone())
				return task.reap(mut driver)
			}
			if status.ready {
				reason := 'Debug adapter exited before connecting to ${task.address}: ${status.status}'
				task.report(&reason, mut driver) or {
					task.finish(err.msg())
					return task.reap(mut driver)
				}
				task.finish(reason.clone())
				return task.reap(mut driver)
			}
		}
		now := driver.now_millis()
		if task.connecting || now >= task.retry_at {
			state := driver.connect(&task.address) or { ConnectState.refused }
			match state {
				.connected {
					empty := ''
					task.report(&empty, mut driver) or {
						task.finish(err.msg())
						return task.reap(mut driver)
					}
					task.input.buffer = task.startup_input.clone()
					task.startup_input.clear()
					task.phase = .forwarding
				}
				.pending { task.connecting = true }
				.refused {
					task.connecting = false
					task.retry_at = if now > max_u64 - 100 { max_u64 } else { now + 100 }
				}
			}
		}
		if task.phase == .startup {
			if now >= task.deadline {
				reason := 'Connection to TCP DAP timeout ${task.address}'
				task.report(&reason, mut driver) or {
					task.finish(err.msg())
					return task.reap(mut driver)
				}
				task.finish(reason.clone())
				return task.reap(mut driver)
			}
			read := driver.read(.client_input, 8192) or {
				reason := 'Reading DAP input during startup: ${err.msg()}'
				task.report(&reason, mut driver) or {
					task.finish(err.msg())
					return task.reap(mut driver)
				}
				task.finish(reason.clone())
				return task.reap(mut driver)
			}
			if read.state == .ready {
				if read.bytes.len == 0 {
					task.finish('')
					return task.reap(mut driver)
				}
				if read.bytes.len > 8192 {
					task.finish('native reader exceeded startup buffer size')
					return task.reap(mut driver)
				}
				task.startup_input << read.bytes
			}
			return false
		}
	}
	if task.phase == .forwarding {
		input_done := forward(mut task.input, .client_input, mut driver) or {
			task.finish('Forwarding DAP input: ${err.msg()}')
			return task.reap(mut driver)
		}
		if input_done {
			task.finish('')
			return task.reap(mut driver)
		}
		output_done := forward(mut task.output, .adapter_output, mut driver) or {
			task.finish('Forwarding DAP output: ${err.msg()}')
			return task.reap(mut driver)
		}
		if output_done {
			task.finish('')
			return task.reap(mut driver)
		}
		disconnected := driver.disconnected() or {
			task.finish('Watching DAP client disconnect: ${err.msg()}')
			return task.reap(mut driver)
		}
		if disconnected { task.finish('') } else { return false }
	}
	return task.reap(mut driver)
}

fn (mut task ProxyTask) reap(mut driver Driver) !bool {
	if task.phase == .complete {
		if task.failure.len > 0 { return error(task.failure.clone()) }
		return true
	}
	if task.process.len > 0 {
		if !task.kill_requested {
			task.process[0].kill() or { driver.log_error(err.msg()) }
			task.kill_requested = true
		}
		status := driver.child_status(&task.process[0]) or {
			task.process[0].active = false
			task.phase = .complete
			task.failure = 'Waiting for debug adapter: ${err.msg()}'
			return error(task.failure.clone())
		}
		if !status.ready { return false }
		task.process[0].active = false
	}
	task.phase = .complete
	if task.failure.len > 0 { return error(task.failure.clone()) }
	return true
}

pub fn (mut task ProxyTask) drop() {
	for task.process.len > 0 {
		mut process := task.process.pop()
		process.drop()
	}
	unsafe {
		task.process.free()
		task.address.free()
		task.command.free()
		task.startup_input.free()
		task.input.buffer.free()
		task.output.buffer.free()
		task.failure.free()
	}
}

pub struct DescriptorPoll {
pub:
	interrupted bool
	failure     string
	error       bool
	invalid     bool
	hangup      bool
}

pub interface DescriptorDriver {
mut:
	poll(fd int) !DescriptorPoll
	wait_millis(milliseconds int) !
}

pub fn input_closed(fd int, mut driver DescriptorDriver) ! {
	for {
		result := driver.poll(fd)!
		if result.failure.len > 0 && !result.interrupted { return error(result.failure.clone()) }
		if !result.interrupted {
			if result.error || result.invalid { return error('DAP input pipe failed') }
			if result.hangup { return }
		}
		driver.wait_millis(100)!
	}
}

pub fn stdin_closed(mut driver DescriptorDriver) ! {
	$if linux || macos || darwin || ios || freebsd || openbsd || netbsd || dragonfly || solaris || android || termux || haiku || qnx {
		input_closed(0, mut driver)!
	} $else {
		// Rust's non-Unix branch remains pending; it does not poll descriptor zero.
		for { driver.wait_millis(100)! }
	}
}
