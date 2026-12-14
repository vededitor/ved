// vtest vflags: -ownership
module remotetcp

import sync.arc

struct MemoryDriver {
mut:
	now          u64
	connection   ConnectState = .connected
	attempts     int
	input        []ReadPoll
	output       []ReadPoll
	to_adapter   []u8
	to_client    []u8
	reports      []string
	flushes      int
	disconnect   bool
	early_exit   bool
	saw_kill     bool
	wait_failure bool
	write_limit  int = 8192
}

fn no_kill(_ int) ! {}

fn (mut driver MemoryDriver) now_millis() u64 { return driver.now }

fn (mut driver MemoryDriver) spawn(command &[]string, options SpawnOptions) !AdapterProcess {
	assert command.len > 0 && options.stdin_null && options.stdout_to_stderr && options.stderr_inherit
	return new_adapter_process(7, ProcessHooks{ kill: no_kill })
}

fn (mut driver MemoryDriver) child_status(process &AdapterProcess) !StatusPoll {
	if process.kills.load() > 0 {
		driver.saw_kill = true
		if driver.wait_failure { return error('wait failed') }
		return StatusPoll{ ready: true, status: 'killed' }
	}
	return StatusPoll{ ready: driver.early_exit, status: 'exit status: 7' }
}

fn (mut driver MemoryDriver) connect(_ &string) !ConnectState {
	driver.attempts++
	return driver.connection
}

fn (mut driver MemoryDriver) read(stream Stream, limit int) !ReadPoll {
	assert limit == 8192
	if stream == .client_input {
		if driver.input.len > 0 { return driver.input.pop_left() }
	} else {
		if driver.output.len > 0 { return driver.output.pop_left() }
	}
	return ReadPoll{}
}

fn (mut driver MemoryDriver) write(stream Stream, bytes &[]u8) !int {
	count := if bytes.len < driver.write_limit { bytes.len } else { driver.write_limit }
	if stream == .client_input {
		driver.to_adapter << (*bytes)[..count]
	} else {
		driver.to_client << (*bytes)[..count]
	}
	return count
}

fn (mut driver MemoryDriver) flush(_ Stream) !bool {
	driver.flushes++
	return true
}

fn (mut driver MemoryDriver) disconnected() !bool { return driver.disconnect }

fn (mut driver MemoryDriver) report_startup(message &string) ! { driver.reports << message.clone() }

fn (mut driver MemoryDriver) log_error(_ string) {}

fn test_startup_buffers_input_then_flushes_both_directions() {
	command := []string{}
	mut driver := MemoryDriver{ connection: .refused, input: [ReadPoll{ state: .ready, bytes: 'first'.bytes() }], write_limit: 2 }
	mut task := proxy('127.0.0.1:9000', 500, &command)
	assert !(task.poll(mut driver) or { panic(err) })
	assert driver.attempts == 1
	driver.now = 99
	assert !(task.poll(mut driver) or { panic(err) })
	assert driver.attempts == 1
	driver.now = 100
	driver.connection = .connected
	driver.input << ReadPoll{ state: .ready, bytes: 'second'.bytes() }
	driver.output << ReadPoll{ state: .ready, bytes: 'reply'.bytes() }
	driver.disconnect = true
	assert task.poll(mut driver) or { panic(err) }
	assert driver.to_adapter.bytestr() == 'firstsecond'
	assert driver.to_client.bytestr() == 'reply'
	assert driver.flushes == 3
	assert driver.reports == ['\n${startup_prefix}null\n']
}

fn test_startup_eof_has_no_status_and_reaps_child() {
	command := ['adapter']
	mut driver := MemoryDriver{ connection: .pending, input: [ReadPoll{ state: .ready }] }
	mut task := proxy('localhost:1', 500, &command)
	assert task.poll(mut driver) or { panic(err) }
	assert driver.reports.len == 0 && driver.saw_kill
}

fn test_exit_is_selected_before_connection_and_wait_error_wins() {
	command := ['adapter']
	mut driver := MemoryDriver{ early_exit: true, wait_failure: true }
	mut task := proxy('localhost:1', 500, &command)
	if _ := task.poll(mut driver) {
		assert false
	} else {
		assert err.msg() == 'Waiting for debug adapter: wait failed'
	}
	assert driver.attempts == 0 && driver.saw_kill
	assert driver.reports[0].contains('exited before connecting')
}

fn test_deadline_and_empty_input_flush() {
	command := []string{}
	mut driver := MemoryDriver{ connection: .refused }
	mut task := proxy('localhost:1', 0, &command)
	if _ := task.poll(mut driver) {
		assert false
	} else {
		assert err.msg().contains('timeout')
	}
	assert driver.reports.len == 1
	mut forwarding := Forwarder{}
	mut eof := MemoryDriver{ input: [ReadPoll{ state: .ready }] }
	assert forward(mut forwarding, .client_input, mut eof) or { panic(err) }
	assert eof.flushes == 0
}

fn abandoned_process() arc.Atomic[int] {
	process := new_adapter_process(7, ProcessHooks{ kill: no_kill })
	return process.kills.clone()
}

fn test_drop_cancels_owned_process() {
	counter := abandoned_process()
	assert counter.load() == 1
}

struct PollDriver {
mut:
	events []DescriptorPoll
	waits  int
}

fn (mut driver PollDriver) poll(_ int) !DescriptorPoll { return driver.events.pop_left() }

fn (mut driver PollDriver) wait_millis(milliseconds int) ! {
	assert milliseconds == 100
	driver.waits++
}

fn test_descriptor_interrupt_retry_and_failure_priority() {
	mut driver := PollDriver{ events: [DescriptorPoll{ interrupted: true }, DescriptorPoll{},
		DescriptorPoll{ hangup: true }] }
	input_closed(0, mut driver) or { panic(err) }
	assert driver.waits == 2
	mut failed := PollDriver{ events: [DescriptorPoll{ hangup: true, invalid: true }] }
	input_closed(0, mut failed) or {
		assert err.msg() == 'DAP input pipe failed'
		return
	}
	assert false
}
